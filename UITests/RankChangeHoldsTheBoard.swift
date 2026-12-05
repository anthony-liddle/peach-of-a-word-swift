import XCTest

/// **Nothing below the top row moves when the rank changes mid-game.**
///
/// A board that jumps as a find takes a player up a rank can put their next
/// tap on the wrong tile. On 4 December 2026 the board did: reaching Sweet
/// moved it up 44 points at AX3 on an SE, because "Sweet" and its points share
/// a line where "Ripening" and its points don't, and reaching the top rank
/// moved it down by up to 91 points on an iPhone 16, where "Perfectly Peachy"
/// takes a second line. So each layout choice the meter makes is made from the
/// worst case at any rank, and this holds it.
///
/// **One board, its rank moved in front of the test.** Each accessibility size
/// launches the same day's board (`MarkInTheWell.octoberTwentyFourth`) and
/// finds one word, so the well shows a find's line, as it will at every rank
/// after. Then the button `-exposeFindNext 1` adds for the next rank finds
/// words, through the tile path, until the rank changes, once for each rank
/// up to the top. At each change of rank, the bar, the percentage, the next
/// rank, the streak, the well, every tile and every control must be where
/// they were, and the board must still be fixed, or still scrolling, as it
/// was.
///
/// **The crown is the one exception** (Antoine, 4 December). Its name comes
/// with the find that fills the basket, and that find opens the completion
/// card over the board, with nothing left to tap. So the top row holds no
/// room for it, and the board may move then, and only then: under the card,
/// and settled when the card closes. A Debug probe counts each move of the
/// well by whether the card was open (`-exposeBoardMoves 1`), and the check
/// fails on any move without it. It fills the basket both ways it can be
/// filled, with an ordinary find (`-seedBoard almost`) and with the peach of
/// a word (`source-last`), whose own card the completion card replaces.
///
/// It prints each state, `RANKHOLD`, for the costs: fixed or scrolling at each
/// size and rank, and with `TEST_RUNNER_RANKHOLD_COSTS` set, the tiles in
/// reach at rest. Counting them takes about a second and a half a tile, and
/// the check itself doesn't need them.
final class RankChangeHoldsTheBoard: XCTestCase {
    static let sizes: [(String, String)] = [
        ("AX1", "UICTContentSizeCategoryAccessibilityM"),
        ("AX2", "UICTContentSizeCategoryAccessibilityL"),
        ("AX3", "UICTContentSizeCategoryAccessibilityXL"),
        ("AX4", "UICTContentSizeCategoryAccessibilityXXL"),
        ("AX5", "UICTContentSizeCategoryAccessibilityXXXL"),
    ]

    /// The six ranks and the crown, as the top row shows them.
    static let rankNames = ["First Sprout", "Little Bud", "Blossom", "Ripening",
                            "Sweet", "Perfectly Peachy", "Peachy Keen Supreme"]

    /// Where everything below the top row is, and how the board is laid out.
    struct Board {
        var rank: String
        var fixed: Bool
        var tilesAtRest: Int
        /// Each element by name. Texts that change with the rank (the
        /// percentage, the next rank, the streak) by their top edge only, and
        /// the bar by its place and height.
        var frames: [(String, CGRect)]
    }

    override func setUp() { continueAfterFailure = true }

