import XCTest

/// Seeing what you missed: what an ended board takes, shows and keeps. No
/// finds by any way in and no controls; the count, the meter, Share and the
/// title's peach as they were; the reveal brought into view above the key; a
/// missed peach of a word's card with nothing on it about finding it; and
/// "Played" in the calendar for every day below Ripening. See `MissedBoard`.
final class MissedWordsEndedBoard: XCTestCase {
    func testTakesNoFindsShowsNoControlsAndKeepsItsCountAfterARelaunch() {
        let app = MissedBoard.launch(["-seedBoard", "6"])
        MissedBoard.waitForTheBoard(app)
        let before = MissedBoard.count(app)
        let meterBefore = MissedBoard.meter(app)
        MissedBoard.endTheBoard(app)
        for control in ["Pick word", "Shuffle", "Clear", "Delete last letter"] {
            XCTAssertFalse(app.buttons[control].exists, "\(control) is still there")
        }
        XCTAssertEqual(MissedBoard.lettered(app), 0, "the tiles can still be tapped")
        XCTAssertTrue(app.descendants(matching: .any)["EndedLetters"].exists, "the letters are gone")
        XCTAssertFalse(MissedBoard.endButton(app).exists, "the button is still there")
        XCTAssertTrue(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label CONTAINS %@", "The tree's been shaken.")).firstMatch.exists,
                      "the well doesn't say the tree's been shaken")
        XCTAssertGreaterThan(MissedBoard.missed(app), 0, "no missing word is shown")
        XCTAssertTrue(MissedBoard.count(app) == before, "the basket's count moved")
        XCTAssertEqual(MissedBoard.meter(app), meterBefore, "the points or the rank moved")

        // A relaunch onto the same board: still ended.
        app.terminate()
        let again = MissedBoard.launch([], reset: false)
        XCTAssertTrue(again.staticTexts["FoundSummaryCount"].waitForExistence(timeout: 60), "no board")
        XCTAssertFalse(again.buttons["Pick word"].exists, "a relaunch opened the board again")
        XCTAssertGreaterThan(MissedBoard.missed(again), 0, "a relaunch lost the missing words")
        XCTAssertTrue(MissedBoard.count(again) == before, "a relaunch moved the count")
        XCTAssertEqual(MissedBoard.meter(again), meterBefore, "a relaunch moved the points or the rank")
    }

