import PeachEngine
import SwiftUI

extension View {
    /// A control's name for VoiceOver, `spoken`, and for Voice Control the
    /// words on screen, `shown`, then `spoken` (`VoiceControlNames`).
    ///
    /// For the controls whose spoken name says more than the screen: "Share
    /// your result" over "Share", "Letter i" over "i". Voice Control goes by
    /// what the player says, so "Tap Share" finds Share. A blank `shown` adds
    /// nothing, for a control that only sometimes shows words of its own.
    /// `VoiceControlNamesTests` holds the controls the labels check named to
    /// calling this.
    ///
    /// And `Vocabulary.voiceControlShortName(for:)`'s word for any of `shown`
    /// that has one, first if that has "to" in it: the title's button says
    /// "Back to the basket" once the basket is full, and is known first as
    /// Basket.
    func spokenName(_ spoken: String, shown: String...) -> some View {
        accessibilityLabel(spoken)
            .accessibilityInputLabels(VoiceControlNames.names(
                shown: shown, spoken: spoken, short: { Vocabulary.voiceControlShortName(for: $0) }))
    }

    /// Voice Control's names for a control named by `shown`: those words and
    /// `Vocabulary.voiceControlShortName(for:)`'s word when it has one, the
    /// word first when the words have "to" in them, so "Show names" prints it
    /// (`VoiceControlNames`). With no word, the words alone, which are the
    /// names Voice Control makes from the label anyway, so a shared button can
    /// call this whatever it says.
    func voiceControlNames(_ shown: String) -> some View {
        accessibilityInputLabels(VoiceControlNames.names(
            shown: [shown], spoken: shown, short: { Vocabulary.voiceControlShortName(for: $0) }))
    }
}
