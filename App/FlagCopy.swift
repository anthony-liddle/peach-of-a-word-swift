import Foundation
import PeachEngine

// A stub, so the tests in this commit build and fail: every line blank. The
// next commit has the wording pass's lines.
enum FlagCopy {
    static let flagLabel = ""
    static let flagHint = ""
    static func pickerTitle(_ word: String) -> String { "" }
    static func heading(_ kind: FlagGroup.Kind) -> String { "" }
    static func choice(_ reason: FlagReason, card: FlagCard, grade: Rung?) -> String { "" }
    static let pickerNote = ""
    static let cancel = ""
    static func shortForm(_ reason: FlagReason) -> String { "" }
    static func cardLine(_ reasons: [FlagReason], waiting: Bool) -> String { "" }
    static func spoken(sent: Bool) -> String { "" }
    static let yourFlags = ""
    static func state(_ state: DeviceFlag.State) -> String { "" }
    static func row(word: String, reason: FlagReason) -> String { "" }
    static let takeBack = ""
    static let listNote = ""
    static let full = ""
}
