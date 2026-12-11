import XCTest

/// The controls whose text grows to AX1 and stops: the board's pills, Peach
/// rush's Start, Resume and End, the run's result buttons, the cards' and the
/// rarity sheets' ways out, and the start's Play and Peach rush with its
/// streak. Past AX1 their words stay the size they were, so a long press at
/// the accessibility sizes shows them large, in the Large Content Viewer
/// (vault, `reports/2026-11-25 Accessibility Labels.md`, fix 14). The run's
/// clock and tally too, which stop with End though they're text (Antoine,
/// 11 December 2026: a run depends on its clock).
///
/// What the viewer would show is asked of the app (`AccessibilityWalk`), since
/// XCUITest can't see it. That it appears under a finger is a phone check, in
/// 1.5's Submission Kit. On 24 October's board, every launch. Nothing here
/// names a board's word.
final class LargeContentOnCappedControls: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1", "-howToPlaySeen", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-exposeAccessibilityWalk", "1",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ] + extra
        app.launch()
        return app
    }

    /// The control, found by `identifier` or else by its label, shows a title
    /// large, and the title starts with `expected`.
    private func check(_ app: XCUIApplication, _ walk: AccessibilityWalk, identifier: String? = nil,
                       label: String? = nil, expected: String, on screen: String,
                       file: StaticString = #filePath, line: UInt = #line) {
        let said = identifier.map { app.descendants(matching: .any)[$0].firstMatch.label } ?? label ?? ""
        XCTAssertFalse(said.isEmpty, "\(screen): no \(identifier ?? expected) to press", file: file, line: line)
        guard let title = walk.shown.first(where: { $0.label == said })?.title else {
            XCTFail("\(screen): a long press on \(identifier ?? said) shows nothing large", file: file, line: line)
            return
        }
        XCTAssertTrue(title.hasPrefix(expected),
                      "\(screen): \(identifier ?? said) shows \"\(title)\", not \"\(expected)\"", file: file, line: line)
    }

    func testTheBoardsPills() {
        let app = launch(["-seedBoard", "24", "-tapTiles", "0,1"])
        XCTAssertTrue(app.staticTexts["MeterPoints"].waitForExistence(timeout: 60), "no board")
        let walk = AccessibilityWalk.read(app)
        for name in ["Shuffle", "Pick word", "Clear", "Delete last letter"] {
            check(app, walk, label: name, expected: name, on: "the board")
        }
    }

    func testTheStartsTwoButtonsAndTheStreak() {
        let app = launch(["-coldStart", "1", "-seedRuns", "3"])
        XCTAssertTrue(app.buttons["StartRush"].waitForExistence(timeout: 60), "no start")
        let walk = AccessibilityWalk.read(app)
        check(app, walk, identifier: "StartPlay", expected: "Play", on: "the start")
        check(app, walk, identifier: "StartRush", expected: "Peach rush", on: "the start")
        let rush = walk.shown.first { $0.label == app.buttons["StartRush"].label }?.title ?? ""
        XCTAssertTrue(rush.contains("3"), "the start: Peach rush shows \"\(rush)\", without its streak of 3")
    }

    func testPeachRushStartResumeAndEnd() {
        let ready = launch(["-timedRun", "ready"])
        XCTAssertTrue(ready.buttons["RunStart"].waitForExistence(timeout: 60), "no Start")
        check(ready, AccessibilityWalk.read(ready), identifier: "RunStart", expected: "Start", on: "Peach rush")
        ready.terminate()

        let paused = launch(["-timedRun", "paused"])
        XCTAssertTrue(paused.buttons["RunResume"].waitForExistence(timeout: 60), "no Resume")
        check(paused, AccessibilityWalk.read(paused), identifier: "RunResume", expected: "Resume", on: "Peach rush")
        paused.terminate()

        let running = launch(["-timedRun", "running", "-timedRunFreeze", "52"])
        XCTAssertTrue(running.buttons["RunLeave"].waitForExistence(timeout: 60), "no End")
        check(running, AccessibilityWalk.read(running), identifier: "RunLeave", expected: "End", on: "Peach rush")
    }

    /// The time left as drawn, and the points and words, on a run frozen at 52
    /// seconds.
    func testTheRunsClockAndTally() {
        let app = launch(["-timedRun", "running", "-timedRunFreeze", "52"])
        XCTAssertTrue(app.descendants(matching: .any)["RunClock"].waitForExistence(timeout: 60), "no clock")
        let walk = AccessibilityWalk.read(app)
        check(app, walk, identifier: "RunClock", expected: "0:52", on: "Peach rush")
        check(app, walk, identifier: "RunTally", expected: "0 points, 0 words", on: "Peach rush")
    }

    func testTheRunsResultButtons() {
        let app = launch(["-timedRun", "over", "-timedRunCardClosed", "1"])
        XCTAssertTrue(app.buttons["RunToBasket"].waitForExistence(timeout: 60), "no result")
        let walk = AccessibilityWalk.read(app)
        check(app, walk, identifier: "RunToBasket", expected: "On to the basket", on: "the result")
        check(app, walk, identifier: "RunShare", expected: "Share", on: "the result")
        check(app, walk, identifier: "RunDone", expected: "Done", on: "the result")
    }

    func testTheCardsWayOutAndShare() {
        let definition = launch(["-seedBoard", "24", "-definitionCard", "tel"])
        let back = definition.buttons["Back to the basket"]
        XCTAssertTrue(back.waitForExistence(timeout: 60), "no definition card")
        check(definition, AccessibilityWalk.read(definition), label: "Back to the basket",
              expected: "Back to the basket", on: "the definition card")
        definition.terminate()

        let peach = launch(["-revealCard", "withdraw"])
        XCTAssertTrue(peach.descendants(matching: .any)["CardShare"].waitForExistence(timeout: 60), "no peach card")
        let walk = AccessibilityWalk.read(peach)
        check(peach, walk, label: "Back to the basket", expected: "Back to the basket", on: "the peach card")
        check(peach, walk, identifier: "CardShare", expected: "Share", on: "the peach card")
        peach.terminate()

        let crown = launch(["-seedBoard", "almost", "-exposeFindNext", "1", "-reduceMotion", "1"])
        let fill = crown.buttons["DebugFillBasket"]
        XCTAssertTrue(fill.waitForExistence(timeout: 60), "no basket to fill")
        fill.tap()
        XCTAssertTrue(crown.buttons["Keep playing"].waitForExistence(timeout: 10), "no crown card")
        let crowned = AccessibilityWalk.read(crown)
        check(crown, crowned, label: "Keep playing", expected: "Keep playing", on: "the crown card")
        check(crown, crowned, identifier: "CardShare", expected: "Share", on: "the crown card")
    }

    func testTheRaritySheetsWayBack() {
        let app = launch(["-seedBoard", "24", "-openRung", "Uncommon"])
        XCTAssertTrue(app.buttons["Back to the basket"].waitForExistence(timeout: 60), "no rarity sheet")
        check(app, AccessibilityWalk.read(app), label: "Back to the basket",
              expected: "Back to the basket", on: "the rarity sheet")
    }
}
