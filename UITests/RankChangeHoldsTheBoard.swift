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
/// after. Then `-exposeFindNext 1`'s other button finds words, through the
/// tile path, until the rank changes, once for each rank up to the top. At
/// each change of rank, the bar,
/// the percentage, the next rank, the streak, the well, every tile and every
/// control must be where they were, and the board must still be fixed, or
/// still scrolling, as it was.
///
/// **The crown is two seeded launches.** Filling the basket takes the source
/// word, whose find has its own moment, so the rank above the six is checked
/// by a board landing full (`-seedBoard full`) against one landing with a
/// single find, neither with a find this session.
///
/// It prints each state, `RANKHOLD`, for the costs: fixed or scrolling and the
/// tiles in reach at rest, at each size and rank.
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

    private func launch(_ category: String, seed: String, findNext: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-dayOffset", MarkInTheWell.octoberTwentyFourth,
                               "-resetProgress", "1", "-howToPlaySeen", "1",
                               "-seedBoard", seed,
                               "-UIPreferredContentSizeCategoryName", category]
            + (findNext ? ["-exposeFindNext", "1"] : [])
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

    private func board(_ app: XCUIApplication) -> Board {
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
        frames.append(("the well", app.descendants(matching: .any)["ComposingWell"].firstMatch.frame))
        let tiles = app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*"))
            .allElementsBoundByIndex.map { $0.frame }
            .sorted { ($0.minY, $0.minX) < ($1.minY, $1.minX) }
        // By position, not by letter: a failure names no board's letters.
        for (i, frame) in tiles.enumerated() { frames.append(("tile \(i + 1)", frame)) }
        for label in LayoutBudget.controlLabels where app.buttons[label].exists {
            frames.append((label, app.buttons[label].frame))
        }
        // No tile built at rest is a rack in the scroll view, too far below
        // the fold to be laid out: scrolling, none in reach. Asked of the
        // helpers, a missing tile would fail on its frame instead.
        return Board(rank: rank(app), fixed: !tiles.isEmpty && LayoutBudget.rackIsFixed(app),
                     tilesAtRest: tiles.isEmpty ? 0 : LayoutBudget.tilesUsableAtRest(app),
                     frames: frames)
    }

    private func report(_ size: String, _ b: Board) {
        let rackTop = b.frames.first { $0.0 == "tile 1" }?.1.minY ?? -1
        let wellTop = b.frames.first { $0.0 == "the well" }?.1.minY ?? -1
        print("RANKHOLD \(size) rank=\(b.rank.replacingOccurrences(of: " ", with: "_")) "
              + "fixed=\(b.fixed) atRest=\(b.tilesAtRest) wellTop=\(wellTop) rackTop=\(rackTop)")
    }

    /// Fails for each element that moved, or the layout that changed.
    private func hold(_ size: String, _ before: Board, _ after: Board) {
        XCTAssertEqual(before.fixed, after.fixed,
                       "at \(size) the board went from \(before.fixed ? "fixed" : "scrolling") to "
                       + "\(after.fixed ? "fixed" : "scrolling") when the rank went from \(before.rank) to \(after.rank)")
        for (name, was) in before.frames {
            // The streak starts mid-game, at the find that reaches its rank.
            guard let now = after.frames.first(where: { $0.0 == name })?.1 else {
                if name != "the streak" { XCTFail("at \(size), \(name) is gone at \(after.rank)") }
                continue
            }
            let moved = abs(was.minY - now.minY) > 0.5 || abs(was.minX - now.minX) > 0.5
                || abs(was.width - now.width) > 0.5 || abs(was.height - now.height) > 0.5
            XCTAssertFalse(moved, "at \(size), \(name) moved when the rank went from \(before.rank) "
                           + "to \(after.rank): \(NSCoder.string(for: was)) to \(NSCoder.string(for: now))")
        }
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

    func testTheCrownMovesNothingBelowTheTopRow() throws {
        for (size, category) in Self.sizes {
            var app = launch(category, seed: "1", findNext: false)
            sleep(2)
            let one = board(app)
            report(size, one)
            app.terminate()
            app = launch(category, seed: "full", findNext: false)
            sleep(2)
            let full = board(app)
            report(size, full)
            XCTAssertEqual(full.rank, "Peachy Keen Supreme", "at \(size) a full basket didn't show the crown")
            hold(size, one, full)
            app.terminate()
        }
    }
}
