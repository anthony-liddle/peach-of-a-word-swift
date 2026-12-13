import XCTest

/// **Swiping right from "Time's up" reaches On to the basket, Share and Done.**
///
/// On Antoine's last VoiceOver sitting for 1.5 (12 December 2026, Peach Dev
/// from `ff309a3`), the run's result read "Time's up" in full, but he couldn't
/// get to On to the basket: swiping right went on through the result and came
/// back round to "Time's up". On an iOS 27 simulator, before the fix and on
/// the commit before #176 alike, VoiceOver's order put the three buttons
/// first, ahead of the result's name and its heading: On to the basket,
/// Share, Done, then PEACH RUSH, "Time's up", the words and points, the
/// streak, the peach, and the finds. From "Time's up", swiping right ended at
/// the last of those and never reached the buttons. The buttons are pinned
/// under the result, and a pinned inset comes ahead of what it's pinned under
/// unless it's sorted after it.
///
/// **Two ways in:** the clock running out on a run with no finds, at L, as
/// he played it; and a result with every word found, its peach card closed,
/// at AX3, where the finds run long and the result scrolls.
///
/// **Two checks.** `testTheWayOnComesLast` reads VoiceOver's order from the app
/// (`AccessibilityWalk`), which CI runs. `testSwipingRightFromTimesUpReachesTheWayOn`
/// swipes with VoiceOver itself, which needs iOS 27's `XCUIVoiceOverService`.
/// CI builds with Xcode 26.6, whose SDK has none, so everything naming it is
/// behind `#if compiler(>=6.4)` and the test skips there, as
/// `VoiceOverStartsAtTheTop` does. Run it with Xcode 27 on an iOS 27 simulator.
///
/// On 24 October's board. Nothing printed names a word: a line that isn't the
/// result's own is printed as "another element".
final class RunResultForVoiceOver: XCTestCase {
    private static let wayOn = ["On to the basket", "Share", "Done"]

    private struct Way {
        let name: String
        let size: String
        let launch: [String]
        /// Whether the clock has to be started and run out.
        let clock: Bool
    }

    private static let ways = [
        Way(name: "the clock running out, at L", size: "UICTContentSizeCategoryL",
            launch: ["-timedRun", "ready", "-runClock", "6"], clock: true),
        Way(name: "every word found, at AX3", size: "UICTContentSizeCategoryAccessibilityXL",
            launch: ["-timedRun", "over", "-timedRunFillBasket", "1", "-timedRunCardClosed", "1"],
            clock: false),
    ]

    override func setUp() { continueAfterFailure = true }

