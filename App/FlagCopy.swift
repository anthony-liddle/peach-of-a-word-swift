import Foundation
import PeachEngine

/// The flag's words: the wording pass in "Flagging Words From The Cards", with
/// Antoine's lines (21, 22 and 23 November), the same as the web's
/// `src/flags/model.ts`. Neither picker has a line about what a flag sends
/// since 13 December 2026 (web #239).
///
/// **Nothing here names anyone.** The game's own screens never say who reads a
/// flag; the support page does.
///
/// A basket word's grade is the container's own word, from `Vocabulary`, so it
/// changes with it. The rungs are named as the game shows them.
enum FlagCopy {
    // MARK: The card's flag

    static let flagLabel = "Flag this word"
    static let flagHint = "Report a problem with this word"

    // MARK: The picker

    static func pickerTitle(_ word: String) -> String { "Flag “\(word)”" }

    static func heading(_ kind: FlagGroup.Kind) -> String {
        switch kind {
        case .takeItOut: "Take it out"
        case .fixItsCard: "Fix its card"
        case .itsGrade: "Its grade"
        }
    }

    static func choice(_ reason: FlagReason, card: FlagCard, grade: Rung?) -> String {
        switch reason {
        case .notAWord: "It's not a real word"
        case .offensive: "It's offensive"
        case .shouldCount: "It should count"
        case .definition:
            switch card {
            case .peach: "The definition or origin is wrong"
            case .noDefinition: "It needs a definition"
            case .definition: "The definition is wrong"
            }
        case .rarer:
            switch grade {
            case .set, nil: "It's rarer than a \(Vocabulary.container) word"
            case .some(let rung): "It's rarer than \(rungName(rung))"
            }
        case .moreCommon:
            "It's more common than \(rungName(grade == nil || grade == .set ? .uncommon : grade!))"
        }
    }

    /// The rarity rungs by the names the game shows. A basket word has none of
    /// these; it's asked of only for "rarer".
    private static func rungName(_ rung: Rung) -> String {
        switch rung {
        case .set, .uncommon: "Uncommon"
        case .rare: "Rare"
        case .mythic: "Mythic"
        }
    }

    // No line about what a flag sends: the privacy page says it, and the
    // picker doesn't repeat it (Antoine, 13 December 2026).
    static let cancel = "Cancel"

    // MARK: A flagged card

    /// The same reason, in a line about a flag already made.
    static func shortForm(_ reason: FlagReason) -> String {
        switch reason {
        case .notAWord: "not a real word"
        case .offensive: "offensive"
        case .definition: "its definition"
        case .shouldCount: "suggested"
        case .rarer: "rarer"
        case .moreCommon: "more common"
        }
    }

    /// Said only while a flag waits. Sent, the usual case, isn't said on the
    /// card, in the well or in Your flags (Antoine, 14 December).
    static let waiting = "Waiting to send"

    /// The line's first word, and its name for Voice Control.
    static let flagged = "Flagged"

    /// The line in the flag's place once the word is flagged, beside the flag
    /// filled in (Antoine, 14 December): what was flagged, and "Waiting to
    /// send" only while it waits.
    static func flaggedLine(_ reasons: [FlagReason], waiting: Bool) -> String {
        "\(flagged): \(reasons.map(shortForm).joined(separator: ", "))" + (waiting ? ". \(Self.waiting)." : "")
    }

    /// The line reopens the choices while reasons are left, and opens Your
    /// flags once they're all used.
    static func flaggedHint(reasonsLeft: Bool) -> String {
        reasonsLeft ? "Opens the flag's choices" : "Opens \(yourFlags)"
    }

    /// A reason already flagged, ticked in the reopened choices, as VoiceOver
    /// reads it.
    static func choiceFlagged(_ choice: String) -> String { "\(choice), flagged" }

    /// What VoiceOver says once a flag is made: "Flagged.", and "Waiting to
    /// send." only while it waits, as the card's line (Antoine, 14 December).
    static func spoken(sent: Bool) -> String {
        sent ? "\(flagged)." : "\(flagged). \(waiting)."
    }

    // MARK: Your flags

    static let yourFlags = "Your flags"

    /// A row's second line, under its word: the reason, as the row's own line.
    static func reasonLine(_ reason: FlagReason) -> String {
        let short = shortForm(reason)
        return short.prefix(1).uppercased() + short.dropFirst()
    }

    /// A row as VoiceOver hears it, which Take back carries as its value:
    /// "zorp, its definition", and ", waiting to send" while it waits.
    static func rowSpoken(word: String, reason: FlagReason, waiting: Bool) -> String {
        "\(word), \(shortForm(reason))" + (waiting ? ", \(Self.waiting.lowercased())" : "")
    }

    static let takeBack = "Take back"
    static let listNote = "Flags send right away, or once you're back online. "
        + "You can take one back for 60 days."
    static let full = "\(FlagStore.maxWaiting) flags are waiting to send. They'll go once you're online."

    // MARK: The refused word

    /// The flag over the well's trailing edge, on a word the list doesn't have
    /// only (`Vocabulary.notInList`).
    static let suggestLabel = "Suggest this word"

    /// What VoiceOver hears after a board's first refusal that offers the
    /// flag (Antoine, 13 December): a player who picks
    /// with Pick word stays there, about ten swipes from the flag. It names
    /// the flag by its control's own name.
    static let suggestHint = "\(suggestLabel) comes right after this line."

    /// The popup, the system's alert: it asks first, so only its Suggest
    /// sends anything (Antoine, 21 November).
    static func suggestQuestion(_ word: String) -> String { "Suggest “\(word)” for the dictionary?" }
    static let suggestCancel = "Cancel"
    static let suggestSend = "Suggest"

    /// The line that takes the refusal's place once the word is suggested,
    /// naming it as the refusal did, and said as shown (Antoine, 14
    /// December). No tick and no "Sent", as a card's line once flagged:
    /// "Waiting to send" only while it waits, for every case it didn't go,
    /// offline or not, since "when you're online" would be false with the
    /// server busy or switched off (Antoine, 23 November).
    static func suggestedLine(_ word: String, sent: Bool) -> String {
        "\(word): suggested." + (sent ? "" : " \(waiting).")
    }
}
