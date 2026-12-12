import Foundation
import Testing
@testable import PeachEngine

/// Voice Control's names: the words on screen first, VoiceOver's name after.
///
/// Fix 6 of the accessibility labels check (vault, `reports/2026-11-25
/// Accessibility Labels.md`). Voice Control finds a control by what the player
/// says. Until 1.5 it had only VoiceOver's names, which say more than the
/// screen: "Share your result" for "Share", "Letter i" for "i".
///
/// **The views are held structurally, deliberately.** XCUITest can't read
/// input labels, and `App/` belongs to the Xcode target, so there is no view to
/// call here. The rule is a function, tested as one, and each control the
/// check named is held to calling it with its words on screen by reading its
/// source, as `OneDefinitionCardTests` holds the definition card.
@Suite("Voice Control's names")
struct VoiceControlNamesTests {

    // MARK: - The rule

    @Test("the words on screen come first, and VoiceOver's name stays after them")
    func shownFirst() {
        #expect(VoiceControlNames.names(shown: ["Share"], spoken: "Share your result")
                == ["Share", "Share your result"])
        #expect(VoiceControlNames.names(shown: ["5 Uncommon"],
                                        spoken: "5 Uncommon, show the words you found")
                == ["5 Uncommon", "5 Uncommon, show the words you found"])
    }

    @Test("a name already there is not repeated, whatever its case")
    func eachOnce() {
        #expect(VoiceControlNames.names(shown: ["Continue"], spoken: "Continue") == ["Continue"])
        #expect(VoiceControlNames.names(shown: ["PLAY"], spoken: "Play") == ["PLAY"])
        #expect(VoiceControlNames.names(shown: ["agree", "agree"], spoken: "agree, 5 points")
                == ["agree", "agree, 5 points"])
    }

    @Test("with nothing shown, the control keeps the one name it had")
    func nothingShown() {
        #expect(VoiceControlNames.names(shown: [], spoken: "No letters picked yet")
                == ["No letters picked yet"])
        #expect(VoiceControlNames.names(shown: ["", "  "], spoken: "Picked so far: t e")
                == ["Picked so far: t e"])
    }

    // MARK: - A word for a name with "to" in it

    /// The words the app gives, as `Vocabulary.voiceControlShortName(for:)`.
    private static let words = ["How to play": "Rules", "Back to the basket": "Basket",
                                "Pick the peaches": "Start"]

    @Test("a name with \"to\" in it is known first by its word, so Show names prints that")
    func wordFirstForTo() {
        #expect(VoiceControlNames.names(shown: ["How to play"], spoken: "How to play",
                                        short: { Self.words[$0] })
                == ["Rules", "How to play"])
        #expect(VoiceControlNames.names(shown: ["Back to the basket"],
                                        spoken: "Back to the basket, Peachy Keen Supreme",
                                        short: { Self.words[$0] })
                == ["Basket", "Back to the basket", "Back to the basket, Peachy Keen Supreme"])
    }

    @Test("a name without \"to\" keeps its words first, and its word after them")
    func wordLastWithoutTo() {
        #expect(VoiceControlNames.names(shown: ["Pick the peaches"], spoken: "Pick the peaches",
                                        short: { Self.words[$0] })
                == ["Pick the peaches", "Start"])
        #expect(VoiceControlNames.names(shown: ["Share"], spoken: "Share your result",
                                        short: { Self.words[$0] })
                == ["Share", "Share your result"])
    }

    @Test("\"to\" counts as a word only: not inside another, whatever its case")
    func toIsAWord() {
        #expect(VoiceControlNames.hasTo("Back to today"))
        #expect(VoiceControlNames.hasTo("On To the basket"))
        #expect(VoiceControlNames.hasTo("Back to Uncommon"))
        #expect(!VoiceControlNames.hasTo("Today"))
        #expect(!VoiceControlNames.hasTo("Tomato stone"))
        #expect(!VoiceControlNames.hasTo("Into the basket"))
        #expect(!VoiceControlNames.hasTo("Pick the peaches"))
    }

    // MARK: - The controls

    /// A control the check named: the file it's in, a piece of its spoken name
    /// as the source spells it, and its words on screen as the call passes
    /// them. `unique` when the spoken piece names only this control in its
    /// file, so a leftover `.accessibilityLabel` with it can be caught too.
    struct Control: CustomTestStringConvertible, Sendable {
        let what: String
        let file: String
        let spoken: String
        let shown: String
        var unique = true
        var testDescription: String { what }
    }

    static let controls: [Control] = [
        Control(what: "a tile", file: "ContentView.swift",
                spoken: #""Letter \(letter)"#, shown: "shown: String(letter)"),
        Control(what: "the well's find", file: "ContentView.swift",
                spoken: #"opensCard.map(\.name)"#, shown: #"shown: opensCard?.word ?? """#),
        Control(what: "a word in the basket", file: "FoundListView.swift",
                spoken: "spoken", shown: "shown: found.word", unique: false),
        Control(what: "a rarity's tally", file: "FoundSummary.swift",
                spoken: "show the words you found", shown: #"shown: "\(items.count) \(name)""#),
        Control(what: "Share", file: "ShareSummaryButton.swift",
                spoken: #""Share your result""#, shown: #"shown: "Share""#),
        Control(what: "a day in Past days", file: "ArchiveSheet.swift",
                spoken: "label", shown: #"shown: "\(number)""#, unique: false),
        Control(what: "a day in the title's week", file: "TitleScreen.swift",
                spoken: "label(day)", shown: #"shown: "\(number(day))""#),
        Control(what: "Peach rush", file: "PeachRushScreen.swift",
                spoken: #""\(Vocabulary.runName), \(spoken)""#, shown: "shown: Vocabulary.runName"),
        Control(what: "Play and Continue", file: "TitleScreen.swift",
                spoken: #""\(title), \(stateLine)""#, shown: "shown: title"),
        Control(what: "the reminder's time", file: "SettingsSheet.swift",
                spoken: "Vocabulary.reminderTimeSpoken", shown: "shown: Vocabulary.reminderTime"),
    ]

    @Test("each control gets its words on screen as Voice Control's first name",
          arguments: controls)
    func named(_ control: Control) throws {
        let text = try #require(Self.source(control.file), "no \(control.file)")
        let calls = Self.calls(".spokenName(", in: text)
        #expect(calls.contains { $0.contains(control.spoken) && $0.contains(control.shown) },
                "\(control.what) in \(control.file) isn't given its words on screen through spokenName")
        if control.unique {
            #expect(!Self.calls(".accessibilityLabel(", in: text).contains { $0.contains(control.spoken) },
                    "\(control.what) in \(control.file) still sets its name around spokenName")
        }
    }

    // MARK: - Reading the app's sources

    private static let appDirectory: URL = {
        let fromSource = repositoryRoot.appendingPathComponent("App")
        if FileManager.default.fileExists(atPath: fromSource.path) { return fromSource }
        for bundle in Bundle.allBundles {
            guard let resources = bundle.resourceURL else { continue }
            let candidate = resources.appendingPathComponent("App")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return fromSource
    }()

    private static func source(_ name: String) -> String? {
        try? String(contentsOf: appDirectory.appendingPathComponent(name), encoding: .utf8)
    }

    /// Each call of `opening` in `text`, with what follows it up to the next
    /// line that starts another modifier or closes a scope: enough to hold a
    /// call's arguments across the lines it wraps over.
    static func calls(_ opening: String, in text: String) -> [String] {
        var found: [String] = []
        var rest = text[...]
        while let start = rest.range(of: opening) {
            let after = rest[start.upperBound...]
            let lines = after.split(separator: "\n", omittingEmptySubsequences: false)
            var call = String(lines.first ?? "")
            for line in lines.dropFirst() {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.hasPrefix(".") || trimmed.hasPrefix("}") || trimmed.hasPrefix("//") { break }
                call += "\n" + line
            }
            found.append(call)
            rest = after
        }
        return found
    }
}
