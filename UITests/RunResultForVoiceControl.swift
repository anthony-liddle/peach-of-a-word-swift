import XCTest

/// When Peach rush's clock runs out, the result tells iOS the layout changed,
/// so Voice Control numbers its buttons.
///
/// **On Antoine's phone** (12 December 2026, Peach Dev from `07948f2`), with
/// "Show numbers" on through a run, the result kept the run's numbers: 3 to
/// 10 sat where the eight tiles were, and On to the basket, Share and Done had
/// none. The result takes the run's place in the same view, which tells iOS
/// nothing, and nothing of the run is left behind it: after the clock runs
/// out, the walk finds the result's three buttons and no tile. So the result
/// says the layout changed (`PeachRushResult`), a notification Voice Control
/// watches for.
///
/// The notification is counted by the app (`AccessibilityWalk`), since
/// XCUITest can't see it. That Voice Control renumbers is a phone check. On 24
/// October's board.
final class RunResultForVoiceControl: XCTestCase {
    func testTheClockRunningOutSaysTheLayoutChanged() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1", "-howToPlaySeen", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-exposeAccessibilityWalk", "1",
            "-timedRun", "ready", "-runClock", "6",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ]
        app.launch()
        let start = app.buttons["RunStart"]
        XCTAssertTrue(start.waitForExistence(timeout: 60), "no Peach rush")
        start.tap()
        XCTAssertTrue(app.buttons["RunLeave"].waitForExistence(timeout: 10), "the run didn't start")
        let running = AccessibilityWalk.read(app, timeout: 2)
        XCTAssertTrue(running.names.contains { $0.label.hasPrefix("Letter ") }, "no tiles in the run")

        XCTAssertTrue(app.buttons["RunToBasket"].waitForExistence(timeout: 30), "the clock never ran out")
        let over = AccessibilityWalk.read(app)
        XCTAssertGreaterThan(over.layoutChanges, running.layoutChanges,
                             "the result didn't say the layout changed")
        XCTAssertEqual(over.names.map(\.label), ["On to the basket", "Share", "Done"],
                       "the result isn't alone: \(over.names.map(\.label))")
    }
}
