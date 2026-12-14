import XCTest

/// A one-word Voice Control name, without "to", for each control whose name
/// has "to" in it, first, and for Pick the peaches, second.
///
/// **Voice Control won't take "to" in a command.** On Antoine's phone on 12
/// December 2026 (Peach Dev from 507a552), "Tap How to play" and "Tap Back to
/// today" pressed nothing, though "Show numbers" and a number pressed both,
/// and dictation in Notes wrote both phrases right. So each such control is
/// known first by one word: "Title", "Basket", "Today", "Rules", and on a card
/// opened from a rarity's list, the rarity's name. **First, because "Show
/// names" prints a short form of a control's first name only** (Antoine's
/// phone, 12 December, with the word second: How to play showed "How to"),
/// and a player says what it shows. "Pick the peaches" failed by name too, for
/// a reason not found, and gets "Start" after its words, which stay first
/// (`Vocabulary.voiceControlShortName(for:)`).
///
/// **On each screen:** the control is given its word and its words, the word
/// first when its words have "to" in them. No control, on the sheet or under
/// it, has a first name with "to" in it. And no other control there has a
/// name starting with that word, so "Tap Basket" finds one control.
///
/// The names are asked of the app (`AccessibilityWalk`), since XCUITest can't
/// see them. That Voice Control hears them is a phone check. Boards are 24
/// October's, every launch, and nothing here names a board's word.
final class VoiceControlShortNames: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-exposeAccessibilityWalk", "1",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL",
        ] + extra
        app.launch()
        return app
    }

    private func wait(for element: XCUIElement, _ what: String,
                      file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 60), "no \(what)", file: file, line: line)
    }

    /// "to" as a word of `name`, in any case.
    private func hasTo(_ name: String) -> Bool {
        name.lowercased().split { !$0.isLetter && $0 != "'" }.contains("to")
    }

    private func firstWord(_ name: String) -> String {
        name.lowercased().split { !$0.isLetter && !$0.isNumber && $0 != "'" }.first.map(String.init) ?? ""
    }

    /// The control labelled `label` is known to Voice Control as `names`,
    /// unless given `short` and then `label` when `label` has "to" in it, and
    /// `label` and then `short` when it hasn't. Nothing else on the screen has
    /// a name starting with `short`. Then the screen's own check,
    /// `nothingNeedsTo`.
    private func check(_ walk: AccessibilityWalk, _ label: String, also short: String,
                       names: [String]? = nil,
                       on screen: String, file: StaticString = #filePath, line: UInt = #line) {
        let controls = walk.names.filter { $0.label == label }
        XCTAssertFalse(controls.isEmpty, "\(screen): no \(label)", file: file, line: line)
        for control in controls {
            XCTAssertEqual(control.names, names ?? (hasTo(label) ? [short, label] : [label, short]),
                           "\(screen): Voice Control knows \(label) as \(control.names)",
                           file: file, line: line)
        }
        for other in walk.names where other.label != label {
            for name in other.names where firstWord(name) == short.lowercased() {
                XCTFail("\(screen): \(other.label) is also known as \(name), so \"Tap \(short)\" finds two",
                        file: file, line: line)
            }
        }
        nothingNeedsTo(walk, on: screen, file: file, line: line)
    }

    /// No control on the screen, on the sheet or under it, has a first name
    /// with "to" in it, since "Show names" prints a short form of that one.
    private func nothingNeedsTo(_ walk: AccessibilityWalk, on screen: String,
                                file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertFalse(walk.names.isEmpty, "\(screen): no controls walked", file: file, line: line)
        for control in walk.names where control.names.first.map(hasTo) ?? true {
            XCTFail("\(screen): \(control.label) is known first as \(control.names.first ?? ""), with \"to\"",
                    file: file, line: line)
        }
    }

    // MARK: The title, and How to play's first run

    func testTheTitle() {
        let app = launch(["-showTitle", "1", "-howToPlaySeen", "1"])
        wait(for: app.buttons["TitleHowToPlay"], "How to play on the title")
        check(AccessibilityWalk.read(app), "How to play", also: "Rules", on: "the title")
        app.terminate()

        // On a full basket, or a day ended, the title's button says where it
        // goes: Basket, then its words, then its spoken name with the day's
        // standing (`spokenName`).
        let full = launch(["-showTitle", "1", "-howToPlaySeen", "1", "-seedBoard", "full"])
        let play = full.buttons["TitlePlay"]
        wait(for: play, "the title's button")
        // The button is there while the board loads, disabled and saying Play,
        // and the seed lands with the board. So its name is read once the
        // button can be tapped, and read once: on 13 December 2026, CI's shard
        // 3 read Play here and the basket's name a moment later, in the same
        // assertion's message.
        let ready = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: play)
        XCTAssertEqual(XCTWaiter().wait(for: [ready], timeout: 60), .completed,
                       "the title's button never became tappable")
        let label = play.label
        XCTAssertTrue(label.hasPrefix("Back to the basket"), "a full basket's title says \(label)")
        check(AccessibilityWalk.read(full), label, also: "Basket",
              names: ["Basket", "Back to the basket", label], on: "the title, on a full basket")
        full.terminate()

        let settings = launch(["-showTitle", "1", "-howToPlaySeen", "1", "-openSettings", "1"])
        wait(for: settings.buttons["SheetClose"], "Settings")
        nothingNeedsTo(AccessibilityWalk.read(settings), on: "Settings")
    }

    /// On a phone that has never played, Play on the title opens How to play,
    /// and its button goes on to the board.
    func testTheFirstRunFromTheTitle() {
        let app = launch(["-showTitle", "1"])
        let play = app.buttons["TitlePlay"]
        wait(for: play, "Play on the title")
        let enabled = expectation(for: NSPredicate(format: "isEnabled == true"), evaluatedWith: play)
        XCTAssertEqual(XCTWaiter().wait(for: [enabled], timeout: 30), .completed, "Play never became tappable")
        play.tap()
        let done = app.buttons["HowToPlayDone"]
        wait(for: done, "first run's How to play")
        XCTAssertEqual(done.label, "Pick the peaches")
        check(AccessibilityWalk.read(app), "Pick the peaches", also: "Start", on: "the first run, from the title")
    }

    /// And Peach rush on the board's start opens it too, before the run.
    func testTheFirstRunFromTheStart() {
        let app = launch(["-coldStart", "1"])
        let rush = app.buttons["StartRush"]
        wait(for: rush, "the start")
        rush.tap()
        let done = app.buttons["HowToPlayDone"]
        wait(for: done, "first run's How to play")
        XCTAssertEqual(done.label, "Pick the peaches")
        check(AccessibilityWalk.read(app), "Pick the peaches", also: "Start", on: "the first run, from the start")
    }

    // MARK: The board

    func testAPastBoardAndPastDays() {
        let past = launch(["-howToPlaySeen", "1", "-seedArchive", "showcase", "-archiveDay", "7"])
        wait(for: past.buttons["Back to today"], "past board")
        let walk = AccessibilityWalk.read(past)
        check(walk, "Back to the title screen", also: "Title", on: "a past board")
        check(walk, "Back to today", also: "Today", on: "a past board")
        past.terminate()

        let days = launch(["-howToPlaySeen", "1", "-seedArchive", "showcase", "-openArchive", "1"])
        wait(for: days.buttons["Back to the basket"], "Past days")
        check(AccessibilityWalk.read(days), "Back to the basket", also: "Basket", on: "Past days, from the board")
    }

    func testTheCards() {
        let word = launch(["-howToPlaySeen", "1", "-seedBoard", "24", "-definitionCard", "tel"])
        wait(for: word.buttons["Back to the basket"], "word's card")
        check(AccessibilityWalk.read(word), "Back to the basket", also: "Basket", on: "a word's card")
        word.terminate()

        let peach = launch(["-howToPlaySeen", "1", "-revealCard", "withdraw"])
        wait(for: peach.descendants(matching: .any)["CardShare"], "peach card")
        check(AccessibilityWalk.read(peach), "Back to the basket", also: "Basket", on: "the peach card")
    }

    /// A rarity's list of finds, and a word's card opened from it, whose way
    /// out goes back to the list by its name.
    func testARaritysListAndACardFromIt() {
        let list = launch(["-howToPlaySeen", "1", "-seedBoard", "24", "-openRung", "Uncommon"])
        wait(for: list.buttons["Back to the basket"], "Uncommon's list")
        check(AccessibilityWalk.read(list), "Back to the basket", also: "Basket", on: "Uncommon's list")
        list.terminate()

        let card = launch(["-howToPlaySeen", "1", "-seedBoard", "24", "-openRung", "Uncommon",
                           "-openRungWord", "1"])
        wait(for: card.buttons["Back to Uncommon"], "card from Uncommon's list")
        check(AccessibilityWalk.read(card), "Back to Uncommon", also: "Uncommon",
              on: "a card from Uncommon's list")
    }

    // MARK: Peach rush

    func testPeachRush() {
        let ready = launch(["-howToPlaySeen", "1", "-timedRun", "ready"])
        wait(for: ready.buttons["RunStart"], "Peach rush")
        check(AccessibilityWalk.read(ready), "Back to the title screen", also: "Title", on: "Peach rush")
        ready.terminate()

        let over = launch(["-howToPlaySeen", "1", "-timedRun", "over", "-timedRunCardClosed", "1"])
        wait(for: over.buttons["RunToBasket"], "run's result")
        check(AccessibilityWalk.read(over), "On to the basket", also: "Basket", on: "the run's result")
    }
}
