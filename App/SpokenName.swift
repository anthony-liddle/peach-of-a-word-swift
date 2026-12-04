import PeachEngine
import SwiftUI

extension View {
    /// A control's name for VoiceOver, `spoken`, and for Voice Control the
    /// words on screen, `shown`, then `spoken` (`VoiceControlNames`).
    ///
    /// For the controls whose spoken name says more than the screen: "Share
    /// your result" over "Share", "Letter i" over "i". Voice Control goes by
    /// what the player says and prints the first name under "Show names", so
    /// "Tap Share" finds Share. A blank `shown` adds nothing, for a control
    /// that only sometimes shows words of its own. `VoiceControlNamesTests`
    /// holds the controls the labels check named to calling this.
    func spokenName(_ spoken: String, shown: String...) -> some View {
        accessibilityLabel(spoken)
            .accessibilityInputLabels(VoiceControlNames.names(shown: shown, spoken: spoken))
    }
}
