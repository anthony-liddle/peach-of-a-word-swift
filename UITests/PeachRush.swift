import XCTest

/// Peach rush: one run a day against the clock on today's board, offered
/// until Play shows today's letters (Antoine, 28 November, replacing "until
/// the basket's first find"). Every other way onto today's board lands on
/// the start. Its words carry into the basket when it ends (25 November).
///
/// Every launch starts from a phone that has never played. Nothing here names
/// a board's word: the run's finds are made by hooks that spell the day's
/// words without a test knowing them, and every failure message says what
/// failed, not what was found.
final class PeachRush: XCTestCase {
    /// A past board, fourteen days back, as "today" for every launch of a
    /// test written for cold runs and the streak, relaunches included: a
    /// failure's record holds the screen, and CI's today can be a day Bea
    /// hasn't played.
    private static let pastBoard = ["-dayOffset", "-14"]

    private func launch(_ extra: [String], title: Bool = false, reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        // How to play has been seen, so Play and the run's button go
        // straight on. `testHowToPlayComesFirstForANewPlayer` holds the rest.
        app.launchArguments = (reset ? ["-resetProgress", "1"] : []) + ["-howToPlaySeen", "1"]
            + (title ? ["-showTitle", "1", "-titleLastShownDay", "never"] : []) + extra
        app.launch()
        return app
    }

    /// The rack's tiles that carry a letter, for the eye or for VoiceOver.
    ///
    /// A hidden tile is still listed by XCUITest, which keeps elements
    /// VoiceOver is told to skip, so the count is of tiles with a letter in
    /// their label, not of tiles. Whether VoiceOver is silent on the hidden
    /// rack is phone check 1.
    private func lettered(_ app: XCUIApplication) -> Int {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Letter'"))
            .allElementsBoundByIndex
            .filter { $0.exists && $0.label.trimmingCharacters(in: .whitespaces) != "Letter" }
            .count
    }

    /// Everything that stands for a tile or carries a letter, to the eye or to
    /// VoiceOver: a tile, "Letter" and its letter or blank, the rack, "Letter
    /// tiles", and any label that is one letter alone. Not the ready screen's
    /// own line, "Letters show when the clock starts." Counted, never read
    /// out, so a failure prints no letter.
    private func exposed(_ app: XCUIApplication) -> Int {
        app.descendants(matching: .any)
            .matching(NSPredicate(format:
                "label == 'Letter' OR label BEGINSWITH 'Letter ' OR label MATCHES '^[A-Za-z]$'"))
            .count
    }

    /// Tap, once the element is there, and once more if nothing answered.
    ///
    /// **Never on an element that isn't there.** A tap or a read of a missing
    /// element makes XCUITest print the whole tree into the log, the rack's
    /// letters among it, and the repo is public: a run a day ahead would print
    /// a day nobody has played. So each waits, and fails in its own words.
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

    /// Whether the run's button comes to say the run waits, paused. The
    /// `-timedRun` hook runs once the board has loaded, after the title is
    /// first drawn from the store, so the button is there a moment before,
    /// offering a fresh run. A test that ended the app on seeing the button
    /// could end it before the hook had run: on CI it did.
    private func waitsPaused(_ app: XCUIApplication) -> Bool {
        let paused = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS 'paused'"), object: app.buttons["TitleRun"])
        return XCTWaiter.wait(for: [paused], timeout: 60) == .completed
    }

    /// An element's label, read only once it's there. See `tap`.
    private func label(_ element: XCUIElement, _ what: String) -> String {
        guard element.waitForExistence(timeout: 10) else {
            XCTFail("\(what) isn't there to read")
            return ""
        }
        return element.label
    }

    // MARK: Start, Back, End

