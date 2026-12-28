import XCTest

/// What the four `MissedWords…` classes share: seeing what you missed
/// (decided 10 December 2026). After a first find, a button under the key ends
/// the board and shows the basket words not yet found. It asks first. The
/// board takes no more finds after it, nothing it shows counts, and it stays
/// ended.
///
/// **On a past board, and nothing read out.** Every launch is two weeks back,
/// and the tests count words and compare numbers and rank names rather than
/// reading a word, so a failure prints no board's letters or words.
enum MissedBoard {
    /// The board every test here plays: 18 November 2026's, a past day with no
    /// costume, the one the pictures were taken on. Pinned to its date, as
    /// `MarkInTheWell` pins its day, so every run checks the same board. An
    /// offset from today moved a day each day, and on 11 December CI's board
    /// read "Finished, you found the peach of a word" where a test looked for
    /// Played.
    static var pastBoard: [String] { ["-dayOffset", daysTo(month: 11, day: 18)] }
    /// 19 November 2026, the day after, which opens the past board as yesterday.
    static var dayAfterPastBoard: [String] { ["-dayOffset", daysTo(month: 11, day: 19)] }

    /// Days from the test clock's today to a day in 2026, as `-dayOffset` takes them.
    private static func daysTo(month: Int, day: Int) -> String {
        let cal = Calendar.current
        let target = cal.date(from: DateComponents(year: 2026, month: month, day: day))!
        return String(cal.dateComponents([.day], from: cal.startOfDay(for: TestClock.now),
                                          to: target).day!)
    }

    static func launch(_ extra: [String], reset: Bool = true, title: Bool = false,
                       dayOffset: [String] = pastBoard) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-resetProgress", "1"] : []) + ["-howToPlaySeen", "1"]
            + (title ? ["-showTitle", "1", "-titleLastShownDay", "never"] : [])
            + dayOffset + extra
        app.launch()
        return app
    }

    static func endButton(_ app: XCUIApplication) -> XCUIElement { app.buttons["MissedWordsEnd"] }

    static func heading(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["MissedWordsHeading"]
    }

    /// Tiles carrying a letter, counted, never read.
    static func lettered(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Letter '")).count
    }

    /// Missing words, counted by the end of their spoken name.
    static func missed(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(format: "label ENDSWITH ', not found'")).count
    }

    static func count(_ app: XCUIApplication) -> String {
        let count = app.staticTexts["FoundSummaryCount"]
        XCTAssertTrue(count.waitForExistence(timeout: 10), "the basket has no count")
        return count.label
    }

    static let rankNames = ["First Sprout", "Little Bud", "Blossom", "Ripening",
                            "Sweet", "Perfectly Peachy", "Peachy Keen Supreme"]

    /// The meter as it's drawn: the points, the rank's name and the
    /// percentage, found as `RankChangeHoldsTheBoard` finds them. Numbers and
    /// rank names only.
    static func meter(_ app: XCUIApplication) -> [String] {
        let points = app.staticTexts["MeterPoints"]
        XCTAssertTrue(points.waitForExistence(timeout: 10), "the meter has no points")
        // Equalities, OR'ed: an `IN` over an array never matched there.
        let rank = app.staticTexts.matching(NSCompoundPredicate(
            orPredicateWithSubpredicates: rankNames.map { NSPredicate(format: "label == %@", $0) })).firstMatch
        let percent = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "^[0-9]+%$")).firstMatch
        XCTAssertTrue(rank.exists, "the meter has no rank")
        XCTAssertTrue(percent.exists, "the meter has no percentage")
        return [points.label, rank.label, percent.label]
    }

    static func waitForTheBoard(_ app: XCUIApplication) {
        XCTAssertTrue(app.buttons["Pick word"].waitForExistence(timeout: 60), "the board never opened")
    }

    /// Up until the element can be tapped, a few swipes at most. Only on an
    /// element that exists, so a miss fails here in its own words.
    static func scroll(to element: XCUIElement, in app: XCUIApplication) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), "nothing to scroll to")
        var swipes = 0
        while !element.isHittable && swipes < 15 {
            app.swipeUp()
            swipes += 1
        }
    }

    /// The question, opened from the button.
    ///
    /// **The button is scrolled clear of the board's controls first.** At the
    /// largest size they're pinned at the foot, over the page, and they
    /// covered the button where `scroll(to:)` stopped, so the tap went to Pick
    /// word and the question never came (28 December 2026). See
    /// `ClearOfPinned`.
    ///
    /// **Once more if the question doesn't come, and on the record when it
    /// doesn't.** On 12 December 2026 a tap here, at the largest size, asked
    /// nothing on CI's shard 3, in #178's run and in #150's, and each rerun
    /// passed. It was put down to iOS never acting on the tap; a tap that went
    /// to Pick word, as on 28 December, fits it too. A button that never asks
    /// still fails, below, after the second. See `SecondTap`.
    static func ask(_ app: XCUIApplication) -> XCUIElement {
        clearOfTheControls(app)
        endButton(app).tap()
        let ask = app.alerts.firstMatch
        if !ask.waitForExistence(timeout: 5) {
            SecondTap.record("Shake the tree asked nothing, so it was tapped again")
            clearOfTheControls(app)
            endButton(app).tap()
        }
        XCTAssertTrue(ask.waitForExistence(timeout: 5), "the button didn't ask first")
        return ask
    }

    /// The controls' two rows: Shuffle's at the top, Clear's at the foot.
    /// Dragged on the button's own scroll view, the list at the usual size and
    /// the page at the largest: the middle of the screen is the letters at the
    /// usual size, pinned, and a drag there moves nothing.
    private static func clearOfTheControls(_ app: XCUIApplication) {
        ClearOfPinned.scroll("Shake the tree", endButton(app),
                             clearOf: "the board's controls", [app.buttons["Shuffle"], app.buttons["Clear"]],
                             in: app, swiping: app.scrollViews.containing(.button, identifier: "MissedWordsEnd").firstMatch)
    }

    /// The button, then the question's own button to go ahead.
    static func endTheBoard(_ app: XCUIApplication) {
        let ask = ask(app)
        let go = ask.buttons["Shake the tree"]
        XCTAssertTrue(go.exists, "the question has no way to go ahead")
        go.tap()
        XCTAssertFalse(ask.waitForExistence(timeout: 2), "the question stayed up")
    }

    /// Whether the ended board's letters scroll with the page: inside one of
    /// its scroll views, as `LayoutBudget.rackIsFixed` asks of the rack.
    ///
    /// **Swiped back until they are, or until it's clear they never will be.**
    /// The end brings the reveal into view, which takes the letters above the
    /// fold, and a frame off screen is in no scroll view's. Hittable isn't
    /// enough to stop at: a row half under the top edge is hittable, and its
    /// frame isn't inside. Pinned letters sit outside the list's scroll view,
    /// so no number of swipes puts them in one.
    static func lettersScroll(_ app: XCUIApplication) -> Bool {
        let letters = app.descendants(matching: .any)["EndedLetters"]
        XCTAssertTrue(letters.waitForExistence(timeout: 10), "an ended board has no letters")
        func inside() -> Bool {
            app.scrollViews.allElementsBoundByIndex.contains { $0.frame.contains(letters.frame) }
        }
        var swipes = 0
        while !inside() && swipes < 15 {
            app.swipeDown()
            swipes += 1
        }
        return inside()
    }
}
