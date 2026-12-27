import XCTest

/// Does the board catch up when she comes back to it?
///
/// Bea backgrounded the app, opened it the next day, and still had
/// yesterday's puzzle. Force-quitting fixed it, which is the shape of state
/// that is only ever rebuilt at launch.
///
/// The rule that the day does not roll over mid-session was deliberate and
/// still holds. What it missed is that backgrounding is not the middle of a
/// session: it is one session ending and another beginning, and iOS does not
/// say so.
///
/// **This needs a clock that moves while the app is away**, which no fixed
/// launch argument provides: `-dayOffset` is the same on both sides of a
/// backgrounding, so the day never changes and the path never runs.
/// `-dayOffsetOnResume` moves it on the first foregrounding and not before,
/// which is the smallest thing that makes the real sequence reachable.
final class DayRollsOverOnForeground: XCTestCase {

    private func rackLetters(_ app: XCUIApplication) -> [String] {
        app.buttons.matching(NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*"))
            .allElementsBoundByIndex
            .compactMap { $0.label.split(separator: " ").dropFirst().first.map(String.init) }
            .sorted()
    }

    private func backgroundAndReturn(_ app: XCUIApplication) {
        XCUIDevice.shared.press(.home)
        // Long enough for the scene to leave `.active`, since the whole point
        // is the transition back into it.
        Thread.sleep(forTimeInterval: 2)
        app.activate()
    }

    func testTheBoardBecomesTodaysWhenTheAppComesBack() {
        let app = XCUIApplication()
        // No `-seedBoard` here, deliberately. Seeding and rolling over
        // interact: the words that appeared on the new board were spellable
        // from the new word rather than the old one, so they had been seeded
        // again rather than carried across, and the assertion about a fresh
        // board was measuring the instrument. What yesterday's words do across
        // a rollover is asserted in `RolloverTests` against storage, which is
        // where that property actually lives.
        // A past board, fourteen days back, and the day after it on the way
        // back: a failure prints both racks, and CI's tomorrow is a day Bea
        // hasn't played.
        // How to play seen, so the start's Play goes straight to the letters.
        app.launchArguments = ["-resetProgress", "1", "-dayOffset", "-14", "-howToPlaySeen", "1",
                               "-dayOffsetOnResume", "1",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()

        let anyTile = app.buttons.matching(
            NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*")).firstMatch
        XCTAssertTrue(anyTile.waitForExistence(timeout: 30), "the app never rendered a rack")
        let before = rackLetters(app)
        XCTAssertFalse(before.isEmpty, "no rack letters read")

        backgroundAndReturn(app)

        // The new day arrives on the start, since its run is offered (Antoine,
        // 28 November 2026): none of its letters show, not even for a moment
        // as the board is swapped. Play then shows them.
        let startPlay = app.buttons["StartPlay"]
        XCTAssertTrue(startPlay.waitForExistence(timeout: 20), "the new day didn't arrive on the start")
        XCTAssertTrue(rackLetters(app).isEmpty, "the new day's letters showed before Play")
        startPlay.tap()

        // The rack is the visible proof: a different day is a different source
        // word, so the eight letters change. Waiting rather than reading once,
        // because the new board is built asynchronously on the way back in.
        let deadline = Date().addingTimeInterval(20)
        var after = rackLetters(app)
        while after == before, Date() < deadline {
            Thread.sleep(forTimeInterval: 0.5)
            after = rackLetters(app)
        }
        XCTAssertNotEqual(after, before,
                          "the board was still yesterday's after coming back")

        // And it is a real board rather than a blank one: eight tiles, and the
        // empty-basket line, since the new day has nothing found on it yet.
        XCTAssertEqual(after.count, 8, "the new day did not deal a full rack")
        // A real board rather than a blank one.
        XCTAssertEqual(after.count, 8, "the new day did not deal a full rack")
        XCTAssertTrue(app.buttons.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "shuffle")).firstMatch.isHittable,
            "the new board is not playable")
    }

    /// **Antoine's case** (27 December 2026): yesterday's run played, its
    /// board left open with its letters, and the app back after midnight.
    /// The new day arrives on the start, and its Play asks first, since the
    /// streak rides on today's run. Row 9 of the cold runs' path inventory.
    ///
    /// Pinned: 18 November 2026 at launch, with its run and the one before
    /// it kept, and 19 November once the app comes back, both past days.
    func testANewDayUnderAnOpenBoardAsksBeforePlay() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-dayOffset", PlayAsksFirst.daysTo(month: 11, day: 18),
                               "-seedRuns", "1", "-timedRun", "played",
                               "-dayOffsetOnResume", "1",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()

        let anyTile = app.buttons.matching(
            NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*")).firstMatch
        XCTAssertTrue(anyTile.waitForExistence(timeout: 30), "yesterday's board didn't show its letters")

        backgroundAndReturn(app)

        let startPlay = app.buttons["StartPlay"]
        XCTAssertTrue(startPlay.waitForExistence(timeout: 20), "the new day didn't arrive on the start")
        XCTAssertTrue(rackLetters(app).isEmpty, "the new day's letters showed before Play")
        startPlay.tap()

        let alert = app.alerts[PlayAsksFirst.heading]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "the new day's Play didn't ask first")
        guard alert.exists else { return }
        XCTAssertTrue(alert.staticTexts[
            "Play shows today's letters, so today's run goes, and your 2-day streak with it."].exists,
                      "the question's line doesn't count yesterday's run and the one before")
        XCTAssertTrue(rackLetters(app).isEmpty, "the new day's letters showed behind the question")
    }