    /// A phone that has never played sees How to play first, from the run's
    /// button as from Play, and goes on to the run.
    func testHowToPlayComesFirstForANewPlayer() {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-showTitle", "1", "-titleLastShownDay", "never"]
        app.launch()
        let offer = app.buttons["TitleRun"]
        XCTAssertTrue(offer.waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(offer, "the run's button") { app.buttons["HowToPlayDone"].waitForExistence(timeout: 5) }
        XCTAssertTrue(app.buttons["HowToPlayDone"].exists, "a new player went to the run without How to play")
        tap(app.buttons["HowToPlayDone"], "How to play's button") {
            app.buttons["RunStart"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(app.buttons["RunStart"].exists, "How to play didn't go on to the run")
    }

    func testOfferedAndHiddenUntilStartAndBackKeepsIt() {
        let app = launch([], title: true)
        let offer = app.buttons["TitleRun"]
        XCTAssertTrue(offer.waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(offer, "the run's button") { app.buttons["RunStart"].waitForExistence(timeout: 5) }
        XCTAssertTrue(app.buttons["RunStart"].exists, "the run opened with no Start")
        XCTAssertEqual(lettered(app), 0, "the letters showed before the clock started")

        tap(app.buttons["RunBack"], "the way back") { offer.waitForExistence(timeout: 5) }
        XCTAssertTrue(offer.exists, "Back before Start lost the day's run")

        tap(offer, "the run's button, again") { app.buttons["RunStart"].waitForExistence(timeout: 5) }
        tap(app.buttons["RunStart"], "Start") { lettered(app) == 8 }
        XCTAssertEqual(lettered(app), 8, "Start didn't show all eight letters")
        XCTAssertTrue(label(app.staticTexts["RunClock"], "the clock").hasPrefix("Time left, "),
                      "the clock doesn't say the time left")
    }

    // MARK: Cold runs

    /// Only Play shows today's letters, and Play ends today's run (Antoine,
    /// 28 November): back on the title with no find, the run isn't offered,
    /// and after a relaunch it still isn't.
    func testPlayEndsTheDaysRunWithNoFind() {
        let app = launch(Self.pastBoard, title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitlePlay"], "Play") { app.buttons["BoardHome"].waitForExistence(timeout: 10) }
        XCTAssertEqual(lettered(app), 8, "Play didn't show the letters")
        tap(app.buttons["BoardHome"], "the way back to the title") {
            app.buttons["TitlePlay"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(app.buttons["TitlePlay"].exists, "no title after the way back")
        XCTAssertFalse(app.buttons["TitleRun"].waitForExistence(timeout: 3),
                       "Play, then back with no find, still offered the run")
        app.terminate()

        let again = launch(Self.pastBoard, title: true, reset: false)
        XCTAssertTrue(again.buttons["TitlePlay"].waitForExistence(timeout: 60), "no title after a relaunch")
        XCTAssertFalse(again.buttons["TitleRun"].waitForExistence(timeout: 5),
                       "a relaunch offered the run again after Play")
    }

    /// The start: today's board with its tiles blank, and Play and Peach rush
    /// where the controls go. No letter anywhere, for the eye or VoiceOver.
    private func assertTheStart(_ app: XCUIApplication, _ way: String) {
        XCTAssertTrue(app.buttons["StartRush"].waitForExistence(timeout: 20), "\(way) opened no start")
        XCTAssertTrue(app.buttons["StartPlay"].exists, "\(way) has no Play")
        XCTAssertEqual(exposed(app), 0, "\(way) showed a letter")
    }

    /// Back on the title from the board, by its way back.
    private func backToTheTitle(_ app: XCUIApplication) {
        tap(app.buttons["BoardHome"], "the way back to the title") {
            app.buttons["TitlePlay"].waitForExistence(timeout: 10)
        }
    }

    func testTodayFromPastDaysOpensTheStart() {
        let app = launch(Self.pastBoard, title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        let today = app.buttons["ArchiveTodayCell"]
        tap(app.buttons["TitlePastDays"], "Past days") { today.waitForExistence(timeout: 20) }
        tap(today, "today in Past days") { app.buttons["StartRush"].waitForExistence(timeout: 10) }
        assertTheStart(app, "today from Past days")
        backToTheTitle(app)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 5), "today from Past days ended the run")
    }

    func testBackToTodayOpensTheStart() {
        let app = launch(Self.pastBoard + ["-archiveDay", "3", "-coldStart", "1"])
        let back = app.buttons["Back to today"]
        XCTAssertTrue(back.waitForExistence(timeout: 30), "a past board has no way back to today")
        tap(back, "Back to today") { app.buttons["StartRush"].waitForExistence(timeout: 10) }
        assertTheStart(app, "Back to today")
        backToTheTitle(app)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 5), "Back to today ended the run")
    }

    /// Today in the title's week is today's board, not Play (Antoine, 28
    /// November, answer 2).
    func testTodayInTheWeekOpensTheStart() {
        let app = launch(Self.pastBoard, title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["WeekToday"], "today in the week") { app.buttons["StartRush"].waitForExistence(timeout: 10) }
        assertTheStart(app, "today in the week")
    }

    /// The start's Play is the title's: the letters, and no run again today.
    /// Its Peach rush opens the run.
    func testTheStartsPlayShowsTheLettersAndEndsTheRun() {
        let app = launch(Self.pastBoard + ["-coldStart", "1"])
        assertTheStart(app, "a cold start")
        tap(app.buttons["StartRush"], "the start's Peach rush") { app.buttons["RunStart"].waitForExistence(timeout: 10) }
        XCTAssertTrue(app.buttons["RunStart"].exists, "the start's Peach rush didn't open the run")
        tap(app.buttons["RunBack"], "the run's way back") { app.buttons["TitlePlay"].waitForExistence(timeout: 10) }

        let today = app.buttons["ArchiveTodayCell"]
        tap(app.buttons["TitlePastDays"], "Past days") { today.waitForExistence(timeout: 20) }
        tap(today, "today in Past days") { app.buttons["StartPlay"].waitForExistence(timeout: 10) }
        tap(app.buttons["StartPlay"], "the start's Play") { lettered(app) == 8 }
        XCTAssertEqual(lettered(app), 8, "the start's Play didn't show the letters")
        XCTAssertFalse(app.buttons["StartRush"].exists, "the start stayed up after Play")
        backToTheTitle(app)
        XCTAssertFalse(app.buttons["TitleRun"].waitForExistence(timeout: 3), "the start's Play left the run offered")
    }

    /// A past day has other letters, so it leaves today's run alone.
    func testAPastDayOpenedAndLeftKeepsTheRun() {
        let app = launch(Self.pastBoard, title: true)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(app.buttons["TitleRandomDay"], "A day at random") {
            app.staticTexts["ArchiveDateRow"].waitForExistence(timeout: 20)
        }
        XCTAssertTrue(app.staticTexts["ArchiveDateRow"].exists, "A day at random opened no past day")
        backToTheTitle(app)
        XCTAssertTrue(app.buttons["TitleRun"].waitForExistence(timeout: 5), "a past day ended today's run")
    }

    /// Before Start and while paused there's no tile at all for VoiceOver,
    /// blank or not, and no letter anywhere. Phone check 1 hears it.
    func testNoLetterIsExposedBeforeStartOrWhilePaused() {
        let app = launch([], title: true)
        let offer = app.buttons["TitleRun"]
        XCTAssertTrue(offer.waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(offer, "the run's button") { app.buttons["RunStart"].waitForExistence(timeout: 5) }
        XCTAssertEqual(exposed(app), 0, "the ready screen exposes the rack")

        tap(app.buttons["RunStart"], "Start") { lettered(app) == 8 }
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["RunResume"].waitForExistence(timeout: 10), "leaving didn't pause the run")
        XCTAssertEqual(exposed(app), 0, "a paused run exposes the rack")
    }

    /// The way back before Start is heard as the board's is: the same words,
    /// and a button. Each is sorted first in its row, which XCUITest can't
    /// see: it lists a row in the order it's drawn, the chevron after the
    /// text it sits beside, on the board as here. Phone check 1 hears it.
    /// The run first, since Play ends it (Antoine, 28 November), then the
    /// board's way back to compare.
    func testTheWayBackIsHeardAsTheBoardsIs() {
        let app = launch(Self.pastBoard, title: true)
        let offer = app.buttons["TitleRun"]
        XCTAssertTrue(offer.waitForExistence(timeout: 60), "a fresh day offers no run")
        tap(offer, "the run's button") { app.buttons["RunBack"].waitForExistence(timeout: 5) }
        let run = label(app.buttons["RunBack"], "the run's way back")

        let play = app.buttons["TitlePlay"]
        tap(app.buttons["RunBack"], "the run's way back") { play.waitForExistence(timeout: 10) }
        let home = app.buttons["BoardHome"]
        tap(play, "Play") { home.waitForExistence(timeout: 10) }
        XCTAssertEqual(run, label(home, "the board's way back"),
                       "the run's way back isn't heard as the board's")
    }

    /// The seconds the clock's label says are left: "Time left, 1 minute 12
    /// seconds".
    private func secondsLeft(_ clock: XCUIElement) -> Int {
        let said = label(clock, "the clock")
        let minutes = said.firstMatch(of: /(\d+) minutes?/).map { Int($0.1)! } ?? 0
        let seconds = said.firstMatch(of: /(\d+) seconds?/).map { Int($0.1)! } ?? 0
        return minutes * 60 + seconds
    }

    /// **End's question pauses the run** (Antoine, 4 December 2026, after
    /// his first VoiceOver sitting with 1.5): the clock stops and the letters
    /// hide while it asks, as the pause does, so it isn't free time with the
    /// board. Keep playing goes on with it. It was "Keep playing leaves the
    /// clock running" until then.
    func testEndAsksFirstAndAResultNeverStartsAnother() {
        let app = launch(["-timedRun", "running"], title: true)
        let leave = app.buttons["RunLeave"]
        XCTAssertTrue(leave.waitForExistence(timeout: 60), "no run running")
        let clock = app.staticTexts["RunClock"]

        tap(leave, "End") { app.alerts.firstMatch.waitForExistence(timeout: 5) }
        let question = app.alerts.firstMatch
        XCTAssertEqual(label(question, "End's question"), "End the run?", "End didn't ask first")
        XCTAssertEqual(lettered(app), 0, "the letters showed behind End's question")
        // Read behind the question, twice, so no tap's time is counted.
        let asked = secondsLeft(clock)
        sleep(3)
        XCTAssertEqual(secondsLeft(clock), asked, "the clock ran while End's question asked")
        tap(question.buttons["Keep playing"], "Keep playing")
        let kept = secondsLeft(clock)
        XCTAssertTrue(app.buttons["RunResume"].waitForNonExistence(timeout: 5), "Keep playing left the run paused")
        XCTAssertEqual(lettered(app), 8, "Keep playing didn't bring the letters back")
        sleep(2)
        XCTAssertLessThan(secondsLeft(clock), kept, "Keep playing didn't start the clock again")

        tap(leave, "End, again") { app.alerts.firstMatch.waitForExistence(timeout: 5) }
        tap(app.alerts.firstMatch.buttons["End"], "End, in the question")
        let heading = app.staticTexts["RunResultHeading"]
        XCTAssertTrue(heading.waitForExistence(timeout: 5), "End didn't end the run")
        XCTAssertTrue(label(heading, "the result's heading").hasPrefix("Ended with "), "an early end didn't say so")

        tap(app.buttons["RunDone"], "Done") { app.buttons["TitleRun"].waitForExistence(timeout: 5) }
        let played = app.buttons["TitleRun"]
        XCTAssertTrue(label(played, "the run's button").contains("0 words · 0 points"), "the title doesn't show the run played")
        tap(played, "the played run") { heading.waitForExistence(timeout: 5) }
        XCTAssertTrue(heading.exists, "the title's button didn't reopen the result")
        XCTAssertFalse(app.buttons["RunStart"].exists, "a played run offered a second")
    }

    // MARK: Into the basket

    /// A run's words carry into the basket as it ends, as if found on the
    /// board (Antoine, 25 November, reversing "nothing carries"): the title's
    /// Play becomes Continue, today in the week is marked, and the board has
    /// the run's points.
    func testARunsWordsCarryIntoTheBasket() {
        let fresh = launch([], title: true)
        let week = fresh.buttons["WeekToday"]
        XCTAssertTrue(week.waitForExistence(timeout: 60), "no week on a fresh title")
        let weekBefore = label(week, "today in the week")
        fresh.terminate()

        let app = launch(["-timedRun", "played", "-timedRunFindSource", "1"], title: true)
        let played = app.buttons["TitleRun"]
        XCTAssertTrue(played.waitForExistence(timeout: 60), "no run on the title")
        XCTAssertTrue(label(played, "the run's button").contains("1 word · 15 points"),
                      "the run didn't keep the peach of a word as its one find")
        let play = app.buttons["TitlePlay"]
        XCTAssertTrue(label(play, "Play").hasPrefix("Continue"), "the run's find didn't start the basket")
        XCTAssertNotEqual(label(app.buttons["WeekToday"], "today in the week"), weekBefore,
                          "the run's find didn't mark today in the week")

        tap(play, "Continue") { app.staticTexts["MeterPoints"].waitForExistence(timeout: 10) }
        XCTAssertEqual(label(app.staticTexts["MeterPoints"], "the board's points"), "15 points",
                       "the run's points didn't reach the basket")
    }

    /// The peach of a word found in a run opens its card by itself when the
    /// run ends, after Time's up or End, with Close and no Share, and only
    /// then: the result opened again from the title waits for its row
    /// (Antoine, 25 November).
    func testThePeachOfAWordsCardOpensItselfOnceAtTheRunsEnd() {
        let app = launch(["-timedRun", "running", "-runClock", "3", "-timedRunFindSource", "1"])
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 30), "the clock never ran out")
        XCTAssertTrue(app.staticTexts["RevealWord"].waitForExistence(timeout: 10),
                      "the card didn't open by itself at Time's up")
        XCTAssertFalse(app.buttons["CardShare"].exists, "the run's card has a Share")
        tap(app.buttons["Close"].firstMatch, "Close") { !app.staticTexts["RevealWord"].exists }
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 5),
                      "Close didn't go back to the result")
        app.terminate()

        let again = launch([], title: true, reset: false)
        tap(again.buttons["TitleRun"], "the played run") {
            again.staticTexts["RunResultHeading"].waitForExistence(timeout: 5)
        }
        XCTAssertFalse(again.staticTexts["RevealWord"].waitForExistence(timeout: 4), "the card opened a second time")
        again.terminate()

        let ended = launch(["-timedRun", "overEarly", "-timedRunFindSource", "1"])
        XCTAssertTrue(ended.staticTexts["RevealWord"].waitForExistence(timeout: 30),
                      "the card didn't open by itself after End")
    }

