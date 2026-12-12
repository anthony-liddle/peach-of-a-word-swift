import SwiftUI
import PeachEngine

// Seeing what you missed (decided 10 December 2026): after a first find, a
// button under the key ends the board and shows the basket words not yet
// found, the peach of a word among them if it wasn't found. It asks first.
// The board takes no more finds after it, nothing it shows counts, and it
// stays ended. The website's is the same feature, in its own looks.

extension Vocabulary {
    static let missedButton = "Shake the tree"
    static let missedHint = "Shows the \(container) words you haven't found, and ends this board. Asks first."
    static let missedTitle = "Shake the tree?"
    /// What ends comes first: at the largest sizes the alert shows only its
    /// first sentence before a scroll. "Today's game", or "this day's game" on
    /// a past board.
    static func missedMessage(rank: String, pastDay: Bool) -> String {
        "This will end \(pastDay ? "this day's" : "today's") game, so you can't come back to find more. "
            + "You'll see every \(container) word you haven't found. Your rank stays at \(rank)."
    }
    static let missedHeading = "Left on the tree"
    static let missedWell = "The tree's been shaken."
    static let notFound = "not found"
}

/// The button under the key, after a first find, while a basket word is
/// missing. Small and quiet, the size of the key's own words, in a thin
/// outline, since it's the way out of a board rather than a part of play; its
/// tap area is the full 44 points each way all the same.
struct MissedEndButton: View {
    let action: () -> Void
    @ScaledMetric(relativeTo: .footnote) private var target: CGFloat = 44

    var body: some View {
        Button(action: action) {
            Text(Vocabulary.missedButton)
                .font(CuteFont.body(14, weight: "SemiBold", relativeTo: .footnote))
                .foregroundStyle(Cute.inkSoft)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 12)
                .padding(.vertical, 3)
                .overlay(Capsule().strokeBorder(Cute.inkSoft, lineWidth: 1))
                .frame(minWidth: max(44, target), minHeight: max(44, target))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier("MissedWordsEnd")
        .accessibilityHint(Vocabulary.missedHint)
        .frame(maxWidth: .infinity)
        .id(Self.scrollID)
    }

    static let scrollID = "MissedWordsEnd"
}

/// The open mark: an open heart where a find has a filled one, and an open
/// peach where the found peach of a word is filled. Shape, not colour, says
/// which is which.
struct MissedMark: View {
    let isPeach: Bool
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 13

    var body: some View {
        Group {
            if isPeach {
                ZStack {
                    Circle()
                        .strokeBorder(Cute.inkSoft, lineWidth: max(1.2, size * 0.12))
                        .frame(width: size * 0.82, height: size * 0.82)
                        .offset(y: size * 0.09)
                    Capsule()
                        .fill(Cute.inkSoft)
                        .frame(width: size * 0.36, height: size * 0.16)
                        .rotationEffect(.degrees(-30))
                        .offset(x: size * 0.14, y: -size * 0.38)
                }
                .frame(width: size, height: size)
            } else {
                Text("\u{2661}")    // open heart
                    .font(.system(size: size))
                    .foregroundStyle(Cute.inkSoft)
            }
        }
        .frame(width: size, alignment: .center)
        .accessibilityHidden(true)
    }
}

/// A missing basket word: the open mark and the word in the softer ink, in a
/// dashed outline, and no points, since it earned none. Opens its card as a
/// find does. Spoken "not found" where a find says its points.
struct MissedChip: View {
    /// Read so the slanted face is sized, and redrawn, with the text size
    /// (`CuteFont.bodyOblique`).
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let word: String
    let isPeach: Bool
    let onSelect: () -> Void
    @ScaledMetric(relativeTo: .body) private var chipHeight: CGFloat = 24

