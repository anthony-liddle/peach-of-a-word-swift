import XCTest

/// Play asks first (Antoine, 27 December 2026): with a Peach rush streak
/// riding on today's run, and the run offered, Play asks before it shows
/// today's letters, since showing them ends the run and the streak with it.
/// He lost his streak twice tapping Play out of habit just after midnight.
///
/// **Every Play that shows today's letters asks:** the title's, and the
/// start's, however the start was reached. Never with a run waiting (End's
/// question asks there), with today's run played, with no streak, or with no
/// run offered.
///
/// **On a past board, and nothing read out.** Every launch is 18 November
/// 2026, pinned as `MarkInTheWell` pins its day, and the tests count letters
/// rather than read them, so a failure prints no board's letters.
final class PlayAsksFirst: XCTestCase {
    /// 18 November 2026, a past day with no costume, as "today".
    static var pastBoard: [String] { ["-dayOffset", daysTo(month: 11, day: 18)] }

    /// Days from the test clock's today to a day in 2026, as `-dayOffset` takes them.
    static func daysTo(month: Int, day: Int) -> String {
        let cal = Calendar.current
        let target = cal.date(from: DateComponents(year: 2026, month: month, day: day))!
        return String(cal.dateComponents([.day], from: cal.startOfDay(for: TestClock.now),
                                          to: target).day!)
    }

    static let heading = "Skip today's Peach rush?"

    private func launch(_ extra: [String], title: Bool = false, reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-resetProgress", "1"] : []) + ["-howToPlaySeen", "1"]
            + (title ? ["-showTitle", "1", "-titleLastShownDay", "never"] : [])
            + Self.pastBoard + extra
        app.launch()
        return app
    }

    /// The rack's tiles that carry a letter. Counted, never read out.
    private func lettered(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Letter'"))
            .allElementsBoundByIndex
            .filter { $0.exists && $0.label.trimmingCharacters(in: .whitespaces) != "Letter" }
            .count
    }

    /// Tap, once the element is there, and once more if nothing answered.
    /// Never on an element that isn't there, which would print the tree.
    private func tap(_ element: XCUIElement, _ what: String, until done: () -> Bool = { true }) {
        guard element.waitForExistence(timeout: 10) else {
            XCTFail("\(what) isn't there to tap")
            return
        }
        element.tap()
        if !done() {
            SecondTap.record(what)
            if element.exists { element.tap() }
        }
    }

    /// An element's label, read only once it's there.
    private func label(_ element: XCUIElement, _ what: String) -> String {
        guard element.waitForExistence(timeout: 10) else {
            XCTFail("\(what) isn't there to read")
            return ""
        }
        return element.label
    }

    /// The question, once it's up, or nil, with a failure in its own words.
    private func question(_ app: XCUIApplication, from way: String) -> XCUIElement? {
        let alert = app.alerts[Self.heading]
        guard alert.waitForExistence(timeout: 10) else {
            XCTFail("\(way): Play didn't ask first")
            return nil
        }
        return alert
    }

    /// No question of any kind came up, and Play went on to the letters.
    private func assertNoQuestion(_ app: XCUIApplication, _ why: String) {
        XCTAssertTrue(app.buttons["BoardHome"].waitForExistence(timeout: 10), "\(why): Play didn't open the board")
        XCTAssertFalse(app.alerts.firstMatch.exists, "\(why): Play asked a question")
        XCTAssertEqual(lettered(app), 8, "\(why): Play didn't show the letters")
    }

    /// The start: today's board with its tiles blank, and Play and Peach rush.
    private func assertTheStart(_ app: XCUIApplication, _ way: String) {
        XCTAssertTrue(app.buttons["StartRush"].waitForExistence(timeout: 20), "\(way) opened no start")
        XCTAssertTrue(app.buttons["StartPlay"].exists, "\(way) has no Play")
        XCTAssertEqual(lettered(app), 0, "\(way) showed a letter")
    }

    /// The question's words and buttons, with nothing shown behind it.
    private func assertTheQuestion(_ alert: XCUIElement, streak: Int, in app: XCUIApplication, _ way: String) {
        // Antoine's, 27 December 2026.
        let line = "Play ends today's run and your \(streak)-day streak."
        XCTAssertTrue(alert.staticTexts[line].exists, "\(way): the question's line isn't Antoine's for \(streak)")
        XCTAssertTrue(alert.buttons["Peach rush"].exists, "\(way): the question has no Peach rush")
        XCTAssertTrue(alert.buttons["Play"].exists, "\(way): the question has no Play")
        XCTAssertEqual(alert.buttons.count, 2,
                       "\(way): the question has other buttons than Peach rush and Play: \(alert.buttons.allElementsBoundByIndex.map { $0.label })")
        XCTAssertEqual(lettered(app), 0, "\(way): the letters showed behind the question")
    }

