import XCTest

/// The flag for the ways people play without the screen's default text or
/// without touch, to the standard 1.5 brought the rest of the game to (vault,
/// `reports/2026-11-25 Accessibility Labels.md`):
/// - **Larger Text:** the card's flag shows its words beside its glyph
///   (Antoine, 14 December), and the words grow with the text, so the flag
///   has no Large Content Viewer: nothing about it stops at a size. The
///   well's flag, the glyph alone, has one (`RefusedWordFlag`).
/// - **VoiceOver:** "Flagged." goes through the game's one announcer at high
///   priority, as every other line has since fix 17, and the picker and Your
///   flags read top to bottom with their way out last, each under a heading.
///   Once a word is flagged, VoiceOver lands on the card's line, which has
///   taken the flag's place (Antoine, 14 December).
/// - **Voice Control:** each of the flag's controls answers to the words it
///   shows, and none is known only by a name with "to" in it.
///
/// What the viewer would show, the headings, the order and Voice Control's
/// names are asked of the app (`AccessibilityWalk`), since XCUITest can't see
/// them, and what is handed to VoiceOver of `SpeechLog`. A phone says what is
/// heard; the Submission Kit's 1.6 checks do that.
///
/// On 18 November 2026's board, every launch, as `FlagOnTheCards`. No word is
/// printed: a message names the element, never what it says.
final class FlagForAssistiveTech: XCTestCase {
    private func launch(_ extra: [String], size: String = "L") -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
                               "-resetProgress", "1", "-howToPlaySeen", "1", "-seedBoard", "almost"]
            + MissedBoard.pastBoard + extra
        app.launch()
        return app
    }

    /// A basket word's card, from its chip.
    private func openBasketWordsCard(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["FoundSummaryCount"].waitForExistence(timeout: 40), "no board")
        // Not the walk's own line, which lists every label on the screen.
        let chip = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@ AND identifier != %@",
                        ", in the basket, ", " point", "DebugAccessibilityWalk")
        ).firstMatch
        XCTAssertTrue(chip.exists, "no basket word's chip")
        chip.tap()
        XCTAssertTrue(app.staticTexts["DefinitionProse"].waitForExistence(timeout: 10), "the card did not open")
    }

    /// The card's flag, scrolled wholly into view.
    @discardableResult
    private func cardFlag(_ app: XCUIApplication) -> XCUIElement {
        let flag = app.buttons["CardFlag"]
        XCTAssertTrue(flag.waitForExistence(timeout: 10), "the card has no flag")
        for _ in 0..<8 where !(flag.isHittable && app.windows.firstMatch.frame.contains(flag.frame)) {
            app.scrollViews.containing(.button, identifier: "CardFlag").firstMatch.swipeUp()
        }
        return flag
    }

    private func button(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The card's line once flagged, in the flag's place.
    private func flaggedLine(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["CardFlagged"]
    }

    /// From a flagged card to Your flags: the line reopens the choices while
    /// reasons are left, and the choices' way to Your flags is under Cancel.
    private func openYourFlagsFromTheLine(_ app: XCUIApplication) {
        let line = flaggedLine(app)
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the flagged card has no line")
        line.tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the line didn't reopen the choices")
        let link = button(app, "Your flags")
        for _ in 0..<8 where !(link.exists && link.isHittable) { app.scrollViews["FlagPicker"].swipeUp() }
        link.tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "Your flags did not open")
    }

    /// VoiceOver's order without the system's grabber, which every sheet with
    /// a drag indicator has, after the sheet's own elements.
    private func ownOrder(_ walk: AccessibilityWalk) -> [String] {
        walk.order.filter { $0 != "Sheet Grabber" }
    }

    private func names(_ walk: AccessibilityWalk, _ label: String) -> [String] {
        walk.names.first { $0.label == label }?.names ?? []
    }

    /// Whether "to" is one of the name's words, as `VoiceControlNames.hasTo`.
    private func hasTo(_ name: String) -> Bool {
        name.lowercased().split { !$0.isLetter && $0 != "'" }.contains("to")
    }

    // MARK: - Larger Text

    /// At an accessibility size the card's flag shows its words, which grow,
    /// so a long press has nothing larger to show: no Large Content Viewer,
    /// which is for a control that stops growing. Its words are whole at AX5
    /// (`FlagOnTheCards`).
    func testTheCardsFlagShowsItsWordsSoNeedsNoLargeContentViewer() {
        let app = launch(["-exposeAccessibilityWalk", "1"], size: "AccessibilityL")
        openBasketWordsCard(app)
        cardFlag(app)
        let walk = AccessibilityWalk.read(app)
        XCTAssertNil(walk.shown.first { $0.label == "Flag this word" },
                     "the card's flag has a Large Content Viewer, where its words grow")
    }

    // MARK: - VoiceOver

    /// "Flagged." handed to VoiceOver through the game's one announcer at high
    /// priority, so nothing that changes on the card as the picker closes can
    /// cut it off. Alone once sent, as the card no longer says "Sent"
    /// (Antoine, 14 December); "Flagged. Waiting to send." while it waits.
    func testFlaggedIsSaidThroughTheGamesAnnouncer() {
        let app = launch(["-flagServer", "took", "-exposeSpeech", "1"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        button(app, "It's not a real word").tap()
        let said = PeachRush.speech(app, through: "Flagged.").filter { !$0.hasPrefix("done: ") }
        XCTAssertTrue(said == ["high: Flagged."], "the flag wasn't said once, at high priority, and alone")
    }

    /// The picker reads from its title, a heading, through its groups, each
    /// under a heading of its own, to Cancel, last.
    ///
    /// **Its own elements, from its title on.** With the picker up, the walk
    /// finds no modal presentation in the window, so it reads the board and
    /// the card under the picker first. VoiceOver itself doesn't reach them:
    /// `testVoiceOverStaysInThePicker` asks it, on iOS 27.
    func testThePickerReadsTopToBottomWithCancelLast() {
        let app = launch(["-exposeAccessibilityWalk", "1"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        let title = app.staticTexts["FlagPickerTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the picker did not open")
        let walk = AccessibilityWalk.read(app)
        // Compared, never printed: the title, and the card under it, name the word.
        guard let start = ownOrder(walk).lastIndex(of: title.label) else {
            return XCTFail("VoiceOver never meets the picker's title")
        }
        let picker = Array(ownOrder(walk)[start...])
        XCTAssertTrue(picker.dropFirst().first == "Take it out", "the first group doesn't follow the title")
        XCTAssertTrue(picker.last == "Cancel", "Cancel isn't the last of the picker's elements")
        XCTAssertTrue(walk.headings.filter { picker.contains($0) }
                        == [title.label, "Take it out", "Fix its card", "Its grade"],
                      "the picker's title and its groups aren't headings, in order")
    }

    /// Your flags reads from its title, a heading, through each flag and the
    /// note, to Close, last.
    func testYourFlagsReadsTopToBottomWithCloseLast() {
        let app = launch(["-exposeAccessibilityWalk", "1"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        button(app, "It's offensive").tap()
        openYourFlagsFromTheLine(app)
        let walk = AccessibilityWalk.read(app)
        // Compared, never printed: a row names its word.
        XCTAssertTrue(ownOrder(walk).first == "Your flags", "VoiceOver doesn't start Your flags at its title")
        XCTAssertTrue(ownOrder(walk).last == "Close", "Close isn't the last of Your flags' elements")
        XCTAssertTrue(walk.headings.contains("Your flags"), "Your flags' title isn't a heading")
    }

    // MARK: - Voice Control

    /// Each control the flag adds answers to the words it shows, and no
    /// control on the flag's screens is known only by names with "to" in them,
    /// which Voice Control won't take in a "Tap" command (#176).
    func testTheFlagsControlsAnswerToTheirWords() {
        let app = launch(["-exposeAccessibilityWalk", "1"])
        openBasketWordsCard(app)
        cardFlag(app)
        var walk = AccessibilityWalk.read(app)
        XCTAssertTrue(names(walk, "Flag this word").contains("Flag this word"), "the card's flag has no name")

        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        walk = AccessibilityWalk.read(app)
        for choice in ["It's not a real word", "It's offensive", "The definition is wrong",
                       "It's rarer than a basket word", "Cancel"] {
            XCTAssertEqual(names(walk, choice).first, choice, "the picker: \(choice) isn't known by its words")
        }
        checkNoNameOnlyWithTo(walk, on: "the picker")
        button(app, "It's offensive").tap()

        // The line answers to "Flagged", its first word. While reasons are
        // left it reopens the choices, so it doesn't answer to "Your flags".
        let line = flaggedLine(app)
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the flagged card has no line")
        walk = AccessibilityWalk.read(app)
        XCTAssertEqual(names(walk, line.label), ["Flagged"], "the line isn't known as Flagged, and only that")
        checkNoNameOnlyWithTo(walk, on: "the flagged card")

        // The choices again: the reason flagged isn't a control, and the way
        // to Your flags is known by its words.
        line.tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the line didn't reopen the choices")
        walk = AccessibilityWalk.read(app)
        XCTAssertTrue(names(walk, "It's offensive, flagged").isEmpty, "the reason flagged is a control")
        XCTAssertEqual(names(walk, "Your flags").first, "Your flags", "the choices' way to Your flags isn't known by its words")
        checkNoNameOnlyWithTo(walk, on: "the choices again")
        app.scrollViews["FlagPicker"].swipeUp()
        button(app, "Your flags").tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "Your flags did not open")
        walk = AccessibilityWalk.read(app)
        XCTAssertEqual(names(walk, "Take back").first, "Take back", "Take back isn't known by its words")
        XCTAssertEqual(names(walk, "Close").first, "Close", "Close isn't known by its words")
        checkNoNameOnlyWithTo(walk, on: "Your flags")
    }

    private func checkNoNameOnlyWithTo(_ walk: AccessibilityWalk, on screen: String,
                                       file: StaticString = #filePath, line: UInt = #line) {
        for control in walk.names where !control.names.isEmpty && control.names.allSatisfy(hasTo) {
            XCTFail("\(screen): a control is known only by names with \"to\" in them", file: file, line: line)
        }
    }

    // MARK: - VoiceOver itself, on iOS 27

    #if compiler(>=6.4)
    override func tearDown() {
        if #available(iOS 27.0, *) {
            MainActor.assumeIsolated {
                let vo = XCUIDevice.shared.voiceOverService
                if vo.isEnabled { try? vo.disable() }
            }
        }
    }
    #endif

    /// **VoiceOver stays in the picker.** The walk reads the card and the
    /// board under it too, since it finds no modal presentation in the window
    /// once the picker is up, so this asks VoiceOver itself: from the
    /// picker's title, swiping right meets the groups and Cancel, and never
    /// the card's way out or its flag, and one swipe past Cancel doesn't
    /// leave the picker.
    ///
    /// **Only with iOS 27,** whose `XCUIVoiceOverService` turns VoiceOver on
    /// in the simulator, as `VoiceOverStartsAtTheTop`. CI skips it. Nothing
    /// VoiceOver says is printed: the title names the word.
    /// **VoiceOver lands on the card's line once flagged** (Antoine, 14
    /// December). The flag a player activated is gone, the line in its place,
    /// so the card moves VoiceOver there. Asked of VoiceOver itself: once the
    /// picker has closed, one swipe left from where VoiceOver is meets
    /// neither the line nor the way out, and one swipe right from there is
    /// the line. Back first: the way out is the card's last element, where a
    /// swipe right says it again, so forward first would pass with VoiceOver
    /// on the way out. iOS 27 only, as the test below. Nothing VoiceOver says
    /// is printed: the card names the word.
    @MainActor
    func testVoiceOverLandsOnTheLineOnceFlagged() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        let app = launch([])
        openBasketWordsCard(app)
        let flag = cardFlag(app)
        let vo = XCUIDevice.shared.voiceOverService
        try vo.enable()
        sleep(2)
        flag.tap()
        flag.doubleTap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the flag didn't open the picker")
        let choice = button(app, "It's offensive")
        choice.tap()
        choice.doubleTap()
        XCTAssertTrue(flaggedLine(app).waitForExistence(timeout: 10), "no line once flagged")
        sleep(3)
        let before = try vo.moveBackward().utterance.lowercased()
        XCTAssertFalse(before.hasPrefix("flagged:"), "VoiceOver was after the line once flagged")
        XCTAssertFalse(before.hasPrefix("back to the basket"), "VoiceOver was after the line once flagged")
        let then = try vo.moveForward().utterance.lowercased()
        XCTAssertTrue(then.hasPrefix("flagged: offensive"), "VoiceOver isn't on the line once flagged")
        try vo.disable()
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }

    @MainActor
    func testVoiceOverStaysInThePicker() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        let app = launch([])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        let title = app.staticTexts["FlagPickerTitle"]
        XCTAssertTrue(title.waitForExistence(timeout: 10), "the picker did not open")
        let vo = XCUIDevice.shared.voiceOverService
        try vo.enable()
        sleep(2)
        title.tap()
        sleep(1)
        let card = ["Back to the basket", "Flag this word"]
        let leftThePicker = { (line: String) in card.contains { line.lowercased().hasPrefix($0.lowercased()) } }
        var heard: [String] = []
        for _ in 0..<14 {
            let line = try vo.moveForward().utterance
            usleep(400_000)
            heard.append(line)
            if line.lowercased().hasPrefix("cancel") || leftThePicker(line) { break }
        }
        XCTAssertTrue(heard.contains { $0.lowercased().hasPrefix("take it out") },
                      "VoiceOver didn't meet the first group after the title")
        XCTAssertTrue(heard.last?.lowercased().hasPrefix("cancel") == true,
                      "VoiceOver didn't reach Cancel from the title in \(heard.count) swipes")
        XCTAssertFalse(heard.contains(where: leftThePicker), "VoiceOver left the picker for the card under it")
        let after = try vo.moveForward().utterance
        XCTAssertFalse(leftThePicker(after), "one swipe past Cancel went to the card under the picker")
        try vo.disable()
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }
}
