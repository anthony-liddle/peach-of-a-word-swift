#if DEBUG
import SwiftUI

/// What `-exposeWordBreaks 1` reports: for each probed text, the widest of its
/// words drawn on one line, against the width the text was laid out in.
///
/// SwiftUI breaks a word across lines only when that word alone is wider than
/// the room it's given, so a text whose widest word fits its room has every
/// word whole, however many lines it takes. XCUITest can't see where a line
/// breaks, and its frames are the ink, not the layout, so the numbers come
/// from the layout itself, as `KeyFitProbe`'s do.
@MainActor
@Observable
final class WordBreakReadings {
    static let shared = WordBreakReadings()

    var room: [String: CGFloat] = [:]
    var widest: [String: CGFloat] = [:]

    /// For a text probed whole (`probingWholeText`): the height it was given,
    /// and at each scale it may take, the height the whole text needs in its
    /// width at that scale, already scaled down.
    var height: [String: CGFloat] = [:]
    var needs: [String: [Int: CGFloat]] = [:]

    /// "points=whole rank=broken well=scaled", by name. The words themselves
    /// are left out: a board's words have no place in a test's log.
    ///
    /// A text probed whole has two more answers: "scaled", when it fits only
    /// once it shrinks toward its floor, and "cut", when it doesn't fit even
    /// there, which is where SwiftUI ends it with "…". Its words are set
    /// against its room at the scale it fits at, not at full size: one line
    /// with a floor never breaks a word, it shrinks until the word fits.
    var summary: String {
        let names = Set(room.keys).union(widest.keys).sorted()
        guard !names.isEmpty else { return "none" }
        return names.map { name in
            guard let room = room[name], let widest = widest[name], room > 0, widest > 0 else {
                return "\(name)=unread"
            }
            var scale: CGFloat = 1
            var verdict = "whole"
            if let given = height[name], let needs = needs[name], !needs.isEmpty {
                // The largest scale the whole text fits the given height at,
                // which is the one SwiftUI shrinks to, to a step's accuracy.
                // Half a point for rounding.
                guard let fits = needs.keys.sorted(by: >).first(where: { needs[$0]! <= given + 0.5 }) else {
                    return "\(name)=cut(\(String(format: "%.1f", given)))"
                }
                scale = CGFloat(fits) / 100
                verdict = fits == 100 ? "whole" : "scaled"
            }
            // Half a point for rounding: a word that fits draws in its room.
            if widest * scale > room + 0.5 { verdict = "broken" }
            let widths = "\(String(format: "%.1f", widest * scale))/\(String(format: "%.1f", room))"
            return "\(name)=\(verdict)(\(widths) \(String(format: "%.2f", scale)))"
        }
        .joined(separator: " ")
    }
}

/// The readings on screen for XCUITest, under `-exposeWordBreaks 1`. The board
/// shows them, and so does each sheet with a probed text, since a sheet can
/// take the board out of the tree.
struct WordBreakReport: View {
    var body: some View {
        if WordBreakProbe<Text>.isOn {
            Text(WordBreakReadings.shared.summary)
                .font(.caption2)
                .accessibilityIdentifier("DebugWordBreaks")
                .allowsHitTesting(false)
        }
    }
}

/// Probes one text for both ways it can lose letters: a word broken across
/// lines (`WordBreakProbe`), and the text ended short with "…".
///
/// XCUITest can't see either: its label is the whole string however the text
/// draws, and `performAccessibilityAudit(for: .textClipped)` passed the well's
/// "Pick letters to m…" at AX5. So this asks the layout: `draw` lays the whole
/// text out in the text's own width with no line limit, at full size and at
/// every step of two hundredths down to `floor`. At a scale `s`, a text is the
/// full-size text laid out in a width `1 / s` as wide, then shrunk. The largest
/// scale whose height fits the height the text was given is the one SwiftUI
/// shrinks it to, and its widest word is set against its room at that scale
/// (`WordBreakReadings.summary`).
struct WholeTextProbe<Drawn: View>: ViewModifier {
    let name: String
    let text: String
    let floor: CGFloat
    @ViewBuilder let draw: (String) -> Drawn

