import Foundation

/// What Voice Control knows a control by: the words on screen first, then the
/// name VoiceOver says.
///
/// **Voice Control goes by a control's name, and VoiceOver's names say more
/// than the screen does.** "Share your result" for "Share", "Letter i" for
/// "i", "Reminder time" for "Time". Apple's guidance for the Voice Control
/// label: "Match Voice Control labels to the visible text." A player reading
/// "Share" says "Tap Share", so the words on screen go first, and "Show
/// names" prints a short form of the first name over the control: "Peach" for
/// Peach rush. The exception is a name with "to" in it, below.
///
/// **VoiceOver's name stays, after them.** A command that found a control
/// before still finds it, and a control with nothing shown keeps the one name
/// it had.
///
/// Fix 6 of the accessibility labels check (vault, `reports/2026-11-25
/// Accessibility Labels.md`). The app applies it through `spokenName(_:shown:)`.
public enum VoiceControlNames {
    /// `shown`, in order, then `spoken`: each once, whatever its case, and
    /// none blank.
    public static func names(shown: [String], spoken: String) -> [String] {
        unique(shown + [spoken])
    }

    /// The same, with a one-word second name, `short(name)`, for each of
    /// `shown` that has one: **first when the name it stands for has "to" in
    /// it,** and after the rest otherwise.
    ///
    /// Voice Control won't take "to" in a "Tap" command, and "Show names"
    /// prints a short form of a control's first name only. With the word
    /// second, How to play showed "How to" and the back arrow "Back to", the
    /// very names that fail, while "Tap Rules" worked (Antoine's phone, 12
    /// December 2026). A player says what it shows, so the word goes first. A
    /// name without "to" keeps its words first: Pick the peaches, then Start.
    public static func names(shown: [String], spoken: String,
                             short: (String) -> String?) -> [String] {
        var first: [String] = []
        var last: [String] = []
        for name in shown {
            guard let word = short(name) else { continue }
            if hasTo(name) { first.append(word) } else { last.append(word) }
        }
        return unique(first + names(shown: shown, spoken: spoken) + last)
    }

    /// Whether "to" is one of `name`'s words, whatever its case.
    public static func hasTo(_ name: String) -> Bool {
        name.lowercased().split { !$0.isLetter && $0 != "'" }.contains("to")
    }

    /// Each once, whatever its case, and none blank, in order.
    private static func unique(_ candidates: [String]) -> [String] {
        var names: [String] = []
        for name in candidates {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !names.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame })
            else { continue }
            names.append(trimmed)
        }
        return names
    }
}