    /// The button sits at the end of a long list, under the key. The reveal
    /// appears above the key and is brought into view on its own: the heading
    /// can be tapped with no swipe after the question.
    func testTheRevealComesIntoViewAboveTheKey() {
        let app = MissedBoard.launch(["-seedBoard", "almost", "-exposeKeyFrame", "1"])
        MissedBoard.waitForTheBoard(app)
        MissedBoard.endTheBoard(app)
        let heading = MissedBoard.heading(app)
        XCTAssertTrue(heading.waitForExistence(timeout: 5), "no reveal")
        let shown = expectation(for: NSPredicate(format: "isHittable == true"), evaluatedWith: heading)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 5), .completed,
                       "the reveal wasn't brought into view")
        let key = app.descendants(matching: .any)["DebugKeyFrame"]
        XCTAssertTrue(key.exists, "no key to measure against")
        XCTAssertLessThanOrEqual(heading.frame.maxY, key.frame.minY, "the reveal isn't above the key")
    }

    /// The peach of a word, missed, opens its own card with nothing on it to
    /// say it was found: no "You found", and no Share.
    func testAMissedPeachOfAWordOpensItsCardAsNotFound() {
        let app = MissedBoard.launch(["-seedBoard", "source-last"])
        MissedBoard.waitForTheBoard(app)
        MissedBoard.endTheBoard(app)
        let peach = app.buttons
            .matching(NSPredicate(format: "label ENDSWITH ', the peach of a word, not found'")).firstMatch
        MissedBoard.scroll(to: peach, in: app)
        peach.tap()
        XCTAssertTrue(app.staticTexts["RevealWord"].waitForExistence(timeout: 5),
                      "the missed peach of a word didn't open its card")
        XCTAssertFalse(app.buttons["CardShare"].exists, "the missed peach's card has a Share")
        XCTAssertEqual(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'You found'")).count, 0,
                       "the missed peach's card says it was found")
    }

    /// The list's Share is built from the finds, which an ended board can't
    /// change. Compared without printing either text: a leak would carry the
    /// board's words into CI's public logs.
    func testTheListSharesWhatItDidBeforeTheEnd() {
        let app = MissedBoard.launch(["-seedBoard", "6", "-exposeShare", "1"])
        MissedBoard.waitForTheBoard(app)
        let share = app.buttons.matching(NSPredicate(format: "label == %@", "Share your result")).firstMatch
        XCTAssertTrue(share.waitForExistence(timeout: 10), "no Share on the found list")
        let before = (share.value as? String) ?? ""
        XCTAssertFalse(before.isEmpty, "Share exposed no text")
        MissedBoard.endTheBoard(app)
        XCTAssertTrue(share.waitForExistence(timeout: 10), "the ended board has no Share")
        XCTAssertTrue(((share.value as? String) ?? "") == before, "Share's text changed with the end")
    }

    /// "Continue" would say there's more to do. The button says where it goes,
    /// as it does over a full basket, and the peach stays the size the day grew
    /// it to: what the end shows isn't counted.
    func testTheTitleOnADayEndedTodaySaysWhereItsButtonGoes() {
        let app = MissedBoard.launch(["-seedBoard", "6"])
        MissedBoard.waitForTheBoard(app)
        app.terminate()
        let board = MissedBoard.launch([], reset: false, title: true)
        let peach = board.descendants(matching: .any)["TitlePeach"]
        XCTAssertTrue(peach.waitForExistence(timeout: 60), "no title before the end")
        let grown = peach.label
        board.buttons["TitlePlay"].tap()
        MissedBoard.waitForTheBoard(board)
        MissedBoard.endTheBoard(board)
        board.terminate()
        let title = MissedBoard.launch([], reset: false, title: true)
        let play = title.buttons["TitlePlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 60), "no title")
        // The label is read once, as soon as the button is there, and again
        // five seconds on, so a failure tells an end lost across the kill
        // (wrong both times) from a label read before it settled (right the
        // second time). CI failed here once, on #174, saying neither. The
        // button's words are the game's own: no board's letters or words.
        let first = play.label
        let settles = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label BEGINSWITH %@", "Back to the basket"), object: play)
        let settled = XCTWaiter.wait(for: [settles], timeout: 5) == .completed
        XCTAssertTrue(first.hasPrefix("Back to the basket"),
                      "the title's button said \"\(first)\" at first, and "
                      + (settled ? "said where it goes within 5 seconds"
                                 : "\"\(play.label)\" 5 seconds later"))
        XCTAssertEqual(title.descendants(matching: .any)["TitlePeach"].label, grown,
                       "the end grew the title's peach")
    }

    /// A run left paused keeps today's start up, and the web can bring today's
    /// board ended under it. The start comes first: Play and Peach rush where
    /// the controls go, and blank tiles, never the ended board's letters.
    func testTheStartComesFirstOverAnEndedBoard() {
        let waiting = MissedBoard.launch(["-timedRun", "waiting"], title: true)
        let paused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS 'paused'"), object: waiting.buttons["TitleRun"])
        XCTAssertEqual(XCTWaiter.wait(for: [paused], timeout: 60), .completed, "no run left paused")
        waiting.terminate()
        let app = MissedBoard.launch(["-seedBoard", "6", "-endBoard", "1", "-coldStart", "1"], reset: false)
        XCTAssertTrue(app.buttons["StartPlay"].waitForExistence(timeout: 60), "the start didn't come first")
        XCTAssertTrue(app.buttons["StartRush"].exists, "the start lost Peach rush")
        XCTAssertFalse(app.descendants(matching: .any)["EndedLetters"].exists,
                       "the start shows the ended board's letters")
        XCTAssertEqual(MissedBoard.lettered(app), 0, "the start shows letters")
    }

    /// "Started" said a day had more to give, which an ended day doesn't, so
    /// every day below Ripening is "Played", ended or not.
    func testTheCalendarCallsADayBelowRipeningPlayed() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-seedArchive", "showcase", "-openArchive", "1"]
        app.launch()
        XCTAssertTrue(app.buttons["Back to the basket"].waitForExistence(timeout: 30),
                      "the archive sheet never opened")
        let played = app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", "Played"))
        XCTAssertTrue(played.firstMatch.waitForExistence(timeout: 5), "the key has no Played")
        XCTAssertEqual(app.descendants(matching: .any)
            .matching(NSPredicate(format: "label == %@", "Started")).count, 0, "the key still says Started")
        let cells = app.buttons.matching(identifier: "ArchiveDayCell")
            .matching(NSPredicate(format: "label CONTAINS %@", "Started"))
        XCTAssertEqual(cells.count, 0, "a day still says Started")
    }
}
