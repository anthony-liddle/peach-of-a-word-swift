import XCTest

/// Peach rush at every text size: the run's clock, its rack and its controls
/// all on screen at rest, and on the title, its button under Play where the
/// title fits.
///
/// On an SE at AX5 the prototype measured half a point between the rack's last
/// row and the pinned controls (`reports/2026-11-24 Timed Mode.md`). This holds
/// the row above the controls at every size, and says so when it isn't.
///
/// **The run's controls and tiles are given time to settle** once the clock
/// is up, as `RackAtLargeText` gives the board's. Read once, the moment the
/// clock appeared, the first test failed at XXL on three CI runs of 5 December
/// 2026, "a control or a tile isn't there", and passed on two others with the
/// same classes before it. The failure's screen recording showed the run's
/// board and its controls drawn 0.2 seconds before `Shuffle` was read as
/// absent: the same settling `RackAtLargeText` met. A control that is really
/// missing never comes, so it still fails, after `RackAtLargeText.settle`.
final class PeachRushAtEverySize: XCTestCase {
    private func launch(_ size: String, _ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-UIPreferredContentSizeCategoryName", size] + extra
        app.launch()
        return app
    }

    private func name(_ size: String) -> String {
        size.replacingOccurrences(of: "UICTContentSizeCategory", with: "")
    }

    func testTheRunFitsAtRestAtEverySize() {
        for size in RackAtLargeText.sizes {
            let app = launch(size, ["-timedRun", "running", "-timedRunFreeze", "52"])
            defer { app.terminate() }
            let at = name(size)
            let window = app.windows.firstMatch.frame
            let clock = app.staticTexts["RunClock"]
            guard clock.waitForExistence(timeout: 60) else {
                XCTFail("\(at): no run")
                continue
            }
            XCTAssertTrue(window.contains(clock.frame), "\(at): the clock isn't on screen")
            let letters = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Letter'"))
            let controls = [app.buttons["Shuffle"], app.buttons["Clear"], app.buttons["Delete last letter"]]
            // Read once, and waited on only if that read says no, so a run in
            // which all of them are there costs no polling.
            let there = { letters.count == 8 && controls.allSatisfy { $0.exists } }
            if !there() {
                let came = XCTWaiter().wait(for: [expectation(
                    for: NSPredicate { _, _ in there() }, evaluatedWith: app)],
                    timeout: RackAtLargeText.settle) == .completed
                print("PeachRushAtEverySize: \(at): the controls and tiles weren't all there when the "
                      + "clock was, and " + (came ? "came in the wait" : "hadn't come after the wait"))
            }
            let tiles = letters.allElementsBoundByIndex
            XCTAssertEqual(tiles.count, 8, "\(at): not every letter is there")
            // Read only what's there: a read of a missing element makes
            // XCUITest print the whole tree, the rack's letters among it.
            guard controls.allSatisfy({ $0.exists }), tiles.allSatisfy({ $0.exists }) else {
                XCTFail("\(at): a control or a tile isn't there, \(Int(RackAtLargeText.settle))s after the clock")
                continue
            }
            for control in controls {
                XCTAssertTrue(window.contains(control.frame), "\(at): a control isn't on screen")
            }
            let rackFoot = tiles.map { $0.frame.maxY }.max() ?? 0
            let controlsTop = controls.map { $0.frame.minY }.min() ?? 0
            XCTAssertLessThanOrEqual(rackFoot, controlsTop + 0.5,
                                     "\(at): the rack's last row runs under the controls by \(rackFoot - controlsTop)pt")
        }
    }

    /// At L, the title fits on every phone, and the run's button is directly
    /// under Play, above Past days.
    func testTheRunsButtonIsUnderPlayAtL() {
        let app = launch("UICTContentSizeCategoryL", ["-showTitle", "1", "-titleLastShownDay", "never"])
        defer { app.terminate() }
        let run = app.buttons["TitleRun"]
        XCTAssertTrue(run.waitForExistence(timeout: 60), "no run on the title")
        guard app.buttons["TitlePlay"].exists, app.buttons["TitlePastDays"].exists else {
            XCTFail("Play or Past days isn't on the title")
            return
        }
        let play = app.buttons["TitlePlay"].frame
        let pastDays = app.buttons["TitlePastDays"].frame
        XCTAssertGreaterThanOrEqual(run.frame.minY, play.maxY, "the run's button isn't under Play")
        XCTAssertLessThan(run.frame.minY - play.maxY, 24, "something sits between Play and the run's button")
        XCTAssertGreaterThan(pastDays.minY, run.frame.maxY, "the run's button isn't above Past days")
        XCTAssertTrue(app.windows.firstMatch.frame.contains(pastDays), "the title scrolls at L")
    }
}