    private func launch(_ way: Way, walk: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1", "-howToPlaySeen", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-UIPreferredContentSizeCategoryName", way.size,
        ] + (walk ? ["-exposeAccessibilityWalk", "1"] : []) + way.launch
        app.launch()
        return app
    }

    /// A line as a failure message may print it: the result's own lines as
    /// they are, anything else, a find or a definition, unnamed.
    private static func shown(_ line: String) -> String {
        let own = wayOn + ["Time's up", "PEACH RUSH", "Peach rush streak", "The peach of a word"]
        if own.contains(where: { line.lowercased().hasPrefix($0.lowercased()) })
            || line.range(of: #"^\d+ ?, (words?|points?)$"#, options: .regularExpression) != nil {
            return "\"\(line)\""
        }
        return "another element"
    }

    /// VoiceOver's order, read from the app: "Time's up" before the three
    /// buttons, and the three buttons last.
    func testTheWayOnComesLast() {
        for way in Self.ways {
            let app = launch(way, walk: true)
            if way.clock {
                let start = app.buttons["RunStart"]
                XCTAssertTrue(start.waitForExistence(timeout: 60), "\(way.name): no Peach rush")
                start.tap()
            }
            XCTAssertTrue(app.buttons["RunToBasket"].waitForExistence(timeout: 60),
                          "\(way.name): no result")
            let order = AccessibilityWalk.read(app).order
            let heading = order.firstIndex(of: "Time's up")
            let last = Array(order.suffix(Self.wayOn.count))
            XCTAssertNotNil(heading, "\(way.name): no \"Time's up\" in VoiceOver's order")
            XCTAssertEqual(last.map(Self.shown), Self.wayOn.map { "\"\($0)\"" },
                           "\(way.name): VoiceOver's order doesn't end with the way on; "
                           + "the buttons are at \(Self.wayOn.map { order.firstIndex(of: $0).map { $0 + 1 } ?? 0 }) "
                           + "of \(order.count), \"Time's up\" at \((heading ?? -1) + 1)")
            app.terminate()
        }
    }

    #if compiler(>=6.4)
    override func tearDown() {
        if #available(iOS 27.0, *) {
            MainActor.assumeIsolated {
                let vo = XCUIDevice.shared.voiceOverService
                if vo.isEnabled { try? vo.disable() }
            }
        }
    }

    /// One swipe right: what VoiceOver says for where it lands.
    @available(iOS 27.0, *)
    @MainActor
    private func next(_ vo: XCUIVoiceOverService) throws -> String {
        let line = try vo.moveForward().utterance
        usleep(400_000)
        return line
    }
    #endif

    /// With VoiceOver: focus "Time's up", then swipe right. On to the basket
    /// comes within the result's length, then Share, then Done, and "Time's
    /// up" doesn't come round again on the way or one swipe after.
    @MainActor
    func testSwipingRightFromTimesUpReachesTheWayOn() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        for way in Self.ways {
            // No walk: its line is an element of its own, in a window of its
            // own, which VoiceOver could meet.
            let app = launch(way, walk: false)
            let vo = XCUIDevice.shared.voiceOverService
            if way.clock {
                // Started as he started it, with VoiceOver on.
                let start = app.buttons["RunStart"]
                XCTAssertTrue(start.waitForExistence(timeout: 60), "\(way.name): no Peach rush")
                try vo.enable()
                sleep(2)
                start.tap()
                sleep(1)
                start.doubleTap()
            } else {
                XCTAssertTrue(app.buttons["RunToBasket"].waitForExistence(timeout: 60),
                              "\(way.name): no result")
                try vo.enable()
                sleep(2)
            }
            let heading = app.staticTexts["RunResultHeading"]
            XCTAssertTrue(heading.waitForExistence(timeout: 30), "\(way.name): no result")
            // The time's-up line said, and the focus settled, before moving it.
            sleep(3)
            heading.tap()
            sleep(1)
            let on = try vo.currentSpeech().utterance
            XCTAssertTrue(on.hasPrefix("Time's up"), "\(way.name): VoiceOver isn't on \"Time's up\" but on \(Self.shown(on))")

            var heard: [String] = []
            for _ in 0..<90 {
                let line = try next(vo)
                heard.append(line)
                if line.lowercased().hasPrefix("on to the basket") || line.hasPrefix("Time's up") { break }
            }
            print("HEARD \(way.name): \(heard.map(Self.shown).joined(separator: " | "))")
            XCTAssertTrue(heard.last?.lowercased().hasPrefix("on to the basket") == true,
                          "\(way.name): swiping right from \"Time's up\" didn't reach On to the basket; "
                          + "it ended on \(heard.last.map(Self.shown) ?? "nothing") after \(heard.count) swipes")
            let share = try next(vo)
            let done = try next(vo)
            let after = try next(vo)
            XCTAssertTrue(share.lowercased().hasPrefix("share"), "\(way.name): after On to the basket came \(Self.shown(share))")
            XCTAssertTrue(done.lowercased().hasPrefix("done"), "\(way.name): after Share came \(Self.shown(done))")
            XCTAssertFalse(after.hasPrefix("Time's up"), "\(way.name): one swipe past Done went back to \"Time's up\"")
            try vo.disable()
            sleep(1)
            app.terminate()
        }
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }
}
