import XCTest

/// Seeing what you missed: the question before the board ends. The system
/// alert, with Cancel. Its body says what ends first, then what shows, then
/// the rank, and names the board: today's game, or this day's game on a past
/// day. See `MissedBoard`.
///
/// **Its button is plain, not red, and no test here says so.** XCUITest can't
/// see a colour, and the alert puts Cancel first beside a plain button and a
/// destructive one alike, so an order check would pass either way. The
/// pictures show it.
final class MissedWordsQuestion: XCTestCase {
    func testCancelEndsNothing() {
        let app = MissedBoard.launch(["-seedBoard", "6"])
        MissedBoard.waitForTheBoard(app)
        let ask = MissedBoard.ask(app)
        XCTAssertTrue(ask.buttons["Cancel"].exists, "the question has no Cancel")
        ask.buttons["Cancel"].tap()
        XCTAssertFalse(ask.waitForExistence(timeout: 2), "Cancel left the question up")
        XCTAssertTrue(app.buttons["Pick word"].exists, "Cancel ended the board")
        XCTAssertEqual(MissedBoard.missed(app), 0, "Cancel showed the missing words")
        XCTAssertTrue(MissedBoard.endButton(app).exists, "Cancel took the button away")
    }

    func testTheBodySaysWhatEndsFirstAndKeepsTheRank() {
        let app = MissedBoard.launch(["-seedBoard", "6"])
        MissedBoard.waitForTheBoard(app)
        let rank = MissedBoard.meter(app)[1]
        let ask = MissedBoard.ask(app)
        XCTAssertTrue(ask.staticTexts["Shake the tree?"].exists, "the question has no title")
        let body = ask.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                        "This will end today's game")).firstMatch
        XCTAssertTrue(body.exists, "the body doesn't open with what ends")
        XCTAssertTrue(body.label.contains("so you can't come back to find more."),
                      "the body doesn't say the board can't come back")
        XCTAssertTrue(body.label.contains("You'll see every basket word you haven't found."),
                      "the body doesn't say what shows")
        XCTAssertTrue(body.label.hasSuffix("Your rank stays at \(rank)."),
                      "the body doesn't keep the rank the meter shows")
    }

    /// The day seeded, then opened a day later as yesterday, from the title's
    /// week: a new day opens on the title.
    ///
    /// **One find outside the basket,** so the week says Played on any board:
    /// one word stays below Ripening and is never the day's own. Six seeded
    /// words read "Finished, you found the peach of a word" on 27 November's
    /// board, and this failed in CI on the day the past board was that one.
    func testOnAPastDayItSaysThisDaysGame() {
        let seeded = MissedBoard.launch(["-seedBoard", "outside"])
        MissedBoard.waitForTheBoard(seeded)
        seeded.terminate()
        let app = MissedBoard.launch([], reset: false, title: true,
                                     dayOffset: MissedBoard.dayAfterPastBoard)
        let week = app.buttons.matching(identifier: "WeekDay")
        XCTAssertTrue(week.firstMatch.waitForExistence(timeout: 60), "no week on the title")
        let yesterday = week.element(boundBy: week.count - 1)
        XCTAssertTrue(yesterday.label.hasSuffix(", Played"), "yesterday isn't the day seeded")
        yesterday.tap()
        MissedBoard.waitForTheBoard(app)
        XCTAssertTrue(MissedBoard.endButton(app).waitForExistence(timeout: 10), "the past day has no button")
        let ask = MissedBoard.ask(app)
        let body = ask.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@",
                                                        "This will end this day's game")).firstMatch
        XCTAssertTrue(body.exists, "a past day's question doesn't say this day's game")
    }
}