    /// A run that fills the basket doesn't play the full basket's card over
    /// its result: it plays when the basket next opens, after a relaunch too,
    /// and once (Antoine, 25 November).
    func testARunThatFillsTheBasketPlaysItsCardWhenTheBasketOpens() {
        let app = launch(["-timedRun", "over", "-timedRunFillBasket", "1"])
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 30), "no result")
        if app.staticTexts["RevealWord"].waitForExistence(timeout: 10) {
            tap(app.buttons["Close"].firstMatch, "Close") { !app.staticTexts["RevealWord"].exists }
        }
        XCTAssertFalse(app.staticTexts["CompletionHeadline"].waitForExistence(timeout: 3),
                       "the full basket's card played over the run's result")
        app.terminate()

        let again = launch([], title: true, reset: false)
        tap(again.buttons["TitlePlay"], "the basket") {
            again.staticTexts["CompletionHeadline"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(again.staticTexts["CompletionHeadline"].exists,
                      "the full basket's card didn't play when the basket opened")
        again.terminate()

        let third = launch([], title: true, reset: false)
        tap(third.buttons["TitlePlay"], "the basket") { third.staticTexts["MeterPoints"].waitForExistence(timeout: 10) }
        XCTAssertFalse(third.staticTexts["CompletionHeadline"].waitForExistence(timeout: 3),
                       "the full basket's card played twice")
    }

    /// A run left waiting overnight ends at the next day's launch, as its own
    /// day's, and its words go into that day's basket, not today's. Its peach
    /// of a word's card opens once, on the first screen after: the title,
    /// with Close and no Share, since today's basket isn't its (Antoine, 25
    /// November).
    func testARunLeftWaitingOvernightCarriesIntoItsOwnDay() {
        let yesterday = launch(["-dayOffset", "-1", "-timedRun", "waiting", "-timedRunFindSource", "1"], title: true)
        XCTAssertTrue(waitsPaused(yesterday), "yesterday's run never waited, paused")
        yesterday.terminate()

        let today = launch([], title: true, reset: false)
        XCTAssertTrue(today.staticTexts["RevealWord"].waitForExistence(timeout: 60),
                      "yesterday's peach of a word didn't open on the first screen after")
        XCTAssertFalse(today.buttons["CardShare"].exists, "yesterday's card shares today's basket")
        tap(today.buttons["Close"].firstMatch, "Close") { !today.staticTexts["RevealWord"].exists }
        // Yesterday's run, kept, is a 1-day streak riding on today's run, so
        // Play asks first (Antoine, 27 December 2026), and its Play goes on.
        let question = today.alerts["Skip today's Peach rush?"]
        tap(today.buttons["TitlePlay"], "Play") { question.waitForExistence(timeout: 10) }
        tap(question.buttons["Play"], "the question's Play") {
            today.staticTexts["MeterPoints"].waitForExistence(timeout: 10)
        }
        XCTAssertEqual(label(today.staticTexts["MeterPoints"], "today's points"), "0 points",
                       "yesterday's run reached today's basket")
        today.terminate()

        let back = launch(["-dayOffset", "-1"], title: true, reset: false)
        XCTAssertTrue(label(back.buttons["TitleRun"], "the run's button").contains("1 word · 15 points"),
                      "yesterday's run wasn't kept with what it had")
        XCTAssertFalse(back.staticTexts["RevealWord"].waitForExistence(timeout: 5), "the card opened a second time")
        tap(back.buttons["TitlePlay"], "the basket") { back.staticTexts["MeterPoints"].waitForExistence(timeout: 10) }
        XCTAssertEqual(label(back.staticTexts["MeterPoints"], "yesterday's points"), "15 points",
                       "yesterday's run didn't reach yesterday's basket")
    }

    // MARK: Pausing

    /// End on a run that was already paused: Keep playing leaves it paused,
    /// since the question didn't pause it.
    func testKeepPlayingLeavesARunPausedBeforeTheQuestionPaused() {
        let app = launch(["-timedRun", "running"])
        XCTAssertTrue(app.buttons["RunLeave"].waitForExistence(timeout: 60), "no run running")
        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()
        XCTAssertTrue(app.buttons["RunResume"].waitForExistence(timeout: 10), "leaving didn't pause the run")

        tap(app.buttons["RunLeave"], "End") { app.alerts.firstMatch.waitForExistence(timeout: 5) }
        tap(app.alerts.firstMatch.buttons["Keep playing"], "Keep playing")
        XCTAssertTrue(app.buttons["RunResume"].waitForExistence(timeout: 5), "Keep playing resumed a run it hadn't paused")
        XCTAssertEqual(lettered(app), 0, "Keep playing showed a paused run's letters")
    }

    func testLeavingPausesAndHidesTheLetters() {
        let app = launch(["-timedRun", "running"])
        XCTAssertTrue(app.buttons["RunLeave"].waitForExistence(timeout: 60), "no run running")
        XCTAssertEqual(lettered(app), 8, "a running run hid its letters")

        XCUIDevice.shared.press(.home)
        sleep(2)
        app.activate()

        XCTAssertTrue(app.buttons["RunResume"].waitForExistence(timeout: 10), "leaving didn't pause the run")
        XCTAssertEqual(lettered(app), 0, "a paused run showed its letters")
        let clock = app.staticTexts["RunClock"]
        let held = label(clock, "the clock")
        sleep(2)
        XCTAssertEqual(label(clock, "the clock"), held, "a paused run's clock kept going")

        tap(app.buttons["RunResume"], "Resume") { lettered(app) == 8 }
        XCTAssertEqual(lettered(app), 8, "Resume didn't bring the letters back")
    }

    /// A run left waiting comes back paused, and Play asks before the basket
    /// ends it (Antoine, 24 November): Keep playing opens the run, still
    /// paused, and End ends it with what it had, carries its words into the
    /// basket, and opens it.
    func testARunLeftWaitingComesBackPausedAndPlayAsksFirst() {
        let app = launch(["-timedRun", "waiting", "-timedRunFindSource", "1"], title: true)
        let waiting = app.buttons["TitleRun"]
        XCTAssertTrue(waitsPaused(app), "a waiting run doesn't say it's paused")

        tap(waiting, "the waiting run") { app.buttons["RunResume"].waitForExistence(timeout: 5) }
        XCTAssertTrue(app.buttons["RunResume"].exists, "a waiting run didn't open paused")
        XCTAssertEqual(lettered(app), 0, "a waiting run showed its letters")
        app.terminate()

        // Play asks, and Keep playing goes to the run.
        let again = launch([], title: true, reset: false)
        XCTAssertTrue(again.buttons["TitlePlay"].waitForExistence(timeout: 60), "no title")
        tap(again.buttons["TitlePlay"], "Play") { again.alerts.firstMatch.waitForExistence(timeout: 5) }
        guard again.alerts.firstMatch.exists else {
            XCTFail("Play went into the basket without asking")
            return
        }
        XCTAssertEqual(label(again.alerts.firstMatch, "End's question"), "End the run?", "Play didn't ask End's question")
        tap(again.alerts.firstMatch.buttons["Keep playing"], "Keep playing") {
            again.buttons["RunResume"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(again.buttons["RunResume"].exists, "Keep playing didn't open the run, paused")
        XCTAssertEqual(lettered(again), 0, "Keep playing showed the letters")
        again.terminate()

        // Play asks again, and End ends the run and opens the basket.
        let ending = launch([], title: true, reset: false)
        XCTAssertTrue(ending.buttons["TitlePlay"].waitForExistence(timeout: 60), "no title")
        tap(ending.buttons["TitlePlay"], "Play") { ending.alerts.firstMatch.waitForExistence(timeout: 5) }
        tap(ending.alerts.firstMatch.buttons["End"], "End, in the question") {
            ending.staticTexts["RevealWord"].waitForExistence(timeout: 10)
        }
        // The run's peach of a word, on the first screen after its end: the
        // basket, which holds it now, so it's the basket's own card, with
        // Share (Antoine, 25 November).
        XCTAssertTrue(ending.staticTexts["RevealWord"].exists, "the run's peach of a word didn't open on the basket")
        XCTAssertTrue(ending.buttons["CardShare"].exists, "the card on the basket isn't the basket's own")
        tap(ending.buttons["Back to the basket"].firstMatch, "Back to the basket") {
            ending.staticTexts["MeterPoints"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(ending.staticTexts["MeterPoints"].exists, "End didn't go on to the basket")
        XCTAssertEqual(label(ending.staticTexts["MeterPoints"], "the board's points"), "15 points",
                       "the waiting run's words didn't reach the basket")
        ending.terminate()

        let after = launch([], title: true, reset: false)
        let ended = after.buttons["TitleRun"]
        XCTAssertTrue(ended.waitForExistence(timeout: 60), "the run left the title")
        XCTAssertFalse(label(ended, "the run's button").contains("paused"), "the basket left the run waiting")
        XCTAssertTrue(label(ended, "the run's button").contains("1 word · 15 points"), "the run didn't end with what it had")
        XCTAssertFalse(after.staticTexts["RevealWord"].waitForExistence(timeout: 5), "the card opened a second time")
    }

    // MARK: The button's time

    /// Peach rush's button says its time in words, as the run's own lines and
    /// the website's button do: "1 minute 30 seconds on the clock", or "3
    /// minutes" with Longer clock, never "1:30". The same button is on the
    /// title and on the start.
    func testTheRunsButtonSaysItsTimeInWords() {
        let app = launch(Self.pastBoard, title: true)
        XCTAssertEqual(label(app.buttons["TitleRun"], "the title's Peach rush"),
                       "Peach rush, 1 minute 30 seconds on the clock",
                       "the title's Peach rush doesn't say its time in words")
        app.terminate()

        let longer = launch(Self.pastBoard + ["-coldStart", "1", "-longerClockOn", "1"])
        XCTAssertEqual(label(longer.buttons["StartRush"], "the start's Peach rush"),
                       "Peach rush, 3 minutes on the clock",
                       "the start's Peach rush doesn't say Longer clock's time in words")
    }

    // MARK: The streak

    /// Peach rush's streak (Antoine, 28 November 2026): the days in a row
    /// with a run kept, after the button's own words on the title and the
    /// start, and on the result with today's run in it. The flame and its
    /// count are heard as words.
    func testTheStreakIsOnTheRunsButtonsAndItsResult() {
        let app = launch(Self.pastBoard + ["-seedRuns", "2"], title: true)
        let offer = app.buttons["TitleRun"]
        XCTAssertTrue(offer.waitForExistence(timeout: 60), "a fresh day offers no run")
        XCTAssertTrue(label(offer, "the title's Peach rush").hasSuffix(", streak, 2 days"),
                      "the title's Peach rush doesn't say yesterday's streak")
        app.terminate()

        let cold = launch(Self.pastBoard + ["-seedRuns", "2", "-coldStart", "1"])
        XCTAssertTrue(label(cold.buttons["StartRush"], "the start's Peach rush").hasSuffix(", streak, 2 days"),
                      "the start's Peach rush doesn't say yesterday's streak")
        cold.terminate()

        let over = launch(Self.pastBoard + ["-seedRuns", "2", "-timedRun", "over", "-timedRunCardClosed", "1"])
        let streak = over.descendants(matching: .any).matching(identifier: "RunResultStreak").firstMatch
        XCTAssertEqual(label(streak, "the result's streak"),
                       "Peach rush streak, 3 days", "the result doesn't say the streak with today's run in it")
    }

    func testNoStreakWithNoRunYesterday() {
        let app = launch(Self.pastBoard, title: true)
        let offer = app.buttons["TitleRun"]
        XCTAssertTrue(offer.waitForExistence(timeout: 60), "a fresh day offers no run")
        XCTAssertFalse(label(offer, "the title's Peach rush").contains("streak"),
                       "the title's Peach rush says a streak with no run yesterday")
    }

    /// Today picked in Past days, with a run waiting, lands on the start, its
    /// Peach rush saying the time left (Antoine, 28 November, answer 3). The
    /// start's Play asks End's question, and End opens the basket with the
    /// run's words in it, and its peach of a word's card on it.
    func testTodayFromPastDaysWithARunWaitingLandsOnTheStart() {
        let app = launch(Self.pastBoard + ["-timedRun", "waiting", "-timedRunFindSource", "1"], title: true)
        XCTAssertTrue(waitsPaused(app), "no run waiting on the title")
        let today = app.buttons["ArchiveTodayCell"]
        tap(app.buttons["TitlePastDays"], "Past days") { today.waitForExistence(timeout: 20) }
        tap(today, "today in Past days") { app.buttons["StartRush"].waitForExistence(timeout: 10) }
        assertTheStart(app, "today from Past days, with a run waiting")
        XCTAssertTrue(label(app.buttons["StartRush"], "the start's Peach rush").contains("left"),
                      "the start doesn't say the waiting run's time left")
        tap(app.buttons["StartPlay"], "the start's Play") { app.alerts.firstMatch.waitForExistence(timeout: 10) }
        guard app.alerts.firstMatch.exists else {
            XCTFail("the start's Play went into the basket without asking")
            return
        }
        XCTAssertEqual(label(app.alerts.firstMatch, "End's question"), "End the run?", "the start didn't ask End's question")
        tap(app.alerts.firstMatch.buttons["End"], "End, in the question") {
            app.staticTexts["RevealWord"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(app.buttons["CardShare"].exists, "the run's peach of a word didn't open on the basket as its own")
        tap(app.buttons["Back to the basket"].firstMatch, "Back to the basket") {
            app.staticTexts["MeterPoints"].waitForExistence(timeout: 10)
        }
        XCTAssertTrue(app.staticTexts["MeterPoints"].exists, "End didn't go on to the basket")
        XCTAssertEqual(label(app.staticTexts["MeterPoints"], "the board's points"), "15 points",
                       "the waiting run's words didn't reach the basket")
    }

    // MARK: The clock

    /// Peach rush's two sounds, kept by Antoine on 25 November: `rush-ten` at
    /// 10 seconds left and `rush-end` at time's up, once each, and with Sound
    /// off neither.
    func testTheRunsTwoSoundsPlayAtTenSecondsLeftAndAtTimesUp() {
        let app = launch(["-timedRun", "running", "-runClock", "12", "-exposeSound", "1"])
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 30), "the clock never ran out")
        XCTAssertEqual(label(app.staticTexts["DebugSound"], "the cues asked for"), "rush-ten,rush-end",
                       "the run didn't ask for its two sounds, once each, in order")
        app.terminate()

        let quiet = launch(["-timedRun", "running", "-runClock", "12", "-exposeSound", "1", "-soundOn", "0"])
        XCTAssertTrue(quiet.staticTexts["RunResultHeading"].waitForExistence(timeout: 30), "the clock never ran out")
        XCTAssertEqual(label(quiet.staticTexts["DebugSound"], "the cues asked for"), "none",
                       "with Sound off, the run's sounds still reached the player")
    }

    /// A 12 second clock, run out: "10 seconds left." once, then Time's up
    /// once, and neither of the marks it never reached.
    func testTheTimeIsSpokenAtItsMarksOnly() {
        let app = launch(["-timedRun", "running", "-runClock", "12", "-exposeAnnounced", "1"])
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 30),
                      "the clock never ran out")
        XCTAssertEqual(label(app.staticTexts["RunResultHeading"], "the result's heading"), "Time's up")
        let said = label(app.staticTexts["DebugAnnounced"], "the announcements").components(separatedBy: " | ")
        XCTAssertEqual(said.filter { $0 == "10 seconds left." }.count, 1, "10 seconds left wasn't said once")
        XCTAssertEqual(said.filter { $0.hasPrefix("Time's up.") }.count, 1, "Time's up wasn't said once")
        XCTAssertFalse(said.contains("1 minute left.") || said.contains("30 seconds left."),
                       "a mark the clock never reached was said")
        XCTAssertFalse(said.contains { $0.contains("second") && !$0.hasPrefix("10 ") && !$0.hasPrefix("Started") },
                       "the time was said other than at its marks")
    }

    // MARK: Each line heard whole

    /// What `-exposeSpeech 1` lists once it holds `last`: each line handed to
    /// VoiceOver as "high: ..." or "default: ...", and each it reported
    /// finished as "done: ...", oldest first. Kept with the result, one line
    /// to a row, as "Speech".
    static func speech(_ app: XCUIApplication, through last: String) -> [String] {
        let probe = app.staticTexts["DebugSpeech"]
        let holds = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label CONTAINS %@", last), object: probe)
        guard XCTWaiter.wait(for: [holds], timeout: 40) == .completed else {
            XCTFail("never handed VoiceOver \(last): \(probe.exists ? probe.label : "no probe")")
            return []
        }
        let said = probe.label.components(separatedBy: " | ")
        XCTContext.runActivity(named: "Speech") { activity in
            let readout = XCTAttachment(string: said.joined(separator: "\n"))
            readout.name = "Speech"
            readout.lifetime = .keepAlways
            activity.add(readout)
        }
        return said
    }

    /// In a run as on the board: a find, a refusal and a word found twice,
    /// each at high priority, so Pick word dimming can't cut it off
    /// (`TapTheWell`). The run's own lines go the same way.
    func testEachOutcomesLineInARunGoesSoPickWordDimmingCantCutItOff() {
        let app = launch(["-dayOffset", MarkInTheWell.octoberTwentyFourth, "-timedRun", "running",
                          "-timedRunFreeze", "40", "-exposeSpeech", "1"])
        MarkInTheWell.pick("tel", in: app)
        MarkInTheWell.pick("lyt", in: app)         // not a word
        MarkInTheWell.pick("tel", in: app)         // found already
        let said = Self.speech(app, through: "Already found.")
        XCTAssertEqual(Array(said.suffix(3)), ["high: Mythic find: tel, 5 points.",
                                               "high: lyt: not in the word list.",
                                               "high: Already found."])
        XCTAssertEqual(said.filter { !$0.hasPrefix("high: ") }, [], "a line went at a priority it can be cut off at")
    }

    /// **A find and a time call landing together are each said whole, one
    /// after the other.** Two high-priority lines at once have no documented
    /// outcome, so the game never hands VoiceOver a line while it's still
    /// saying another. `-fakeSpeech 5` stands in for VoiceOver, each line
    /// taking 5 seconds to say. On an 18 second clock, "10 seconds left."
    /// falls due 8 seconds in, so TEL picked anywhere from about 3 to 13
    /// seconds in (here, 5 to 7) is said while the call waits, or waits while
    /// the call is said. The clock leaves a slower machine until 18 seconds
    /// to pick TEL at all: on 14, a pick at 7 seconds was half of it. Five
    /// seconds is under the game's own net (`Announcer.longest`, at least
    /// 6), so each line here waits on the finish report, as it would on a
    /// phone. Which goes first, a time call or a find waiting, is
    /// `AnnouncerTests`'.
    func testAFindAndATimeCallTogetherAreEachSaidWholeOneAtATime() {
        let app = launch(["-dayOffset", MarkInTheWell.octoberTwentyFourth, "-timedRun", "running",
                          "-runClock", "18", "-fakeSpeech", "5", "-exposeSpeech", "1"])
        MarkInTheWell.pick("tel", in: app)
        let said = Self.speech(app, through: "done: Time's up.")
        var saying: [String] = []
        for entry in said {
            if entry.hasPrefix("done: ") {
                saying.removeAll { $0 == String(entry.dropFirst(6)) }
                continue
            }
            let line = entry.drop { $0 != ":" }.dropFirst(2)
            XCTAssertEqual(saying, [], "\(entry) was handed over while VoiceOver was still saying \(saying)")
            saying.append(String(line))
        }
        XCTAssertEqual(said.filter { !$0.hasPrefix("high: ") && !$0.hasPrefix("done: ") }, [],
                       "a line went at a priority it can be cut off at")
        XCTAssertEqual(said.filter { $0 == "high: Mythic find: tel, 5 points." }.count, 1, "TEL's line wasn't said once")
        XCTAssertEqual(said.filter { $0 == "high: 10 seconds left." }.count, 1, "the time call wasn't said once")
    }

    // MARK: Heard as it shows

    /// The well says what it shows: before Start, why the letters are hidden,
    /// and while paused, that the run is. It said "No letters picked yet" over
    /// both, so VoiceOver never heard the ready screen's line (vault,
    /// `reports/2026-11-25 Accessibility Labels.md`, finding 1).
    func testTheWellSaysWhatItShowsBeforeStartAndWhilePaused() {
        let app = launch([], title: true)
        tap(app.buttons["TitleRun"], "the run's button") { app.buttons["RunStart"].waitForExistence(timeout: 5) }
        let ready = app.descendants(matching: .any)["ComposingWell"].firstMatch
        XCTAssertEqual(label(ready, "the ready screen's well"), "Letters show when the clock starts.",
                       "the ready screen's well doesn't say why the letters are hidden")
        app.terminate()

        let paused = launch(["-timedRun", "paused"])
        XCTAssertTrue(paused.buttons["RunResume"].waitForExistence(timeout: 60), "the run didn't pause")
        let well = paused.descendants(matching: .any)["ComposingWell"].firstMatch
        XCTAssertEqual(label(well, "the paused well"), "Paused.", "the paused well doesn't say the run is paused")
    }

    /// While the clock runs, a found word is a word, not a button: nothing
    /// opens mid-run. Each was a button hinted "Shows the definition" that
    /// did nothing (finding 2).
    func testARunsWordsAreNotButtonsWhileTheClockRuns() {
        let app = launch(["-timedRun", "running", "-timedRunFreeze", "40", "-timedRunFindSource", "1"])
        // `RunFinds` names each word in the list, not a container.
        let listed = app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == 'RunFinds' AND label CONTAINS ', the peach of a word, '"))
        XCTAssertTrue(listed.firstMatch.waitForExistence(timeout: 60), "the run's one find isn't listed")
        XCTAssertEqual(app.buttons.matching(identifier: "RunFinds").count, 0,
                       "a run's word is a button while the clock runs")
    }

    /// At the result, a word opens its card and closes onto the result: the
    /// peach of a word its own card, as the result's peach does, and any
    /// other word its definition, whose way out says Close, not "Back to the
    /// basket", since it closes onto the result (Antoine, 25 November).
    func testAResultsWordsOpenTheirCards() {
        let app = launch(["-timedRun", "over", "-timedRunFillBasket", "1", "-timedRunCardClosed", "1"])
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 60), "no result")
        let prose = app.staticTexts["DefinitionProse"]
        // `RunFinds` names each word in the list, not a container.
        func listed(_ kind: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier == 'RunFinds' AND label CONTAINS %@", kind)).firstMatch
        }
        // **A word under the way out is scrolled clear of it first.** The list
        // is newest first, and on a board whose peach of a word the fill finds
        // early, the peach is listed near the end, under On to the basket:
        // XCUITest counts it as on screen and taps its point, which On to the
        // basket takes. That went to the basket, where the owed peach card
        // opened as the basket's, with its Share (27 December 2026). A person
        // scrolls the row up first, and the result's inset lets them. See
        // `ClearOfPinned`.
        func clearOfTheWayOut(_ element: XCUIElement, _ what: String) {
            ClearOfPinned.scroll(what, element, clearOf: "On to the basket", [app.buttons["RunToBasket"]],
                                 in: app, swiping: app.scrollViews.firstMatch, velocity: .slow)
        }

        let word = listed(", in the basket, ")
        clearOfTheWayOut(word, "a word in the run's list")
        tap(word, "a word in the run's list") { prose.waitForExistence(timeout: 5) }
        XCTAssertTrue(prose.exists, "a word at the result didn't open its card")
        XCTAssertFalse(app.buttons.matching(NSPredicate(format: "label ==[c] 'Back to the basket'")).firstMatch.exists,
                       "a word's card from the result says it goes back to the basket")
        let close = app.buttons.matching(NSPredicate(format: "label ==[c] 'Close'")).firstMatch
        tap(close, "the card's Close") { !prose.exists }
        XCTAssertTrue(app.staticTexts["RunResultHeading"].waitForExistence(timeout: 5),
                      "Close didn't go back to the result")

        let peach = listed(", the peach of a word, ")
        clearOfTheWayOut(peach, "the peach of a word in the run's list")
        tap(peach, "the peach of a word in the run's list") {
            app.staticTexts["RevealWord"].waitForExistence(timeout: 5)
        }
        XCTAssertTrue(app.staticTexts["RevealWord"].exists, "the peach of a word at the result didn't open its card")
        XCTAssertFalse(app.buttons["CardShare"].exists, "the run's peach card has a Share")
    }
}
