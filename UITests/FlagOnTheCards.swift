import XCTest

/// The flag on both cards (step 5 of "Flagging Words From The Cards"): the
/// flag at the foot of a card, the picker as a sheet over it, the card's one
/// line once flagged, which reopens the choices, and Your flags, from the
/// choices and from Settings.
///
/// **No flag reaches the live store from here.** UI tests run a Debug build,
/// whose flags go to `FlagServer`'s stand-in: `-flagServer took` answers as the
/// server does, and with no argument nothing answers, so a flag waits.
///
/// **No word is ever printed.** These boards are real days and CI's logs are
/// public, so a message says which element, never what it says.
///
/// **On past boards pinned to their dates,** every launch: 18 November 2026's,
/// as the missed words' tests play it, 27 October's for a Mythic word, as
/// `RungSheetDefinitions` opens it, and 24 October's, whose card opens by name. Today's board opens on the start since
/// Peach rush's cold runs, and an offset from today checks another board each
/// day.
final class FlagOnTheCards: XCTestCase {
    private func launch(_ arguments: [String], size: String = "L",
                        day: [String] = MissedBoard.pastBoard) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)",
                               "-howToPlaySeen", "1"]
            + day + arguments
        app.launch()
        return app
    }

    /// A basket word's card, from its chip, as `DefinitionCardExits` opens it.
    private func openBasketWordsCard(_ app: XCUIApplication) {
        XCTAssertTrue(app.staticTexts["FoundSummaryCount"].waitForExistence(timeout: 40), "no board")
        let chip = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", ", in the basket, ", " point")
        ).firstMatch
        XCTAssertTrue(chip.exists, "no basket word's chip")
        chip.tap()
        XCTAssertTrue(app.staticTexts["DefinitionProse"].waitForExistence(timeout: 10), "the card did not open")
    }

    /// The card's flag, scrolled into view: it sits at the foot of the card's
    /// scrolling content, under the credit. Scrolled to the foot first: where
    /// the scroll's edge cuts the flag, its frame is cut too, and still on
    /// screen (42 points of 44 at L, 14 December).
    private func cardFlag(_ app: XCUIApplication) -> XCUIElement {
        let flag = app.buttons["CardFlag"]
        XCTAssertTrue(flag.waitForExistence(timeout: 10), "the card has no flag")
        app.scrollViews.containing(.button, identifier: "CardFlag").firstMatch.swipeUp()
        for _ in 0..<6 where !isWhollyOnScreen(flag, app) {
            app.scrollViews.containing(.button, identifier: "CardFlag").firstMatch.swipeUp()
        }
        XCTAssertTrue(isWhollyOnScreen(flag, app), "the card's flag can't be scrolled into view")
        return flag
    }

    /// A picture for the PR, written to the host when `MATRIX_SHOTS` names a
    /// directory (passed as `TEST_RUNNER_MATRIX_SHOTS`), and nothing otherwise.
    private func shoot(_ app: XCUIApplication, _ name: String) {
        guard let dir = ProcessInfo.processInfo.environment["MATRIX_SHOTS"] else { return }
        sleep(1)
        let url = URL(fileURLWithPath: dir).appendingPathComponent("\(name).png")
        try? app.screenshot().pngRepresentation.write(to: url)
    }

    private func isWhollyOnScreen(_ e: XCUIElement, _ app: XCUIApplication) -> Bool {
        e.exists && e.isHittable && app.windows.firstMatch.frame.contains(e.frame)
    }

    private func button(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// Any element by its whole label, a button or not: a reason already
    /// flagged is shown in the choices, but isn't a button.
    private func element(_ app: XCUIApplication, _ label: String) -> XCUIElement {
        app.descendants(matching: .any).matching(NSPredicate(format: "label == %@", label)).firstMatch
    }

    /// The card's line once flagged, in the flag's place.
    private func flaggedLine(_ app: XCUIApplication) -> XCUIElement {
        app.buttons["CardFlagged"]
    }

    /// A row of Your flags, one element whose label is the row as VoiceOver
    /// hears it: "zorp, its definition, waiting to send". Matched by its end,
    /// so the word is never written here.
    private func yourFlagsRow(_ app: XCUIApplication, endingWith end: String) -> XCUIElement {
        app.descendants(matching: .any).matching(
            NSPredicate(format: "identifier == %@ AND label ENDSWITH %@", "YourFlagsRow", end)
        ).firstMatch
    }

    private func text(_ app: XCUIApplication, containing part: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", part)).firstMatch
    }

    /// `-exposeWordBreaks 1`'s readings once `name` has a verdict that has
    /// held for a second, as `WholeTextAtTheLargestSize` reads them. They name
    /// the texts, never the words.
    private func wordBreaks(_ app: XCUIApplication, _ name: String) -> String {
        let readings = app.staticTexts.matching(identifier: "DebugWordBreaks").firstMatch
        guard readings.waitForExistence(timeout: 30) else { return " none" }
        var last = ""
        for _ in 0..<30 {
            let label = " " + readings.label
            let read = ["whole", "scaled", "broken", "cut"].contains { label.contains(" \(name)=\($0)(") }
            if read && label == last { return label }
            last = read ? label : ""
            sleep(1)
        }
        return " " + readings.label
    }

    /// Scrolls the picker until the element is wholly on screen, or gives up.
    private func reach(_ e: XCUIElement, in app: XCUIApplication) -> Bool {
        let picker = app.scrollViews["FlagPicker"]
        for _ in 0..<8 where !isWhollyOnScreen(e, app) { picker.swipeUp() }
        return isWhollyOnScreen(e, app)
    }

    // MARK: - A found word's card

    func testAFoundWordIsFlaggedFromItsCardAndTakenBackFromYourFlags() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "almost", "-flagServer", "took"])
        openBasketWordsCard(app)
        let flag = cardFlag(app)
        XCTAssertEqual(flag.label, "Flag this word")
        shoot(app, "L-1-card-flag")
        flag.tap()

        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        shoot(app, "L-2-picker")
        for heading in ["Take it out", "Fix its card", "Its grade"] {
            XCTAssertTrue(app.staticTexts[heading].exists, "the picker has no heading \(heading)")
        }
        XCTAssertTrue(button(app, "It's rarer than a basket word").exists, "a basket word can't be flagged rarer")
        XCTAssertFalse(text(app, containing: "more common than").exists, "a basket word is offered more common")
        // The privacy page says what a flag sends, and the picker doesn't repeat
        // it (Antoine, 13 December 2026, trying Build 149).
        XCTAssertFalse(text(app, containing: "Sends the").exists, "the picker says what a flag sends")
        XCTAssertFalse(text(app, containing: "about you").exists, "the picker says what goes with a flag")
        button(app, "It's not a real word").tap()

        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForNonExistence(timeout: 10), "the picker stayed open")
        // One line in the flag's place, and no "Sent" (Antoine, 14 December).
        let line = flaggedLine(app)
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the card doesn't say it was flagged")
        XCTAssertEqual(line.label, "Flagged: not a real word")
        XCTAssertFalse(app.buttons["CardFlag"].exists, "the flag is still there beside the line")
        XCTAssertFalse(text(app, containing: "Sent").exists, "the card says Sent")
        XCTAssertTrue(app.staticTexts["DefinitionProse"].exists, "the card closed")
        shoot(app, "L-3-card-flagged")

        // The line reopens the choices, the reason flagged ticked in its place
        // and no longer a button, with a way to Your flags under Cancel.
        line.tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the line didn't reopen the choices")
        XCTAssertFalse(button(app, "It's not a real word").exists, "a reason already flagged can be picked again")
        XCTAssertTrue(element(app, "It's not a real word, flagged").exists, "the reason flagged isn't shown ticked")
        XCTAssertTrue(button(app, "It's offensive").exists, "the other reasons went")
        let link = button(app, "Your flags")
        XCTAssertTrue(reach(link, in: app), "the choices have no way to Your flags")
        XCTAssertGreaterThan(link.frame.minY, button(app, "Cancel").frame.maxY, "the way to Your flags isn't under Cancel")
        shoot(app, "L-4-choices-again")
        link.tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "Your flags did not open")
        XCTAssertFalse(app.scrollViews["FlagPicker"].exists, "the choices stayed open under Your flags")
        shoot(app, "L-5-your-flags-over-the-card")
        // The word over its reason, and no row says Sent (Antoine, 14 December).
        let row = yourFlagsRow(app, endingWith: ", not a real word")
        XCTAssertTrue(row.exists, "the list has no row for the flag, or its row says more than its reason")
        XCTAssertFalse(text(app, containing: "Sent").exists, "a row says Sent")
        let takeBack = button(app, "Take back")
        XCTAssertEqual(takeBack.value as? String, row.label, "Take back doesn't carry its row's words")
        XCTAssertGreaterThanOrEqual(takeBack.frame.minX, row.frame.maxX - 0.5, "Take back isn't beside its row")
        takeBack.tap()

        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForNonExistence(timeout: 10),
                      "taking back the last flag left the list open")
        XCTAssertTrue(app.staticTexts["DefinitionProse"].exists, "taking back closed the card")
        XCTAssertFalse(flaggedLine(app).exists, "the card still says it was flagged")
        XCTAssertTrue(app.buttons["CardFlag"].waitForExistence(timeout: 5), "the flag didn't come back")
    }

    /// Once every reason is used there's nothing left to choose, so the line
    /// opens Your flags, where a flag is taken back. Each reason is taken
    /// from the line, as a player adds a second one.
    func testOnceEveryReasonIsUsedTheLineOpensYourFlags() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "almost"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        let reasons = ["It's not a real word", "It's offensive", "The definition is wrong",
                       "It's rarer than a basket word"]
        for (i, reason) in reasons.enumerated() {
            XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the choices didn't open")
            let choice = button(app, reason)
            XCTAssertTrue(reach(choice, in: app), "a choice can't be reached")
            choice.tap()
            XCTAssertTrue(app.scrollViews["FlagPicker"].waitForNonExistence(timeout: 10), "the choices stayed open")
            XCTAssertTrue(flaggedLine(app).waitForExistence(timeout: 10), "no line once flagged")
            if i < reasons.count - 1 { flaggedLine(app).tap() }
        }
        XCTAssertEqual(flaggedLine(app).label,
                       "Flagged: not a real word, offensive, its definition, rarer. Waiting to send.")
        flaggedLine(app).tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "the line didn't open Your flags")
        XCTAssertFalse(app.scrollViews["FlagPicker"].exists, "the line opened the choices with none left")
    }

    // MARK: - The flag's words

    /// **The card's flag shows its words** (Antoine, 14 December): "Flag this
    /// word" beside the glyph, in the faint ink, where the glyph alone floated.
    /// It has more room above it than the credit has above that: 32 points at
    /// the default size, growing with the text. The words grow too and are
    /// whole at AX5, and the control is at least 44 points tall.
    ///
    /// **The card is opened by name,** on 24 October's board: at AX5 the
    /// board's word-break readout lies over the chips, and XCUITest won't tap
    /// a chip under it.
    private func flagShowsItsWords(size: String) {
        let app = launch(["-resetProgress", "1", "-exposeWordBreaks", "1", "-definitionCard", "laity"],
                         size: size, day: ["-dayOffset", MarkInTheWell.octoberTwentyFourth])
        XCTAssertTrue(app.staticTexts["DefinitionProse"].waitForExistence(timeout: 40), "the card did not open")
        let flag = cardFlag(app)
        XCTAssertEqual(flag.label, "Flag this word")
        XCTAssertGreaterThanOrEqual(flag.frame.height, 43.5, "\(size): the flag is shorter than 44 points")
        XCTAssertGreaterThan(flag.frame.width, flag.frame.height * 2, "\(size): the flag shows no words beside its glyph")
        let readings = wordBreaks(app, "cardFlag")
        XCTAssertTrue(readings.contains(" cardFlag=whole("), "\(size): the flag's words aren't whole:\(readings)")
        guard size == "L" else { return }
        let credit = app.staticTexts["DefinitionCredit"]
        XCTAssertTrue(credit.exists, "the card has no credit")
        // XCUITest rounds both frames out to whole points, so up to two
        // points of the 32 can go; the flag had 20.
        XCTAssertGreaterThanOrEqual(flag.frame.minY - credit.frame.maxY, 30, "the flag has no more room above it")
    }

    func testTheFlagShowsItsWordsAtTheDefaultSize() { flagShowsItsWords(size: "L") }

    func testTheFlagShowsItsWordsAtAX5() { flagShowsItsWords(size: "AccessibilityXXXL") }

    /// Antoine, 23 November: nothing may be cut off. At the default size the
    /// picker fits its content, so every choice and Cancel are on screen as it
    /// opens, and it doesn't take the whole screen.
    func testThePickerFitsItsContentAtTheDefaultSize() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "almost"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        let picker = app.scrollViews["FlagPicker"]
        XCTAssertTrue(picker.waitForExistence(timeout: 10), "the picker did not open")
        sleep(1)
        shoot(app, "L-picker-fits")
        for label in ["It's not a real word", "It's offensive", "The definition is wrong",
                      "It's rarer than a basket word", "Cancel"] {
            XCTAssertTrue(isWhollyOnScreen(button(app, label), app), "\(label) isn't on screen as the picker opens")
        }
        let title = app.staticTexts["FlagPickerTitle"]
        XCTAssertGreaterThan(title.frame.minY, app.windows.firstMatch.frame.height * 0.2,
                             "the picker took the whole screen where its content fits in less")
    }

    /// At AX5 the flag is at least a 44-point target, and every choice can be
    /// reached and taken, the last grade choice included.
    func testAtAX5TheFlagIsAtLeastA44PointTargetAndEveryChoiceCanBeReached() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "almost"], size: "AccessibilityXXXL")
        openBasketWordsCard(app)
        let flag = cardFlag(app)
        shoot(app, "AX5-1-card-flag")
        XCTAssertGreaterThanOrEqual(flag.frame.width, 43.5, "the flag's target is narrower than 44 points at AX5")
        XCTAssertGreaterThanOrEqual(flag.frame.height, 43.5, "the flag's target is shorter than 44 points at AX5")
        flag.tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        shoot(app, "AX5-2-picker-top")
        for label in ["It's not a real word", "It's offensive", "The definition is wrong", "Cancel",
                      "It's rarer than a basket word"] {
            XCTAssertTrue(reach(button(app, label), in: app), "\(label) can't be reached at AX5")
        }
        shoot(app, "AX5-3-picker-end")
        button(app, "It's rarer than a basket word").tap()
        XCTAssertTrue(flaggedLine(app).waitForExistence(timeout: 10), "the last grade choice made no flag at AX5")
        XCTAssertTrue(flaggedLine(app).label.hasPrefix("Flagged: rarer"), "the line doesn't say what was flagged")

        // Scrolled until the line clears the pinned way out, so it shows whole.
        let line = flaggedLine(app)
        let wayOut = app.buttons.matching(NSPredicate(format: "label ==[c] %@", "back to the basket")).firstMatch
        for _ in 0..<6 where !(line.exists && line.frame.maxY <= wayOut.frame.minY) {
            app.scrollViews.containing(.staticText, identifier: "DefinitionProse").firstMatch.swipeUp()
        }
        shoot(app, "AX5-4-card-flagged")
        line.tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the line didn't reopen the choices")
        let link = button(app, "Your flags")
        XCTAssertTrue(reach(link, in: app), "the choices' way to Your flags can't be reached at AX5")
        shoot(app, "AX5-5-choices-again")
        link.tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "Your flags did not open")
        shoot(app, "AX5-6-your-flags")
        // At AX5 Take back goes under its row's words, so the word keeps the
        // row's width. With no server, the flag waits, and the row says so.
        let row = yourFlagsRow(app, endingWith: ", rarer, waiting to send")
        XCTAssertTrue(row.exists, "the waiting row doesn't say it waits at AX5")
        XCTAssertGreaterThanOrEqual(button(app, "Take back").frame.minY, row.frame.maxY - 0.5,
                                    "Take back isn't under its row at AX5")
        guard ProcessInfo.processInfo.environment["MATRIX_SHOTS"] != nil else { return }

        // Pictures only from here: Settings' row.
        app.buttons["YourFlagsClose"].tap()
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", "back to the basket")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["DefinitionProse"].waitForNonExistence(timeout: 10), "the card didn't close")
        app.buttons["BoardHome"].tap()
        XCTAssertTrue(app.buttons["TitleSettings"].waitForExistence(timeout: 10), "no settings on the title")
        app.buttons["TitleSettings"].tap()
        let settingsRow = app.buttons["SettingsFlags"]
        XCTAssertTrue(settingsRow.waitForExistence(timeout: 10), "Settings has no row for Your flags")
        for _ in 0..<8 where !isWhollyOnScreen(settingsRow, app) { app.swipeUp() }
        shoot(app, "AX5-7-settings-row")
    }

    /// One grade flag per word: once it's flagged rarer, the grade's group
    /// holds only that reason, ticked, and nothing in it can be picked. The
    /// line says it waits, with no server answering.
    func testOneGradeFlagPerWord() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "almost"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        button(app, "It's rarer than a basket word").tap()
        let line = flaggedLine(app)
        XCTAssertTrue(line.waitForExistence(timeout: 10), "the flag wasn't made")
        XCTAssertEqual(line.label, "Flagged: rarer. Waiting to send.", "with no server, the flag doesn't wait")
        line.tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open again")
        XCTAssertFalse(button(app, "It's rarer than a basket word").exists, "the grade can be flagged twice")
        XCTAssertTrue(element(app, "It's rarer than a basket word, flagged").exists, "the grade flagged isn't ticked")
        XCTAssertTrue(button(app, "It's not a real word").exists, "the other reasons went with it")
    }

    /// The card a rung sheet opens is the same card, reached another way, so
    /// its flag has to be there too, with the word's own grade: a Mythic word
    /// can only be more common. On 27 October 2026's board, as
    /// `RungSheetDefinitions` opens it, which has a Mythic word.
    func testARungSheetsCardHasTheFlagWithItsGrade() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "almost"],
                         day: ["-dayOffset", RungSheetDefinitions.octoberTwentySeventh])
        let tally = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "Mythic")).firstMatch
        XCTAssertTrue(tally.waitForExistence(timeout: 40), "no Mythic tally to tap")
        tally.tap()
        let chips = app.buttons.matching(NSPredicate(format: "label CONTAINS[c] %@", "point"))
        XCTAssertTrue(chips.firstMatch.waitForExistence(timeout: 10), "no word chips")
        guard let chip = chips.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            return XCTFail("no tappable word in the rung sheet")
        }
        chip.tap()
        XCTAssertTrue(app.staticTexts["DefinitionProse"].waitForExistence(timeout: 10), "the card did not open")
        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        XCTAssertTrue(button(app, "It's more common than Mythic").exists, "a Mythic word can't be more common")
        XCTAssertFalse(text(app, containing: "rarer than").exists, "a Mythic word is offered rarer")
        button(app, "Cancel").tap()
    }

    // MARK: - The peach card

    func testThePeachCardOffersNoGradeAndNeverNotAWord() {
        let app = launch(["-resetProgress", "1", "-seedBoard", "hierarchy", "-findSource", "1"])
        XCTAssertTrue(app.staticTexts["RevealWord"].waitForExistence(timeout: 30), "no peach card")
        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        XCTAssertTrue(button(app, "It's offensive").exists, "the peach can't be flagged offensive")
        XCTAssertTrue(button(app, "The definition or origin is wrong").exists, "the peach's card can't be fixed")
        XCTAssertFalse(button(app, "It's not a real word").exists, "the peach is offered not a real word")
        XCTAssertFalse(app.staticTexts["Its grade"].exists, "the peach is offered a grade")
        shoot(app, "L-peach-picker")
        button(app, "Cancel").tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForNonExistence(timeout: 10), "Cancel left the picker open")
        XCTAssertFalse(flaggedLine(app).exists, "Cancel made a flag")
    }

    // MARK: - Settings

    /// Settings shows only the row, with its count, never a flagged word; the
    /// list opens on its own (Antoine, 22 November). With nothing flagged, no row.
    /// One flag in the phone's list, as `FlagStore` saves it, for
    /// `-wordFlags`: made an hour ago on 24 October's board, tried once and
    /// waiting. A Debug build has no server, so it stays waiting.
    private static func oneWaitingFlag(word: String, reason: String) -> String {
        let now = Date().timeIntervalSinceReferenceDate
        let made = now - 3600
        let json = """
        {"version":1,"flags":[{"id":"\(UUID().uuidString)","word":"\(word)","reason":"\(reason)",\
        "day":"2026-10-24","madeAt":\(made),"state":"waiting","tried":true,"triedAt":\(made + 1)}],\
        "forget":[],"lastTry":\(now - 60)}
        """
        return "<" + json.utf8.map { String(format: "%02x", $0) }.joined() + ">"
    }

    /// **A waiting row never breaks "Waiting to send" across lines,** nor
    /// ends a line on its dot (A, 14 December). Where the reason and the
    /// state don't fit one line beside Take back, as "More common · Waiting
    /// to send" didn't on the SE at the default size, the state takes a line
    /// of its own, as at the accessibility sizes. At XXXL, the largest
    /// standard size, where that row is too wide for any phone. Read from the
    /// layout under `-exposeWordBreaks 1`: each of the row's state lines,
    /// drawn on one line, against the room it was laid out in.
    func testAWaitingRowNeverBreaksItsStateAcrossLines() {
        let app = launch(["-showTitle", "1", "-titleLastShownDay", "never", "-resetProgress", "1",
                          "-exposeWordBreaks", "1",
                          "-wordFlags", Self.oneWaitingFlag(word: "laity", reason: "more-common")],
                         size: "XXXL", day: ["-dayOffset", MarkInTheWell.octoberTwentyFourth])
        let settings = app.buttons["TitleSettings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 30), "no settings on the title")
        settings.tap()
        let row = app.buttons["SettingsFlags"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Settings has no row for Your flags")
        for _ in 0..<4 where !isWhollyOnScreen(row, app) { app.swipeUp() }
        row.tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "the list didn't open")
        XCTAssertTrue(yourFlagsRow(app, endingWith: ", more common, waiting to send").exists, "no waiting row")
        // On one line, "flagLine0"; on two, "flagReason0" over "flagWaiting0".
        let names = ["flagLine0", "flagReason0", "flagWaiting0"]
        let readout = app.staticTexts.matching(identifier: "DebugWordBreaks").firstMatch
        XCTAssertTrue(readout.waitForExistence(timeout: 30), "no word-break readout")
        var label = ""
        for _ in 0..<30 {
            let now = " " + readout.label
            if names.contains(where: { now.contains(" \($0)=") }) && now == label { break }
            label = now
            sleep(1)
        }
        XCTAssertTrue(names.contains { label.contains(" \($0)=") }, "the row's state wasn't read: \(label)")
        for name in names {
            for verdict in ["broken", "cut", "unread"] {
                XCTAssertFalse(label.contains(" \(name)=\(verdict)"),
                               "the waiting row's \(name) is \(verdict): \(label)")
            }
        }
    }

    func testSettingsShowsOnlyTheRowAndTheListOpensOnItsOwn() {
        var app = launch(["-showTitle", "1", "-titleLastShownDay", "never", "-resetProgress", "1"])
        let settings = app.buttons["TitleSettings"]
        XCTAssertTrue(settings.waitForExistence(timeout: 30), "no settings on the title")
        settings.tap()
        XCTAssertTrue(app.buttons["SettingsPrivacy"].waitForExistence(timeout: 10), "no Settings")
        XCTAssertFalse(app.buttons["SettingsFlags"].exists, "a row for Your flags with nothing flagged")
        app.terminate()

        app = launch(["-resetProgress", "1", "-seedBoard", "almost"])
        openBasketWordsCard(app)
        cardFlag(app).tap()
        XCTAssertTrue(app.scrollViews["FlagPicker"].waitForExistence(timeout: 10), "the picker did not open")
        button(app, "It's offensive").tap()
        XCTAssertTrue(flaggedLine(app).waitForExistence(timeout: 10), "the flag wasn't made")
        XCTAssertEqual(flaggedLine(app).label, "Flagged: offensive. Waiting to send.")
        // Back to the board, then to the title, where Settings is: the title
        // shows once a day, so a relaunch wouldn't open on it.
        app.buttons.matching(NSPredicate(format: "label ==[c] %@", "back to the basket")).firstMatch.tap()
        XCTAssertTrue(app.staticTexts["DefinitionProse"].waitForNonExistence(timeout: 10), "the card didn't close")
        app.buttons["BoardHome"].tap()
        XCTAssertTrue(app.buttons["TitleSettings"].waitForExistence(timeout: 10), "no settings on the title")
        app.buttons["TitleSettings"].tap()
        let row = app.buttons["SettingsFlags"]
        XCTAssertTrue(row.waitForExistence(timeout: 10), "Settings has no row for Your flags")
        XCTAssertTrue(row.label.contains("Your flags"), "the row isn't Your flags")
        XCTAssertTrue(row.label.contains("1"), "the row doesn't count the flag")
        XCTAssertFalse(text(app, containing: "offensive").exists, "Settings shows a flag itself")
        for _ in 0..<4 where !isWhollyOnScreen(row, app) { app.swipeUp() }
        shoot(app, "L-5-settings-row")
        row.tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForExistence(timeout: 10), "the list didn't open")
        shoot(app, "L-6-your-flags-waiting")
        XCTAssertTrue(yourFlagsRow(app, endingWith: ", offensive, waiting to send").exists,
                      "the row doesn't say it waits")
        XCTAssertTrue(text(app, containing: "You can take one back for 60 days.").exists, "the list has no note")
        app.buttons["YourFlagsClose"].tap()
        XCTAssertTrue(app.staticTexts["YourFlagsTitle"].waitForNonExistence(timeout: 10), "Close left the list open")
        XCTAssertTrue(app.buttons["SettingsFlags"].exists, "closing the list closed Settings")
    }
}