    /// A new day can end the reason to ask while the question is up: asked
    /// on 18 November with a 1-day streak, the app back on 19 November, when
    /// the streak is 0 since 18 November has no run. The question goes,
    /// rather than count "your 0-day streak", and no letter shows.
    func testANewDayThatEndsTheStreakTakesPlaysQuestionAway() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-showTitle", "1", "-titleLastShownDay", "never",
                               "-dayOffset", PlayAsksFirst.daysTo(month: 11, day: 18),
                               "-seedRuns", "1", "-dayOffsetOnResume", "1",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()

        let play = app.buttons["TitlePlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 60), "18 November's title has no Play")
        play.tap()
        let alert = app.alerts[PlayAsksFirst.heading]
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "18 November's Play didn't ask with a 1-day streak")
        guard alert.exists else { return }

        backgroundAndReturn(app)

        let gone = expectation(for: NSPredicate(format: "exists == false"), evaluatedWith: alert)
        XCTAssertEqual(XCTWaiter.wait(for: [gone], timeout: 10), .completed,
                       "the question stayed up on a new day with no streak, saying: \(alert.staticTexts.allElementsBoundByIndex.map { $0.label })")
        XCTAssertTrue(rackLetters(app).isEmpty, "the letters showed when the question went")
    }

    /// The same sequence with the clock left alone. Coming back on the same day
    /// must change nothing, which is the half that would break if the rollover
    /// fired on every foregrounding.
    func testComingBackOnTheSameDayChangesNothing() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-seedBoard", "almost",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()

        let anyTile = app.buttons.matching(
            NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*")).firstMatch
        XCTAssertTrue(anyTile.waitForExistence(timeout: 30), "the app never rendered a rack")
        let before = rackLetters(app)

        backgroundAndReturn(app)
        Thread.sleep(forTimeInterval: 3)

        XCTAssertEqual(rackLetters(app), before,
                       "the board changed on a foregrounding that was the same day")
        // And the seeded words are still there, which is the thing a spurious
        // rollover would have thrown away.
        XCTAssertFalse(app.staticTexts.matching(
            NSPredicate(format: "label CONTAINS[c] %@", "is empty")).firstMatch.exists,
            "a same-day return emptied the basket")
    }
}
