import Foundation

/// What Voice Control knows a control by: the words on screen first, then the
/// name VoiceOver says.
///
/// **Voice Control goes by a control's name, and VoiceOver's names say more
/// than the screen does.** "Share your result" for "Share", "Letter i" for
/// "i", "Reminder time" for "Time". Apple's guidance for the Voice Control
/// label: "Match Voice Control labels to the visible text." A player reading
/// "Share" says "Tap Share", so the words on screen go first. ("Show names"
/// doesn't always print the first name: by iOS 26.5's code it prints the
/// shortest name no other control on the screen shares, so How to play showed
/// "How to", 12 December 2026.)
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
        var names: [String] = []
        for name in shown + [spoken] {
            let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty,
                  !names.contains(where: { $0.caseInsensitiveCompare(trimmed) == .orderedSame })
            else { continue }
            names.append(trimmed)
        }
        return names
    }
}