    /// The scales tried, in hundredths: 100, 98, ... down to the floor.
    private var scales: [Int] {
        Array(stride(from: 100, through: Int((floor * 100).rounded()), by: -2))
    }

    func body(content: Content) -> some View {
        if WordBreakProbe<Text>.isOn {
            content
                .probingWordBreaks(name, words: text.split(separator: " ").map(String.init), draw: draw)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: {
                    WordBreakReadings.shared.height[name] = $0
                }
                .background(alignment: .topLeading) {
                    GeometryReader { box in
                        ZStack(alignment: .topLeading) {
                            ForEach(scales, id: \.self) { scale in
                                needs(width: box.size.width * 100 / CGFloat(scale)) {
                                    WordBreakReadings.shared.needs[name, default: [:]][scale] =
                                        $0 * CGFloat(scale) / 100
                                }
                            }
                        }
                        .hidden()
                    }
                }
        } else {
            content
        }
    }

    /// The height the whole text takes in `width`. A row's own line limit and
    /// scale factor reach here through the environment, so both are undone.
    private func needs(width: CGFloat, _ record: @escaping (CGFloat) -> Void) -> some View {
        draw(text)
            .lineLimit(nil)
            .minimumScaleFactor(1)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: max(width, 1), alignment: .topLeading)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { record($0) }
    }
}

/// Probes one text: the room it was laid out in, and its widest word drawn
/// alone on one line by `draw`, in the text's own font.
struct WordBreakProbe<Word: View>: ViewModifier {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "exposeWordBreaks") }

    let name: String
    let words: [String]
    @ViewBuilder let draw: (String) -> Word

    func body(content: Content) -> some View {
        if Self.isOn {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
                    WordBreakReadings.shared.room[name] = $0
                }
                .background(alignment: .topLeading) {
                    ZStack(alignment: .topLeading) {
                        ForEach(Array(words.enumerated()), id: \.offset) { _, word in
                            draw(word).fixedSize()
                        }
                    }
                    .fixedSize()
                    .hidden()
                    .onGeometryChange(for: CGFloat.self) { $0.size.width } action: {
                        WordBreakReadings.shared.widest[name] = $0
                    }
                }
        } else {
            content
        }
    }
}

extension View {
    /// Probes this text for a word broken across lines, under
    /// `-exposeWordBreaks 1`. A no-op otherwise.
    func probingWordBreaks<Word: View>(
        _ name: String, words: [String], @ViewBuilder draw: @escaping (String) -> Word
    ) -> some View {
        modifier(WordBreakProbe(name: name, words: words, draw: draw))
    }

    /// Probes this text for a broken word and for an ending cut short, under
    /// `-exposeWordBreaks 1`; `floor` is its `minimumScaleFactor`, 1 if none.
    /// `draw` draws a string in the text's own font. A no-op otherwise.
    func probingWholeText<Drawn: View>(
        _ name: String, _ text: String, floor: CGFloat = 1,
        @ViewBuilder draw: @escaping (String) -> Drawn
    ) -> some View {
        modifier(WholeTextProbe(name: name, text: text, floor: floor, draw: draw))
    }
}
#else
import SwiftUI

extension View {
    /// Nothing outside Debug.
    func probingWordBreaks<Word: View>(
        _ name: String, words: [String], @ViewBuilder draw: @escaping (String) -> Word
    ) -> some View {
        self
    }

    /// Nothing outside Debug.
    func probingWholeText<Drawn: View>(
        _ name: String, _ text: String, floor: CGFloat = 1,
        @ViewBuilder draw: @escaping (String) -> Drawn
    ) -> some View {
        self
    }
}
#endif