    private func launch(_ category: String, seed: String, findNext: Bool,
                        extra: [String] = []) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-dayOffset", MarkInTheWell.octoberTwentyFourth,
                               "-resetProgress", "1", "-howToPlaySeen", "1",
                               "-seedBoard", seed,
                               "-UIPreferredContentSizeCategoryName", category]
            + (findNext ? ["-exposeFindNext", "1"] : []) + extra
        app.launch()
        // The well, not a tile: where the meter is tall enough, the board
        // scrolls and the rack is too far below the fold to be built at rest.
        XCTAssertTrue(app.descendants(matching: .any)["ComposingWell"].firstMatch
            .waitForExistence(timeout: 90))
        return app
    }

    /// The rank's name as the top row shows it.
    private func rank(_ app: XCUIApplication) -> String {
        // Equalities, OR'ed: an `IN` over an array never matched here.
        let texts = app.staticTexts.matching(NSCompoundPredicate(
            orPredicateWithSubpredicates: Self.rankNames.map { NSPredicate(format: "label == %@", $0) }))
        return texts.firstMatch.exists ? texts.firstMatch.label : "none"
    }

    static let countsCosts = ProcessInfo.processInfo.environment["RANKHOLD_COSTS"] != nil

    /// `counting` counts the tiles in reach at rest, for the costs.
    private func board(_ app: XCUIApplication, counting: Bool = countsCosts) -> Board {
        var frames: [(String, CGRect)] = []
        func top(_ name: String, _ element: XCUIElement) {
            if element.exists { frames.append((name, CGRect(x: 0, y: element.frame.minY, width: 0, height: 0))) }
        }
        // The bar by its place and height: its frame's width is the fill's,
        // which grows with every find.
        let bar = app.descendants(matching: .any)["MeterTrack"].firstMatch.frame
        frames.append(("the bar", CGRect(x: bar.minX, y: bar.minY, width: 0, height: bar.height)))
        top("the percentage", app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+%$")).firstMatch)
        let ownLine = app.staticTexts["NextRankLine"]
        top("the next rank", ownLine.exists ? ownLine : app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH 'Next:' OR label == 'Top rung' OR label == 'Basket full'")).firstMatch)
        top("the streak", app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+ days?$")).firstMatch)
        let well = app.descendants(matching: .any)["ComposingWell"].firstMatch.frame
        frames.append(("the well", well))
        let tiles = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*"))
            .allElementsBoundByIndex.map { $0.frame }
            .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        // By position, not by letter: a failure names no board's letters.
        for (i, frame) in tiles.enumerated() { frames.append(("tile \(i + 1)", frame)) }
        for label in LayoutBudget.controlLabels where app.buttons[label].exists {
            frames.append((label, app.buttons[label].frame))
        }
        // Fixed or scrolling by the well, which is always on screen: inside
        // the scroll view only when the board scrolls. A tile can't say:
        // where the meter is tall, the rack's first row is cut by the fold,
        // and no scroll view holds the whole tile, or it isn't built at all.
        // No tile built is none in reach; asked of the helpers, a missing
        // tile would fail on its frame instead.
        let fixed = !app.scrollViews.allElementsBoundByIndex.contains { $0.frame.contains(well) }
        return Board(rank: rank(app), fixed: fixed,
                     tilesAtRest: tiles.isEmpty || !counting ? 0 : LayoutBudget.tilesUsableAtRest(app),
                     frames: frames)
    }

    private func report(_ size: String, _ b: Board) {
        let rackTop = b.frames.first { $0.0 == "tile 1" }?.1.minY ?? -1
        let wellTop = b.frames.first { $0.0 == "the well" }?.1.minY ?? -1
        print("RANKHOLD \(size) rank=\(b.rank.replacingOccurrences(of: " ", with: "_")) "
              + "fixed=\(b.fixed) atRest=\(Self.countsCosts ? String(b.tilesAtRest) : "-") "
              + "wellTop=\(wellTop) rackTop=\(rackTop)")
    }

    /// What changed between two readings: the layout, and each element that
    /// moved or went. The streak may arrive, at the find that reaches its
    /// rank, but not go.
    private func changes(_ before: Board, _ after: Board) -> [String] {
        var changes: [String] = []
        if before.fixed != after.fixed {
            changes.append("the board went from \(before.fixed ? "fixed" : "scrolling") to "
                           + "\(after.fixed ? "fixed" : "scrolling")")
        }
        for (name, was) in before.frames {
            guard let now = after.frames.first(where: { $0.0 == name })?.1 else {
                if name != "the streak" { changes.append("\(name) is gone") }
                continue
            }
            if abs(was.minY - now.minY) > 0.5 || abs(was.minX - now.minX) > 0.5
                || abs(was.width - now.width) > 0.5 || abs(was.height - now.height) > 0.5 {
                changes.append("\(name) moved: \(NSCoder.string(for: was)) to \(NSCoder.string(for: now))")
            }
        }
        return changes
    }

    /// Fails for each change between two readings.
    private func hold(_ size: String, _ before: Board, _ after: Board, _ when: String? = nil) {
        for change in changes(before, after) {
            XCTFail("at \(size), \(change), \(when ?? "when the rank went from \(before.rank) to \(after.rank)")")
        }
    }

    /// The Debug probe's counts: moves of the well with the completion card
    /// open, their distance, and moves without it.
    private struct Moves { var underCard = -1, withoutCard = -1; var by = 0.0 }

    private func moves(_ app: XCUIApplication) -> Moves {
        let probe = app.staticTexts["DebugBoardMoves"]
        XCTAssertTrue(probe.waitForExistence(timeout: 10), "no move probe")
        var moves = Moves()
        for pair in probe.label.split(separator: " ") {
            let kv = pair.split(separator: "=").map(String.init)
            guard kv.count == 2 else { continue }
            switch kv[0] {
            case "underCard": moves.underCard = Int(kv[1]) ?? -1
            case "withoutCard": moves.withoutCard = Int(kv[1]) ?? -1
            case "by": moves.by = Double(kv[1]) ?? 0
            default: break
            }
        }
        return moves
    }

    func testNothingBelowTheTopRowMovesWhenTheRankChanges() throws {
        for (size, category) in Self.sizes {
            let app = launch(category, seed: "1", findNext: true)
            let findNext = app.buttons["DebugFindNext"]
            let toNextRank = app.buttons["DebugFindToNextRank"]
            XCTAssertTrue(findNext.waitForExistence(timeout: 30), "no find-next button at \(size)")
            findNext.tap()
            sleep(2)
            let first = board(app)
            report(size, first)
            var ranks = [first.rank], last = first.rank
            for _ in 0..<6 where last != "Perfectly Peachy" {
                toNextRank.tap()
                sleep(2)
                let changed = board(app)
                report(size, changed)
                XCTAssertNotEqual(changed.rank, last, "at \(size) a tap didn't change the rank")
                hold(size, first, changed)
                ranks.append(changed.rank)
                last = changed.rank
            }
            XCTAssertEqual(last, "Perfectly Peachy", "at \(size) the rank only reached \(last): \(ranks)")
            XCTAssertGreaterThanOrEqual(ranks.count, 5, "at \(size) too few ranks were seen: \(ranks)")
            app.terminate()
        }
    }

    /// The crown's sizes: the accessibility sizes, and the two below them
    /// where its name takes more room than any rank's.
    static let crownSizes: [(String, String)] = [
        ("XXL", "UICTContentSizeCategoryXXL"),
        ("XXXL", "UICTContentSizeCategoryXXXL"),
    ] + sizes

    /// Filled with an ordinary find at each of the crown's sizes, and with
    /// the peach of a word at one where the crown moves the board, since the
    /// two cards' precedence doesn't change with the size.
    static let crownCells: [(seed: String, size: String, category: String)] =
        crownSizes.map { ("almost", $0.0, $0.1) }
        + [("source-last", "AX2", "UICTContentSizeCategoryAccessibilityL")]

    func testTheCrownMovesTheBoardOnlyUnderTheCompletionCard() throws {
        for (seed, size, category) in Self.crownCells {
            let cell = "\(size), \(seed)"
            let app = launch(category, seed: seed, findNext: true, extra: ["-exposeBoardMoves", "1"])
            let offPage = app.buttons["DebugFindOffPage"]
            XCTAssertTrue(offPage.waitForExistence(timeout: 30), "no off-page button at \(cell)")
            // One ordinary find, so the well shows a find's line, as it
            // will when the basket fills.
            offPage.tap()
            sleep(2)
            let before = board(app, counting: false), was = moves(app)
            // A second, as a control: the probe must count no move for
            // it, or its count without the card means nothing.
            offPage.tap()
            sleep(2)
            XCTAssertEqual(moves(app).withoutCard, was.withoutCard,
                           "at \(cell) the probe counted a move on an ordinary find")

            app.buttons["DebugFillBasket"].tap()
            let headline = app.descendants(matching: .any)["CompletionHeadline"].firstMatch
            XCTAssertTrue(headline.waitForExistence(timeout: 10), "at \(cell) no completion card opened")
            sleep(2)
            // At its middle, not by the element's own tap: until fix 13, on
            // the SE at XL the card's first detent showed only the top edge
            // of Keep playing, XCUITest called that hittable and tapped the
            // edge, and the edge didn't take it. A point off screen makes
            // XCUITest scroll the card to it first.
            app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Keep playing")).firstMatch
                .coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
            XCTAssertTrue(headline.waitForNonExistence(timeout: 10), "at \(cell) the card didn't close")
            sleep(3)
            XCTAssertTrue(app.buttons["Shuffle"].isHittable, "at \(cell) something is still over the board")

            // Settled: two readings apart agree, and nothing moved
            // without the card, at the find, the close or since.
            let after = board(app, counting: false)
            sleep(2)
            let later = board(app, counting: false), now = moves(app)
            XCTAssertEqual(after.rank, "Peachy Keen Supreme", "at \(cell) a full basket didn't show the crown")
            hold(cell, after, later, "after the card closed")
            XCTAssertEqual(now.withoutCard, was.withoutCard,
                           "at \(cell) the board moved \(now.withoutCard - was.withoutCard) times without the card")
            // The probe saw what the frames saw.
            if !changes(before, after).isEmpty {
                XCTAssertGreaterThan(now.underCard, was.underCard,
                                     "at \(cell) the board moved, but the probe counted nothing")
            }
            print("CROWNMOVE \(seed) \(size) moves=\(now.underCard - was.underCard) "
                  + "by=\(String(format: "%.1f", now.by - was.by)) fixed=\(before.fixed)->\(after.fixed)")
            app.terminate()
        }
    }
}
