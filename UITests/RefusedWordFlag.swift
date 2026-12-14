import XCTest

/// The refused word's flag (step 6 of "Flagging Words From The Cards"): on a
/// word the list doesn't have only ("ytrl: not in the word list."), a flag over
/// the well's trailing edge that never moves the refusal; the system's alert
/// asks first; only its Suggest makes a flag; and the line becomes the
/// confirmation until the next letter.
///
/// **On 24 October 2026's board, opened as today,** as `MarkInTheWell` opens
/// it, so the rack's letters are known. "ytrl" is made of them and is nobody's
/// word, so it's refused, and no real word is printed or sent.
///
/// **No flag reaches the live store from here:** a Debug build's flags go to
/// `FlagServer`'s stand-in, `-flagServer took` or nothing at all.
///
/// `-exposeWellLine 1` puts the well's line, its words' frame and the flag's
/// target and glyph frames in the well's accessibility value, in the well's
/// own points, which the refusal's shake can't move. The well ignores its
/// children for VoiceOver, so this is the only way a test can measure them.
/// The flag's control, laid over the glyph, is an element of its own
/// ("SuggestFlag"), which the walk reads for VoiceOver and Voice Control.
final class RefusedWordFlag: XCTestCase {
    static let refused = "ytrl"
    /// The same letters in another order, also not a word.
    static let otherRefused = "lyrt"
    /// The shortest word the game takes and the longest a flag takes, both
    /// from the rack's letters and neither a word: the refusal's two ends.
    static let shortRefused = "ytr"
    static let longRefused = "yartiler"
    /// The refusal names the word it refused (Antoine, 14 December).
    static func refusal(of word: String) -> String { "\(word): not in the word list." }
    static let refusal = refusal(of: refused)
    /// Once suggested, the well names the word again, with no tick and no
    /// "Sent" (Antoine, 14 December), and says the same to VoiceOver.
    static let suggested = "\(refused): suggested."
    static let suggestedWaiting = "\(refused): suggested. Waiting to send."
    static let suggest = "Suggest this word"
    static let hint = "Suggest this word comes right after this line."