    var body: some View {
        Button(action: onSelect) {
            HStack(spacing: 5) {
                MissedMark(isPeach: isPeach)
                Text(word)
                    .font(isPeach
                          ? CuteFont.bodyOblique(17, weight: "SemiBold", relativeTo: .body, at: dynamicTypeSize)
                          : CuteFont.body(17, relativeTo: .body))
                    .foregroundStyle(Cute.inkSoft)
            }
            .padding(.horizontal, 8)
            .frame(minHeight: chipHeight)
            .overlay(Capsule().strokeBorder(Cute.inkSoft,
                                            style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .spokenName(spoken, shown: word)
        .accessibilityHint(WordChip.hint)
    }

    private var spoken: String {
        "\(word), \(isPeach ? Vocabulary.keySourceWord : Vocabulary.keyInContainer), \(Vocabulary.notFound)"
    }
}

/// The reveal, a section of its own above the key: its heading, which takes
/// VoiceOver's focus as the board ends here, the peach of a word first if it's
/// missing, then each length, longest first. The finds above it don't move.
struct MissedSection: View {
    let puzzle: Puzzle
    let missed: [String]
    let focusNow: Bool
    let onSelect: (String) -> Void
    @AccessibilityFocusState private var headingFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Line()
                .stroke(Cute.inkSoft, style: StrokeStyle(lineWidth: 1, dash: [4, 3]))
                .frame(height: 1)
                .padding(.top, 6)
            Text(Vocabulary.missedHeading)
                .font(CuteFont.display(18, relativeTo: .headline))
                .foregroundStyle(Cute.ink)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("MissedWordsHeading")
                .accessibilityFocused($headingFocused)
                .id(Self.headingID)
            if missed.contains(puzzle.sourceWord) {
                label(Vocabulary.keySourceWord)
                MissedChip(word: puzzle.sourceWord, isPeach: true) { onSelect(puzzle.sourceWord) }
            }
            ForEach(lengths, id: \.self) { length in
                let words = missed.filter { $0.count == length && $0 != puzzle.sourceWord }
                if !words.isEmpty {
                    label(counted(length, "letter"))
                    FlowLayout() {
                        ForEach(words, id: \.self) { word in
                            MissedChip(word: word, isPeach: false) { onSelect(word) }
                        }
                    }
                }
            }
        }
        .task {
            // After the alert has gone, or VoiceOver puts its focus back where
            // the alert was opened from.
            guard focusNow else { return }
            try? await Task.sleep(for: .milliseconds(600))
            headingFocused = true
        }
    }

    /// The heading's scroll target, so the board can bring it into view.
    static let headingID = "MissedWordsHeading"

    private var lengths: [Int] { Array(Set(missed.map(\.count))).sorted(by: >) }

    private func label(_ text: String) -> some View {
        Text(text)
            .font(CuteFont.body(12, weight: "SemiBold", relativeTo: .caption))
            .tracking(1.4)
            .textCase(.uppercase)
            .foregroundStyle(Cute.inkFaint)
    }

    private struct Line: Shape {
        func path(in rect: CGRect) -> Path {
            Path { $0.move(to: CGPoint(x: 0, y: rect.midY)); $0.addLine(to: CGPoint(x: rect.maxX, y: rect.midY)) }
        }
    }
}

#if DEBUG
/// `-scrollToMissed MissedWordsEnd` or `-scrollToMissed MissedWordsHeading`
/// scrolls the board to the button or to the reveal, for the pictures, since
/// simctl can't scroll.
struct ScrollToMissed: ViewModifier {
    let proxy: ScrollViewProxy
    func body(content: Content) -> some View {
        content.task {
            guard let target = UserDefaults.standard.string(forKey: "scrollToMissed") else { return }
            try? await Task.sleep(for: .seconds(1.5))
            proxy.scrollTo(target, anchor: target == MissedEndButton.scrollID ? .center : .top)
        }
    }
}
#endif

/// The ended board's letters: plain letters, not tiles, so nothing on a board
/// that takes no finds looks like it can be tapped. One element for
/// VoiceOver, with every letter in it.
///
/// **One row while they fit it, and two rows of four once they don't,** as the
/// rack has at the largest sizes, so the letters keep their size there. In one
/// row at AX5 each letter had an eighth of the width, and on an SE the m
/// reached the r.
struct EndedLetters: View {
    let letters: [String]

    var body: some View {
        ViewThatFits(in: .horizontal) {
            row(letters)
            VStack(spacing: 6) {
                row(Array(letters.prefix(half)))
                row(Array(letters.dropFirst(half)))
            }
        }
        .padding(.vertical, 8)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("The letters: " + letters.map { $0.uppercased() }.joined(separator: ", "))
        .accessibilityIdentifier("EndedLetters")
    }

    private var half: Int { (letters.count + 1) / 2 }

    /// Each letter at its own width with a little room each side, then spread
    /// across the row, so a row that can't hold them reads as not fitting.
    private func row(_ part: [String]) -> some View {
        HStack(spacing: 0) {
            ForEach(Array(part.enumerated()), id: \.offset) { _, letter in
                Text(letter.lowercased())
                    .font(CuteFont.display(22, relativeTo: .title3))
                    .foregroundStyle(Cute.ink)
                    .fixedSize()
                    .padding(.horizontal, 6)
                    .frame(maxWidth: .infinity)
            }
        }
    }
}
