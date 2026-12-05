import XCTest

/// **Continue puts VoiceOver at the top of the board.**
///
/// The title is laid over the board, and the board is built only once the
/// title has gone, so VoiceOver lost the element it was on and took whatever
/// sat nearest. On Antoine's first VoiceOver sitting with 1.5, Continue opened
/// the board with VoiceOver on Pick word, about where Continue had been. It
/// should start at the top: the way back to the title.
///
/// Before the fix, on an iPhone 17 Pro with iOS 27.0, it landed at the top at
/// M, L, XL, XXXL and AX2, but on Pick word at AX1, on Shuffle at AX3, where
/// the pinned controls come first in VoiceOver's order, and on a letter tile
/// at AX5. So it runs at L and at those three, and at AX3 under Reduce Motion,
/// where the title goes in a cut rather than a fade.
///
/// **Where it starts, not only where it ends:** every line VoiceOver speaks
/// from the double tap on is read, so a first stop on Pick word fails even
/// if the focus then moves to the top.
///
/// **Only with iOS 27,** whose `XCUIVoiceOverService` turns VoiceOver on in
/// the simulator and says what it speaks. CI builds with Xcode 26.6, whose SDK
/// has no such type, so everything that names it is behind
/// `#if compiler(>=6.4)`, the Swift that comes with Xcode 27: `#available`
/// guards only at run time. Built there, and run on iOS 26, both tests skip.
/// Run them with Xcode 27 on an iOS 27 simulator.
final class VoiceOverStartsAtTheTop: XCTestCase {
    static let sizes = [("L", "UICTContentSizeCategoryL", false),
                        ("AX1", "UICTContentSizeCategoryAccessibilityM", false),
                        ("AX3", "UICTContentSizeCategoryAccessibilityXL", false),
                        ("AX5", "UICTContentSizeCategoryAccessibilityXXXL", false),
                        ("AX3 under Reduce Motion", "UICTContentSizeCategoryAccessibilityXL", true)]

    override func setUp() { continueAfterFailure = true }

    #if compiler(>=6.4)
    override func tearDown() {
        if #available(iOS 27.0, *) {
            MainActor.assumeIsolated {
                let vo = XCUIDevice.shared.voiceOverService
                if vo.isEnabled { try? vo.disable() }
            }
        }
    }

    /// Every line VoiceOver speaks for three seconds, each once, in order.
    @available(iOS 27.0, *)
    @MainActor
    private func heard(_ vo: XCUIVoiceOverService) throws -> [String] {
        var lines: [String] = []
        for _ in 0..<15 {
            let line = try vo.currentSpeech().utterance
            if lines.last != line { lines.append(line) }
            usleep(200_000)
        }
        return lines
    }

    /// A line as a failure message may print it: a letter's tile is named as
    /// one, so no board's letters reach a log.
    private func shown(_ line: String) -> String {
        line.hasPrefix("Letter") ? "a letter tile" : "\"\(line)\""
    }

    /// Continue with VoiceOver on: a tap moves its focus, a double tap
    /// activates what it's on.
    @available(iOS 27.0, *)
    @MainActor
    private func continueWithVoiceOver(_ play: XCUIElement) throws -> (XCUIVoiceOverService, [String]) {
        let vo = XCUIDevice.shared.voiceOverService
        try vo.enable()
        sleep(2)
        play.tap()
        sleep(1)
        play.doubleTap()
        return (vo, try heard(vo))
    }
    #endif

    @MainActor
    func testContinueLandsOnTheWayBackToTheTitle() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        for (size, category, reduceMotion) in Self.sizes {
            let app = XCUIApplication()
            app.launchArguments = ["-showTitle", "1", "-titleLastShownDay", "never",
                                   "-resetProgress", "1", "-howToPlaySeen", "1",
                                   "-dayOffset", MarkInTheWell.octoberTwentyFourth, "-seedBoard", "8",
                                   "-UIPreferredContentSizeCategoryName", category]
                + (reduceMotion ? ["-reduceMotion", "1"] : [])
            app.launch()
            // Continue, once the seeded board has loaded: before, it's Play.
            let play = app.buttons.matching(NSPredicate(format: "identifier == 'TitlePlay' AND label BEGINSWITH[c] 'Continue'")).firstMatch
            XCTAssertTrue(play.waitForExistence(timeout: 60), "at \(size) the title's button never said Continue")

            let (vo, lines) = try continueWithVoiceOver(play)
            let home = app.buttons["BoardHome"]
            XCTAssertTrue(home.waitForExistence(timeout: 10), "at \(size) Continue didn't open the board")
            // VoiceOver speaks the title's button as it's drawn, in capitals.
            let isHome = { (line: String) in line.lowercased().hasPrefix(home.label.lowercased()) }
            let stray = lines.first { !$0.lowercased().hasPrefix("continue") && !isHome($0) }
            print("HEARD at \(size): \(lines.map(shown).joined(separator: " | "))")
            // A Bool, not XCTAssertNil, which would print the line itself.
            XCTAssertTrue(stray == nil, "at \(size) VoiceOver stopped on \(stray.map(shown) ?? "") before the way back to the title")
            XCTAssertTrue(lines.last.map(isHome) == true,
                          "at \(size) VoiceOver ended on \(lines.last.map(shown) ?? "nothing"), not the way back to the title")
            try vo.disable()
            sleep(1)
            app.terminate()
        }
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }

    /// A run that filled the basket leaves its card owed to the next time the
    /// basket opens. VoiceOver stays in the card: the way back is behind it.
    ///
    /// It passed with the app's guard for cards taken out as well: the sheet
    /// kept VoiceOver by itself. So it holds what she hears, not the guard.
    @MainActor
    func testAnOwedCardKeepsVoiceOver() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        let run = XCUIApplication()
        run.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-timedRun", "over", "-timedRunFillBasket", "1"]
        run.launch()
        XCTAssertTrue(run.staticTexts["RunResultHeading"].waitForExistence(timeout: 30), "no run's result")
        run.terminate()

        let app = XCUIApplication()
        app.launchArguments = ["-howToPlaySeen", "1", "-showTitle", "1", "-titleLastShownDay", "never"]
        app.launch()
        let play = app.buttons["TitlePlay"]
        XCTAssertTrue(play.waitForExistence(timeout: 60), "no title")
        let (vo, lines) = try continueWithVoiceOver(play)
        XCTAssertTrue(app.staticTexts["CompletionHeadline"].waitForExistence(timeout: 10),
                      "the owed card didn't open")
        try vo.disable()
        sleep(1)
        // The way back's name is read once the card is closed: a sheet hides
        // what's behind it from the test as well. Its middle, since at its
        // first height the card can show only the button's top edge.
        let keep = app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Keep playing")).firstMatch
        XCTAssertTrue(keep.waitForExistence(timeout: 5), "the card has no Keep playing")
        keep.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)).tap()
        let home = app.buttons["BoardHome"]
        XCTAssertTrue(home.waitForExistence(timeout: 10), "the card didn't close onto the board")
        // Not printed: the card's lines can carry the board's words.
        XCTAssertFalse(lines.contains { $0.lowercased().hasPrefix(home.label.lowercased()) },
                       "VoiceOver went to the way back, behind the card")
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }
}