    private func launch(size: String = "L", _ extra: [String] = [], reset: Bool = true) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = (reset ? ["-resetProgress", "1"] : []) + [
            "-howToPlaySeen", "1", "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-exposeAnnounced", "1", "-exposeWellLine", "1",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
        ] + extra
        app.launch()
        XCTAssertTrue(well(app).waitForExistence(timeout: 30), "no well")
        return app
    }

    private func well(_ app: XCUIApplication) -> XCUIElement {
        app.descendants(matching: .any)["ComposingWell"].firstMatch
    }

    /// What the well reports with `-exposeWellLine 1`.
    struct Probe {
        var shown: String?
        var line: CGRect?
        var target: CGRect?
        var glyph: CGRect?
        var well: CGRect?
    }

    private func probe(_ app: XCUIApplication) -> Probe {
        var p = Probe()
        let value = (well(app).value as? String) ?? ""
        for part in value.split(separator: "|") {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
            guard pair.count == 2 else { continue }
            let n = pair[1].split(separator: ",").compactMap { Double($0) }
            let rect = n.count == 4 ? CGRect(x: n[0], y: n[1], width: n[2], height: n[3]) : nil
            switch pair[0] {
            case "shown": p.shown = pair[1]
            case "line": p.line = rect
            case "target": p.target = rect
            case "glyph": p.glyph = rect
            case "well": p.well = rect
            default: break
            }
        }
        return p
    }

    /// Waits for the well's line to read as given.
    @discardableResult
    private func lineReads(_ text: String, _ app: XCUIApplication, timeout: TimeInterval = 10) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if probe(app).shown == text { return true }
            usleep(200_000)
        }
        return false
    }

    private func refuse(_ app: XCUIApplication) {
        MarkInTheWell.pick(Self.refused, in: app)
        XCTAssertTrue(lineReads(Self.refusal, app), "the made-up word wasn't refused as not in the list")
    }

    private func hasFlag(_ app: XCUIApplication) -> Bool { probe(app).target != nil }

    /// A picture for the PR, written to the host when `MATRIX_SHOTS` names a
    /// directory (passed as `TEST_RUNNER_MATRIX_SHOTS`), and nothing otherwise.
    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["MATRIX_SHOTS"] else { return }
        sleep(1)
        try? app.screenshot().pngRepresentation.write(to: URL(fileURLWithPath: dir).appendingPathComponent("\(name).png"))
    }

    /// Taps the flag's control, and once more if no popup came: iOS sometimes
    /// never acts on a tap, as #147 found for the reminder. A second tap can't
    /// send anything, since the popup ignores a tap outside it.
    ///
    /// **Brought into reach first.** Where the board scrolls, a word refused
    /// at launch leaves the page at its top, and on an SE at AX5 the well is
    /// then under the pinned controls, so a tap there lands on Clear. A player
    /// who has just picked a word is down at the rack, with the well above it,
    /// so the whole well is brought up, not only the flag.
    private func tapFlag(_ app: XCUIApplication) {
        let flag = app.buttons["SuggestFlag"]
        for _ in 0..<2 {
            guard flag.exists else { return XCTFail("no flag to tap") }
            LayoutBudget.bringIntoReach(well(app), in: app)
            flag.tap()
            if app.alerts.firstMatch.waitForExistence(timeout: 3) { return }
        }
    }

    private func announced(_ app: XCUIApplication) -> String {
        app.staticTexts["DebugAnnounced"].label
    }

    private var question: String { "Suggest “\(Self.refused)” for the dictionary?" }

    /// The refusals handed to VoiceOver since launch, in order, from
    /// `-exposeAnnounced 1`, once there are `count` of them.
    private func refusalsSaid(_ app: XCUIApplication, count: Int) -> [String] {
        let deadline = Date().addingTimeInterval(10)
        var said: [String] = []
        repeat {
            said = announced(app).components(separatedBy: " | ").filter { $0.contains(": not in the word list.") }
            if said.count >= count { break }
            usleep(200_000)
        } while Date() < deadline
        return said
    }

    // MARK: - Where the flag is

    func testTheFlagIsOnlyOnNotInTheWordListAndGoesWithTheNextLetter() {
        // Two letters, submitted at launch (Pick word won't take them), are
        // refused as too short, which has no flag.
        let app = launch(["-tapWords", "yt"])
        XCTAssertTrue(lineReads("Three letters or more.", app), "two letters weren't refused as too short")
        XCTAssertFalse(hasFlag(app), "a flag on Three letters or more.")
        refuse(app)
        XCTAssertTrue(hasFlag(app), "no flag on Not in the word list.")
        XCTAssertEqual(well(app).label, Self.refusal, "the well doesn't say the refusal with the flag there")
        app.buttons.matching(NSPredicate(format: "label == %@", "Letter y")).firstMatch.tap()
        XCTAssertFalse(hasFlag(app), "the flag stayed after the next letter")
    }

    // MARK: - The popup

    func testNothingIsSentWithoutThePopupsSuggest() {
        let app = launch(["-flagServer", "took"])
        refuse(app)
        shoot(app, "L-1-refusal-with-flag")
        tapFlag(app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "the flag didn't ask first")
        shoot(app, "L-2-popup")
        XCTAssertEqual(alert.label, question)
        XCTAssertTrue(alert.buttons["Cancel"].exists, "the popup has no Cancel")
        XCTAssertTrue(alert.buttons["Suggest"].exists, "the popup has no Suggest")
        alert.buttons["Cancel"].tap()
        XCTAssertTrue(alert.waitForNonExistence(timeout: 5), "Cancel left the popup open")
        XCTAssertTrue(lineReads(Self.refusal, app), "Cancel changed the line")
        XCTAssertTrue(hasFlag(app), "Cancel took the flag away")
        XCTAssertFalse(announced(app).contains(": suggested"), "Cancel suggested the word")

        tapFlag(app)
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "the flag didn't ask again")
        alert.buttons["Suggest"].tap()
        XCTAssertTrue(lineReads(Self.suggested, app), "Suggest didn't say suggested")
        shoot(app, "L-3-sent")
        XCTAssertTrue(announced(app).hasSuffix(Self.suggested), "VoiceOver didn't hear it suggested")
        XCTAssertFalse(hasFlag(app), "the flag stayed on the confirmation")

        // The confirmation goes with the next letter, and the letters type.
        app.buttons.matching(NSPredicate(format: "label == %@", "Letter y")).firstMatch.tap()
        XCTAssertEqual(well(app).label, "Picked so far: y", "the next letter didn't type after the popup")
    }

    /// One line for every suggestion that didn't go (Antoine, 23 November):
    /// here, with no server answering.
    func testASuggestionThatDidntGoSaysSavedAndSendsLater() {
        let app = launch()
        refuse(app)
        tapFlag(app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "the flag didn't ask first")
        alert.buttons["Suggest"].tap()
        XCTAssertTrue(lineReads(Self.suggestedWaiting, app), "an unsent suggestion didn't say it waits")
        shoot(app, "L-4-saved")
        XCTAssertTrue(announced(app).hasSuffix(Self.suggestedWaiting), "VoiceOver didn't hear it waiting")
    }

    /// A word already suggested from this phone is refused with no flag.
    func testAWordAlreadySuggestedHasNoFlag() {
        let app = launch(["-flagServer", "took"])
        refuse(app)
        tapFlag(app)
        app.alerts.firstMatch.buttons["Suggest"].tap()
        XCTAssertTrue(lineReads(Self.suggested, app), "Suggest didn't say suggested")
        refuse(app)
        XCTAssertFalse(hasFlag(app), "a word already suggested has its flag again")
    }

    // MARK: - The refusal never moves

    /// The refusal's words are in the same place with and without the flag,
    /// within half a point, and clear of the flag's target. Without it: the
    /// same word refused again once suggested, which has no flag.
    ///
    /// **Refused at launch, by `-tapWords`, not by tapping tiles.** On an SE
    /// at AX5 the board scrolls and the rack sits under the pinned controls, so
    /// a tile tap can land on Shuffle. The suggestion is kept on the phone, so
    /// the second launch, with no reset, refuses the word again with no flag.
    private func refusalStaysPut(size: String) {
        let refusedAtLaunch = ["-flagServer", "took", "-tapWords", Self.refused]
        var app = launch(size: size, refusedAtLaunch)
        XCTAssertTrue(lineReads(Self.refusal, app), "\(size): the made-up word wasn't refused at launch")
        let wellHeight = well(app).frame.height
        guard let withFlag = probe(app).line, let target = probe(app).target else {
            return XCTFail("\(size): no line or no flag")
        }
        XCTAssertLessThanOrEqual(withFlag.maxX, target.minX, "\(size): the flag's target overlaps the words")
        tapFlag(app)
        let alert = app.alerts.firstMatch
        XCTAssertTrue(alert.waitForExistence(timeout: 10), "\(size): the flag didn't ask first")
        alert.buttons["Suggest"].tap()
        XCTAssertTrue(lineReads(Self.suggested, app), "\(size): Suggest didn't say suggested")
        app.terminate()

        app = launch(size: size, refusedAtLaunch, reset: false)
        XCTAssertTrue(lineReads(Self.refusal, app), "\(size): the word wasn't refused again")
        XCTAssertFalse(hasFlag(app), "\(size): a word already suggested has its flag again")
        guard let without = probe(app).line else { return XCTFail("\(size): no line") }
        for (a, b, what) in [(withFlag.minX, without.minX, "left"), (withFlag.maxX, without.maxX, "right"),
                             (withFlag.minY, without.minY, "top"), (withFlag.maxY, without.maxY, "bottom")] {
            XCTAssertEqual(a, b, accuracy: 0.5, "\(size): the refusal's \(what) edge moved with the flag")
        }
        XCTAssertEqual(well(app).frame.height, wellHeight, accuracy: 0.5, "\(size): the well changed height")
    }

    func testTheRefusalStaysPutWithTheFlagAtTheDefaultSize() { refusalStaysPut(size: "L") }

    func testTheRefusalStaysPutWithTheFlagAtAX5() { refusalStaysPut(size: "AccessibilityXXXL") }

    // MARK: - Centred in the whole well

    /// **The refusal centres in the whole well, clear of the flag** (Antoine,
    /// 14 December). Naming the word makes it longer, so the space the flag
    /// takes on the right is kept empty on the left too: the words centre in
    /// the well, not in the room left of the flag, and a long word never
    /// reaches the flag. The shortest word the game takes and the longest a
    /// flag takes, refused at launch for the reason `refusalStaysPut` gives.
    ///
    /// **And whole** (`WholeTextProbe`): two lines at most, shrunk no further
    /// than the line's 0.6 floor, never ended with "…".
    private func refusalCentres(size: String) {
        for word in [Self.shortRefused, Self.longRefused] {
            let what = "\(size), \(word.count) letters"
            let app = launch(size: size, ["-tapWords", word, "-exposeWordBreaks", "1"])
            defer { app.terminate() }
            XCTAssertTrue(lineReads(Self.refusal(of: word), app), "\(what): the made-up word wasn't refused at launch")
            let read = probe(app)
            guard let line = read.line, let target = read.target, let bounds = read.well else {
                XCTFail("\(what): no line, no flag or no well")
                continue
            }
            // The well's own width: its XCUITest frame is rounded out to whole
            // points, a point wider here, which put a centred line half a
            // point off its middle.
            let width = bounds.width
            XCTAssertEqual(line.midX, width / 2, accuracy: 0.5, "\(what): the words aren't centred in the well")
            XCTAssertLessThanOrEqual(line.maxX, target.minX + 0.5, "\(what): the words reach the flag")
            XCTAssertGreaterThanOrEqual(line.minX, width - target.minX - 0.5,
                                        "\(what): the space left of the words is narrower than the flag's")
            let readings = wholeText(app)
            print("WELLTEXT \(what):\(readings)")
            XCTAssertTrue(readings.contains(" wellLine=whole(") || readings.contains(" wellLine=scaled("),
                          "\(what): the refusal isn't whole:\(readings)")
            if let dir = ProcessInfo.processInfo.environment["MATRIX_SHOTS"] {
                shootWell(word, size: size, into: dir)
            }
        }
    }

    /// A picture of the refusal for the PR, in a launch of its own with no
    /// debug readout drawn over the board, and the well's frame beside it, in
    /// points, so the picture can be cut to it.
    ///
    /// **Dragged up where the well is under the pinned controls,** as on an
    /// SE at AX5, where the page opens at its top: a player who has just
    /// picked a word is down at the rack, with the well above the controls.
    /// `LayoutBudget.bringIntoReach` doesn't drag there, since the well, wholly
    /// under the bar, isn't inside the scroll view's frame. In the fixed
    /// layout the well is above the controls and nothing is dragged.
    private func shootWell(_ word: String, size: String, into dir: String) {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-dayOffset", MarkInTheWell.octoberTwentyFourth, "-tapWords", word,
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        defer { app.terminate() }
        XCTAssertTrue(app.buttons["SuggestFlag"].waitForExistence(timeout: 30), "no flag to picture")
        let well = well(app)
        if let top = LayoutBudget.controlsTop(app), well.frame.maxY > top - 12 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.35))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -(well.frame.maxY - top + 24))),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        let name = "well-\(size == "L" ? "L" : "AX5")-\(word.count)"
        shoot(app, name)
        let f = well.frame
        try? "\(f.minX),\(f.minY),\(f.width),\(f.height)"
            .write(toFile: "\(dir)/\(name).frame", atomically: true, encoding: .utf8)
    }

    func testTheRefusalCentresClearOfTheFlagAtTheDefaultSize() { refusalCentres(size: "L") }

    func testTheRefusalCentresClearOfTheFlagAtAX5() { refusalCentres(size: "AccessibilityXXXL") }

    /// `-exposeWordBreaks 1`'s readings, once the well's line has a verdict
    /// that has held for a second, as `WholeTextAtTheLargestSize` reads them.
    /// They name the texts, never the words.
    private func wholeText(_ app: XCUIApplication) -> String {
        let readings = app.staticTexts.matching(identifier: "DebugWordBreaks").firstMatch
        guard readings.waitForExistence(timeout: 30) else { return " none" }
        var last = ""
        for _ in 0..<30 {
            let label = " " + readings.label
            let read = ["whole", "scaled", "broken", "cut"].contains { label.contains(" wellLine=\($0)(") }
            if read && label == last { return label }
            last = read ? label : ""
            sleep(1)
        }
        return " " + readings.label
    }

    /// At AX5 the flag is a 44-point target and its glyph is no wider than it:
    /// Antoine's cap, where the mock drew it 49 points wide. The control that's
    /// tapped, laid over the glyph outside the well's element, is at least 44
    /// points each way and over the glyph's centre.
    func testAtAX5TheFlagIsA44PointTargetWithItsGlyphInside() {
        // Refused at launch, for the reason `refusalStaysPut` gives.
        let app = launch(size: "AccessibilityXXXL", ["-tapWords", Self.refused])
        XCTAssertTrue(lineReads(Self.refusal, app), "the made-up word wasn't refused at launch")
        LayoutBudget.bringIntoReach(well(app), in: app)
        shoot(app, "AX5-1-refusal-with-flag")
        guard let target = probe(app).target, let glyph = probe(app).glyph else {
            return XCTFail("no flag at AX5")
        }
        XCTAssertEqual(target.width, 44, accuracy: 0.5, "the target isn't 44 points wide")
        XCTAssertEqual(target.height, 44, accuracy: 0.5, "the target isn't 44 points tall")
        XCTAssertLessThanOrEqual(glyph.width, 44.5, "the glyph is wider than its target")
        let bounds = CGRect(origin: .zero, size: well(app).frame.size)
        XCTAssertTrue(bounds.insetBy(dx: -0.5, dy: -0.5).contains(target), "the flag sticks out of the well")
        // In the window's points: the glyph's frame is in the well's own, so
        // it's placed by the well's frame, as November's tap at the glyph was.
        let control = app.buttons["SuggestFlag"].frame
        let w = well(app).frame
        XCTAssertGreaterThanOrEqual(control.width, 43.5, "the flag's control is narrower than 44 points")
        XCTAssertGreaterThanOrEqual(control.height, 43.5, "the flag's control is shorter than 44 points")
        XCTAssertTrue(control.contains(CGPoint(x: w.minX + glyph.midX, y: w.minY + glyph.midY)),
                      "the flag's control isn't over its glyph")
        guard ProcessInfo.processInfo.environment["MATRIX_SHOTS"] != nil else { return }

        // Pictures only from here: the popup and the saved line at AX5.
        tapFlag(app)
        XCTAssertTrue(app.alerts.firstMatch.waitForExistence(timeout: 10), "the flag didn't ask first")
        shoot(app, "AX5-2-popup")
        app.alerts.firstMatch.buttons["Suggest"].tap()
        XCTAssertTrue(lineReads(Self.suggestedWaiting, app), "an unsent suggestion didn't say it waits")
        shoot(app, "AX5-3-saved")
    }

    // MARK: - Shake the tree, Peach rush, Voice Control and Larger Text

    /// An ended board takes no words, so its well never offers the flag: the
    /// board's end clears the refusal along with every other line
    /// (`GameModel.endBoard`), and the well says why it's empty instead.
    /// Ended on 24 October's board after one find, since a board with none
    /// can't end. Holds what `main` already does.
    func testAnEndedBoardsWellHasNoFlag() {
        let app = launch()
        MarkInTheWell.pick("tel", in: app)
        refuse(app)
        XCTAssertTrue(hasFlag(app), "the refusal has no flag to begin with")
        MissedBoard.endTheBoard(app)
        XCTAssertTrue(app.buttons["Pick word"].waitForNonExistence(timeout: 5), "the board didn't end")
        XCTAssertFalse(hasFlag(app), "the ended board's well offers the flag")
    }

    /// No flag in a run: an alert would stand over a running clock, and the
    /// run's letters are the day's, so a word refused there can be suggested
    /// on the board after. Holds what `main` already does.
    func testARunsRefusalHasNoFlag() {
        let app = launch(["-timedRun", "running", "-timedRunFreeze", "40"])
        MarkInTheWell.pick(Self.refused, in: app)
        XCTAssertTrue(lineReads(Self.refusal, app), "the run didn't refuse the made-up word")
        XCTAssertFalse(hasFlag(app), "a run's refusal offers the flag")
    }

    // MARK: - Where the flag is, said once a board

    /// **The board's first refusal that offers the flag says where it is**
    /// (Antoine, 13 December): a VoiceOver player who picks with Pick word
    /// stays on Pick word, about ten swipes from the flag. The refusals after
    /// it say the refusal alone, and the well's own label, which
    /// VoiceOver reads on the line itself, never changes.
    func testTheBoardsFirstRefusalSaysWhereTheFlagIsAndTheNextDoesnt() {
        let app = launch()
        refuse(app)
        refuse(app)
        XCTAssertEqual(refusalsSaid(app, count: 2), ["\(Self.refusal) \(Self.hint)", Self.refusal],
                       "VoiceOver wasn't told where the flag is once, on the first refusal")
        XCTAssertEqual(well(app).label, Self.refusal, "the well's own label changed")
    }

    /// **Only where the flag is offered.** A word this phone has already
    /// suggested has no flag, so its refusal says nothing of one, and the
    /// board's one telling waits for a refusal that has the flag. Relaunched
    /// on the same board, as a player coming back to it.
    func testARefusalWithNoFlagSaysNothingOfOneAndTheNextWithOneDoes() {
        var app = launch(["-flagServer", "took"])
        refuse(app)
        tapFlag(app)
        app.alerts.firstMatch.buttons["Suggest"].tap()
        XCTAssertTrue(lineReads(Self.suggested, app), "Suggest didn't say suggested")
        app.terminate()
        app = launch(["-flagServer", "took"], reset: false)
        refuse(app)
        XCTAssertFalse(hasFlag(app), "a word already suggested has its flag again")
        MarkInTheWell.pick(Self.otherRefused, in: app)
        XCTAssertTrue(lineReads(Self.refusal(of: Self.otherRefused), app),
                      "the second made-up word wasn't refused as not in the list")
        XCTAssertTrue(hasFlag(app), "the second made-up word has no flag")
        XCTAssertEqual(refusalsSaid(app, count: 2),
                       [Self.refusal, "\(Self.refusal(of: Self.otherRefused)) \(Self.hint)"],
                       "the telling went with a refusal that has no flag")
    }

    /// **Never in a run,** whose well has no flag.
    func testARunsRefusalSaysNothingOfAFlag() {
        let app = launch(["-timedRun", "running", "-timedRunFreeze", "40"])
        MarkInTheWell.pick(Self.refused, in: app)
        XCTAssertTrue(lineReads(Self.refusal, app), "the run didn't refuse the made-up word")
        XCTAssertEqual(refusalsSaid(app, count: 1), [Self.refusal], "a run's refusal told of a flag")
    }

    /// The flag is a control of its own after the well, named "Suggest this
    /// word", so Voice Control can tap it by name and VoiceOver meets it after
    /// the refusal. In this PR's first form it was an action on the well,
    /// which Voice Control can't reach.
    func testTheFlagIsAControlOfItsOwnAfterTheRefusal() {
        let app = launch(["-exposeAccessibilityWalk", "1"])
        refuse(app)
        let walk = AccessibilityWalk.read(app)
        let names = walk.names.first { $0.label == Self.suggest }?.names ?? []
        XCTAssertEqual(names.first, Self.suggest, "Voice Control has no \"Suggest this word\" to tap")
        guard let refusal = walk.order.firstIndex(of: Self.refusal),
              let flag = walk.order.firstIndex(of: Self.suggest) else {
            return XCTFail("VoiceOver doesn't meet both the refusal and the flag")
        }
        XCTAssertEqual(flag, refusal + 1, "VoiceOver doesn't meet the flag straight after the refusal")
    }

    /// Its glyph stops at 44 points, so a long press shows its name large.
    func testTheFlagShowsLargeWhereItStopsGrowing() {
        let app = launch(size: "AccessibilityL", ["-exposeAccessibilityWalk", "1"])
        refuse(app)
        let walk = AccessibilityWalk.read(app)
        XCTAssertEqual(walk.shown.first { $0.label == Self.suggest }?.title, Self.suggest,
                       "a long press on the flag shows nothing large")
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

    /// **VoiceOver meets the flag straight after the refusal.** The walk is
    /// CI's stand-in for VoiceOver's order, and VoiceOver put an overlay's
    /// control first until the well and its flag were made a container, so
    /// this asks VoiceOver itself: on the refusal, one swipe right is
    /// "Suggest this word".
    ///
    /// **Only with iOS 27,** whose `XCUIVoiceOverService` turns VoiceOver on
    /// in the simulator, as `VoiceOverStartsAtTheTop`. CI skips it. Launched
    /// without the well's probe or the announcements' list, which VoiceOver
    /// would read too, and nothing it says is printed.
    @MainActor
    func testVoiceOverMeetsTheFlagAfterTheRefusal() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-dayOffset", MarkInTheWell.octoberTwentyFourth, "-tapWords", Self.refused]
        app.launch()
        XCTAssertTrue(app.buttons["SuggestFlag"].waitForExistence(timeout: 30), "no flag on the refusal")
        let vo = XCUIDevice.shared.voiceOverService
        try vo.enable()
        sleep(2)
        well(app).tap()
        sleep(1)
        let on = try vo.currentSpeech().utterance.lowercased()
        XCTAssertTrue(on.hasPrefix(Self.refusal.lowercased().dropLast()), "VoiceOver isn't on the refusal")
        let next = try vo.moveForward().utterance.lowercased()
        XCTAssertTrue(next.hasPrefix(Self.suggest.lowercased()), "one swipe right from the refusal isn't the flag")
        try vo.disable()
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }

    /// **VoiceOver hears where the flag is, on Pick word.** The letters and
    /// Pick word activated through VoiceOver, as a player does: a tap moves
    /// VoiceOver to each, a double tap activates it. What it says last starts
    /// with the refusal and then the flag's name: `currentSpeech` cuts every
    /// utterance at 64 characters, and this line has 74, so the words in full
    /// are held by the announcements' test above. Only with iOS 27, as the
    /// test above; nothing it says is printed.
    @MainActor
    func testVoiceOverHearsWhereTheFlagIsAfterPickWord() throws {
        #if compiler(>=6.4)
        guard #available(iOS 27.0, *) else { throw XCTSkip("XCUIVoiceOverService needs iOS 27") }
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-dayOffset", MarkInTheWell.octoberTwentyFourth]
        app.launch()
        // Found whatever its case: with VoiceOver on, iOS 27 gives the
        // buttons their drawn capitals, "PICK WORD".
        let pick = app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Pick word")).firstMatch
        XCTAssertTrue(pick.waitForExistence(timeout: 30), "the board never opened")
        let vo = XCUIDevice.shared.voiceOverService
        try vo.enable()
        sleep(2)
        for letter in Self.refused {
            let tile = app.buttons.matching(NSPredicate(format: "label == %@", "Letter \(letter)")).firstMatch
            tile.tap()
            tile.doubleTap()
        }
        pick.tap()
        pick.doubleTap()
        sleep(3)
        let said = try vo.currentSpeech().utterance.lowercased()
        XCTAssertTrue(said.hasPrefix("\(Self.refusal) \(Self.suggest)".lowercased()),
                      "VoiceOver didn't hear where the flag is after Pick word")
        try vo.disable()
        #else
        throw XCTSkip("XCUIVoiceOverService needs Xcode 27's SDK")
        #endif
    }
}