    // MARK: Every Play asks

    func testTheTitlesPlayAsksWithAStreak() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "the title") else { return }
        assertTheQuestion(alert, streak: 2, in: app, "the title")
    }

    /// Today in the title's week opens the start, and the start's Play asks.
    func testTodayInTheWeekThenPlayAsks() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["WeekToday"], "today in the week") { app.buttons["StartPlay"].waitForExistence(timeout: 10) }
        assertTheStart(app, "today in the week")
        tap(app.buttons["StartPlay"], "the start's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "today in the week") else { return }
        assertTheQuestion(alert, streak: 2, in: app, "today in the week")
    }

    func testTodayFromPastDaysThenPlayAsks() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        let today = app.buttons["ArchiveTodayCell"]
        tap(app.buttons["TitlePastDays"], "Past days") { today.waitForExistence(timeout: 20) }
        tap(today, "today in Past days") { app.buttons["StartPlay"].waitForExistence(timeout: 10) }
        assertTheStart(app, "today from Past days")
        tap(app.buttons["StartPlay"], "the start's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "today from Past days") else { return }
        assertTheQuestion(alert, streak: 2, in: app, "today from Past days")
    }

    func testBackToTodayThenPlayAsks() {
        let app = launch(["-seedRuns", "2", "-archiveDay", "3", "-coldStart", "1"])
        let back = app.buttons["Back to today"]
        XCTAssertTrue(back.waitForExistence(timeout: 30), "a past board has no way back to today")
        tap(back, "Back to today") { app.buttons["StartPlay"].waitForExistence(timeout: 10) }
        assertTheStart(app, "Back to today")
        tap(app.buttons["StartPlay"], "the start's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "Back to today") else { return }
        assertTheQuestion(alert, streak: 2, in: app, "Back to today")
    }

    /// A relaunch left on today's board, before Play, opens on the start.
    func testARelaunchOntoTheStartThenPlayAsks() {
        let app = launch(["-seedRuns", "2", "-coldStart", "1"])
        assertTheStart(app, "a relaunch onto today's board")
        tap(app.buttons["StartPlay"], "the start's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "a relaunch onto the start") else { return }
        assertTheQuestion(alert, streak: 2, in: app, "a relaunch onto the start")
    }

    /// The title's Play with a past board left under it, which Play swaps for
    /// today's.
    func testTheTitlesPlayOverAPastBoardAsks() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitleRandomDay"], "A day at random") {
            app.staticTexts["ArchiveDateRow"].waitForExistence(timeout: 20)
        }
        tap(app.buttons["BoardHome"], "the way back to the title") {
            app.buttons["TitlePlay"].waitForExistence(timeout: 10)
        }
        tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "the title over a past board") else { return }
        XCTAssertTrue(alert.buttons["Play"].exists, "the title over a past board: the question has no Play")
    }

    // MARK: The answers

    /// Peach rush opens the run's ready screen, as its button does: no
    /// letters, and the run still offered after Back and after a relaunch.
    func testPeachRushOpensTheReadyScreenAndKeepsTheRun() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "the title") else { return }
        tap(alert.buttons["Peach rush"], "the question's Peach rush") {
            app.buttons["RunStart"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(app.buttons["RunStart"].exists, "the question's Peach rush didn't open the ready screen")
        XCTAssertEqual(lettered(app), 0, "the ready screen showed a letter")
        tap(app.buttons["RunBack"], "the run's way back") { app.buttons["TitlePlay"].waitForExistence(timeout: 10) }
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 5),
                      "the question's Peach rush, then Back, lost the run")
        app.terminate()

        let again = launch(["-seedRuns", "2"], title: true, reset: false)
        XCTAssertTrue(again.buttons["TitleRun"].waitForExistence(timeout: 60),
                      "after the question's Peach rush, a relaunch didn't offer the run: the mark was saved")
    }

    /// A keyboard's Escape answers Peach rush, the question's cancel
    /// (Antoine, 27 December 2026): the ready screen opens with no letter
    /// shown, and the run is still offered after Back and after a relaunch.
    /// VoiceOver's scrub presses the same cancel.
    func testEscapeOpensTheReadyScreenAndKeepsTheRun() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard question(app, from: "the title") != nil else { return }
        app.typeKey(XCUIKeyboardKey.escape.rawValue, modifierFlags: [])
        XCTAssertTrue(app.buttons["RunStart"].waitForExistence(timeout: 10), "Escape didn't open the ready screen")
        XCTAssertEqual(lettered(app), 0, "Escape showed a letter")
        tap(app.buttons["RunBack"], "the run's way back") { app.buttons["TitlePlay"].waitForExistence(timeout: 10) }
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 5), "Escape, then Back, lost the run")
        app.terminate()

        let again = launch(["-seedRuns", "2"], title: true, reset: false)
        XCTAssertTrue(again.buttons["TitleRun"].waitForExistence(timeout: 60),
                      "after Escape, a relaunch didn't offer the run: the mark was saved")
    }

    /// Play shows the letters, as Play does: the mark is saved, and the run
    /// is gone for the day, after a relaunch too.
    func testPlayShowsTheLettersAndTheRunGoes() {
        let app = launch(["-seedRuns", "2"], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard let alert = question(app, from: "the title") else { return }
        tap(alert.buttons["Play"], "the question's Play") { lettered(app) == 8 }
        XCTAssertEqual(lettered(app), 8, "the question's Play didn't show the letters")
        tap(app.buttons["BoardHome"], "the way back to the title") {
            app.buttons["TitlePlay"].waitForExistence(timeout: 10)
        }
        XCTAssertFalse(app.buttons["TitleRun"].waitForExistence(timeout: 3),
                       "the question's Play left the run offered")
        app.terminate()

        let again = launch(["-seedRuns", "2"], title: true, reset: false)
        XCTAssertTrue(again.buttons["TitlePlay"].waitForExistence(timeout: 60), "no title after a relaunch")
        XCTAssertFalse(again.buttons["TitleRun"].waitForExistence(timeout: 5),
                       "after the question's Play, a relaunch offered the run again")
    }

    // MARK: The count

    /// The line's count is the streak Peach rush's button says.
    func testTheCountIsTheButtonsStreak() {
        for days in [1, 5] {
            let app = launch(["-seedRuns", String(days)], title: true)
            XCTAssertTrue(label(app.buttons["TitleRun"], "the title's Peach rush")
                .hasSuffix(", streak, \(days) \(days == 1 ? "day" : "days")"),
                          "the button doesn't say a \(days)-day streak")
            tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
            guard let alert = question(app, from: "a \(days)-day streak") else { return }
            assertTheQuestion(alert, streak: days, in: app, "a \(days)-day streak")
            app.terminate()
        }
    }

    // MARK: No question

    func testNoQuestionWithNoStreak() {
        let app = launch([], title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.buttons["BoardHome"].waitForExistence(timeout: 10) }
        assertNoQuestion(app, "no streak")
    }

    /// A run waiting: End's question, unchanged, and not this one.
    func testARunWaitingAsksEndsQuestion() {
        let app = launch(["-seedRuns", "2", "-timedRun", "waiting"], title: true)
        let paused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS 'paused'"), object: app.buttons["TitleRun"])
        XCTAssertEqual(XCTWaiter.wait(for: [paused], timeout: 60), .completed, "no run waiting on the title")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        XCTAssertEqual(label(app.alerts.firstMatch, "the question"), "End the run?",
                       "a run waiting didn't ask End's question")
        XCTAssertFalse(app.alerts[Self.heading].exists, "a run waiting asked Play's question")
    }

    func testNoQuestionWithTodaysRunPlayed() {
        let app = launch(["-seedRuns", "2", "-timedRun", "played"], title: true)
        let played = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "NOT (label CONTAINS 'on the clock')"), object: app.buttons["TitleRun"])
        XCTAssertEqual(XCTWaiter.wait(for: [played], timeout: 60), .completed, "today's run isn't played on the title")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.buttons["BoardHome"].waitForExistence(timeout: 10) }
        assertNoQuestion(app, "today's run played")
    }

    /// A basket with a find, such as one brought from the website, is
    /// offered no run, so there's nothing for Play to skip.
    func testNoQuestionWithAFindInTheBasket() {
        let app = launch(["-seedRuns", "2", "-seedBoard", "1"], title: true)
        XCTAssertTrue(app.buttons["TitlePlay"].waitForExistence(timeout: 60), "no title")
        // The seed lands once the board has loaded, a moment after the title
        // is first drawn, so the offer is waited away rather than read once.
        let gone = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"),
                                             object: app.buttons["TitleRun"])
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 20), .completed, "a basket with a find offers a run")
        tap(app.buttons["TitlePlay"], "the title's Play") { app.buttons["BoardHome"].waitForExistence(timeout: 10) }
        assertNoQuestion(app, "a find in the basket")
    }

    /// A phone's first launch: How to play, then the letters, with nothing
    /// asked, since no run was ever kept.
    func testNoQuestionOnAFirstLaunch() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-showTitle", "1", "-titleLastShownDay", "never"]
            + Self.pastBoard
        app.launch()
        tap(app.buttons["TitlePlay"], "the title's Play") { app.buttons["HowToPlayDone"].waitForExistence(timeout: 10) }
        tap(app.buttons["HowToPlayDone"], "How to play's button") {
            app.buttons["BoardHome"].waitForExistence(timeout: 10)
        }
        assertNoQuestion(app, "a first launch")
    }
}
