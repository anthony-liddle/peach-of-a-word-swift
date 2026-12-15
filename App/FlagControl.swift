import PeachEngine
import SwiftUI

// MARK: - What a card needs to flag a word

private struct FlagStoreKey: EnvironmentKey {
    static var defaultValue: FlagStore? { nil }
}

private struct FlagDayKey: EnvironmentKey {
    static var defaultValue: String? { nil }
}

extension EnvironmentValues {
    /// The phone's flags. Nil in previews, which then show no flag.
    var flagStore: FlagStore? {
        get { self[FlagStoreKey.self] }
        set { self[FlagStoreKey.self] = newValue }
    }

    /// The board's calendar day, which a flag names. Nil with no board up.
    var flagDay: String? {
        get { self[FlagDayKey.self] }
        set { self[FlagDayKey.self] = newValue }
    }
}

extension View {
    /// The flags, and the day of the board in play, for the cards under this.
    func wordFlags(day: String?) -> some View {
        environment(\.flagStore, WordFlags.store).environment(\.flagDay, day)
    }
}

// MARK: - The flag

/// A pennant on a pole, the web's `FlagIcon`, from its 16-point drawing.
private struct FlagShape: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 16
        let x0 = rect.midX - 8 * s, y0 = rect.midY - 8 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + x * s, y: y0 + y * s) }
        var path = Path()
        path.move(to: p(3.5, 1.5))
        path.addLine(to: p(3.5, 14.5))
        path.move(to: p(3.5, 2.5))
        path.addLine(to: p(11.7, 2.5))
        path.addLine(to: p(9.8, 5.5))
        path.addLine(to: p(11.7, 8.5))
        path.addLine(to: p(3.5, 8.5))
        return path
    }
}

/// The flag's glyph. It grows with the text, as the words beside it do, and
/// stops at its 44-point target (Antoine's cap, 21 November).
struct FlagIcon: View {
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 17

    var body: some View {
        let side = min(size, 44)
        FlagShape()
            .stroke(style: StrokeStyle(lineWidth: side * 1.4 / 16, lineCap: .round, lineJoin: .round))
            .frame(width: side, height: side)
    }
}

/// The pennant alone, to fill, from the same 16-point drawing.
private struct FlagPennant: Shape {
    func path(in rect: CGRect) -> Path {
        let s = min(rect.width, rect.height) / 16
        let x0 = rect.midX - 8 * s, y0 = rect.midY - 8 * s
        func p(_ x: CGFloat, _ y: CGFloat) -> CGPoint { CGPoint(x: x0 + x * s, y: y0 + y * s) }
        var path = Path()
        path.move(to: p(3.5, 2.5))
        path.addLine(to: p(11.7, 2.5))
        path.addLine(to: p(9.8, 5.5))
        path.addLine(to: p(11.7, 8.5))
        path.addLine(to: p(3.5, 8.5))
        path.closeSubpath()
        return path
    }
}

/// The flag filled in, beside a card's line once the word is flagged
/// (Antoine, 14 December). The same size as `FlagIcon`.
struct FlagIconFilled: View {
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = 17

    var body: some View {
        let side = min(size, 44)
        let line = StrokeStyle(lineWidth: side * 1.4 / 16, lineCap: .round, lineJoin: .round)
        ZStack {
            FlagPennant().fill()
            FlagShape().stroke(style: line)
        }
        .frame(width: side, height: side)
    }
}

/// The flag at the foot of a card's scrolling content, under the credit and
/// never in the pinned way out: the glyph and "Flag this word", in the faint
/// ink, with more room above it than the credit has (Antoine, 14 December).
/// It opens the choices as a sheet over the card. The web's `FlagControl`.
///
/// **Once the word is flagged, one line takes its place,** the flag filled in
/// beside what was flagged: "Flagged: not a real word". While reasons are
/// left it reopens the choices, the reasons flagged ticked in place, with a
/// way to Your flags under Cancel; once they're all used, it opens Your
/// flags, where a flag is taken back. VoiceOver lands on it.
///
/// With 50 flags waiting, a line says so where the choices would open.
struct FlagControl: View {
    let word: String
    let card: FlagCard
    /// A found word's grade. The peach card has none.
    let grade: Rung?

    @Environment(\.flagStore) private var store
    @Environment(\.flagDay) private var day
    @State private var asking = false
    @State private var listing = false
    /// Your flags, asked for from the choices: it opens once they've gone,
    /// since one sheet can't come up while another is still going down.
    @State private var listingNext = false
    @AccessibilityFocusState private var focus: Target?
    /// More room above the flag than the definition has above its credit
    /// (16), growing with the text.
    @ScaledMetric(relativeTo: .body) private var gap: CGFloat = 32

    private enum Target: Hashable { case flag, line }

    var body: some View {
        if let store, let day {
            content(store: store, day: day)
        }
    }

    private func content(store: FlagStore, day: String) -> some View {
        let mine = store.list.filter { $0.word == word }
        let flagged = Set(mine.map(\.reason))
        let groups = flagGroups(card: card, grade: grade, flagged: flagged)
        let waiting = mine.contains { $0.state == .waiting }
        // Something left to flag, and room to keep it.
        let open = !groups.isEmpty && !store.isFull
        return VStack(spacing: 6) {
            if !mine.isEmpty {
                flaggedLine(mine.map(\.reason), waiting: waiting, reopens: open)
            } else if open {
                flagButton
            }
            if !groups.isEmpty && store.isFull {
                Text(FlagCopy.full)
                    .font(CuteFont.body(12, relativeTo: .caption))
                    .foregroundStyle(Cute.inkFaint)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.top, gap)
        .sheet(isPresented: $asking, onDismiss: { afterSheet(store) }) {
            FlagPicker(word: word, card: card, grade: grade,
                       choices: flagChoices(card: card, grade: grade, flagged: flagged),
                       onYourFlags: mine.isEmpty ? nil : { listingNext = true; asking = false }) { reason in
                asking = false
                Task { await made(reason, store: store, day: day) }
            } onCancel: {
                asking = false
            }
        }
        .sheet(isPresented: $listing, onDismiss: { afterSheet(store) }) {
            YourFlagsSheet(store: store) { listing = false }
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
        }
    }

    /// The flag, before the word is flagged: the glyph and its words, which
    /// grow with the text, so it needs no Large Content Viewer.
    private var flagButton: some View {
        Button { asking = true } label: {
            HStack(spacing: 6) {
                FlagIcon()
                Text(FlagCopy.flagLabel)
                    .font(Self.flagFont)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .probingWholeText("cardFlag", FlagCopy.flagLabel) { Text($0).font(Self.flagFont) }
            }
            .foregroundStyle(Cute.inkFaint)
            .frame(minHeight: 44)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(FlagCopy.flagLabel)
        .accessibilityHint(FlagCopy.flagHint)
        .accessibilityIdentifier("CardFlag")
        .accessibilityFocused($focus, equals: .flag)
    }

    private static let flagFont = CuteFont.body(13, weight: "SemiBold", relativeTo: .footnote)

    /// The line once flagged, in the flag's place. Voice Control knows it as
    /// "Flagged", and as "Your flags" only once that's where it goes.
    private func flaggedLine(_ reasons: [FlagReason], waiting: Bool, reopens: Bool) -> some View {
        let line = FlagCopy.flaggedLine(reasons, waiting: waiting)
        return Button { if reopens { asking = true } else { listing = true } } label: {
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                FlagIconFilled().alignmentGuide(.firstTextBaseline) { $0[.bottom] - 3 }
                Text(line)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .font(Self.flagFont)
            .foregroundStyle(Cute.inkFaint)
            .frame(minHeight: 44)
            .padding(.horizontal, 8)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(line)
        .accessibilityInputLabels(reopens ? [FlagCopy.flagged] : [FlagCopy.flagged, FlagCopy.yourFlags])
        .accessibilityHint(FlagCopy.flaggedHint(reasonsLeft: reopens))
        .accessibilityIdentifier("CardFlagged")
        .accessibilityFocused($focus, equals: .line)
    }

    /// Once a sheet has gone: Your flags, if the choices asked for it, or
    /// VoiceOver back on the card, on the line once the word is flagged and
    /// on the flag before. A sheet keeps VoiceOver while it's up, so it moves
    /// here, once it has gone.
    private func afterSheet(_ store: FlagStore) {
        if listingNext {
            listingNext = false
            listing = true
            return
        }
        focus = store.list.contains { $0.word == word } ? .line : .flag
    }

    /// Makes the flag, says so, and puts VoiceOver on the line in the flag's
    /// place.
    private func made(_ reason: FlagReason, store: FlagStore, day: String) async {
        _ = await store.flag(word: word, reason: reason, day: day)
        let flag = store.list.first { $0.word == word && $0.reason == reason }
        WordFlags.say(FlagCopy.spoken(sent: flag?.state == .sent))
        focus = .line
    }
}

// MARK: - The picker

/// The picker, a sheet over the card: the title, the groups with their
/// choices, and Cancel. Reopened from a flagged card's line, a reason already
/// flagged stays in its place, ticked and not to be picked again, and a way
/// to Your flags sits under Cancel.
///
/// **It fits its content,** capped at full height, on every card (Antoine, 23
/// November): nothing may be cut off, and at the accessibility sizes it scrolls
/// at full height. Each choice wraps centred, in a box with rounded corners
/// rather than a pill, so a long one doesn't cut into its own ends.
struct FlagPicker: View {
    let word: String
    let card: FlagCard
    let grade: Rung?
    let choices: [FlagChoiceGroup]
    /// Your flags, under Cancel, once the word is flagged. Nil before.
    let onYourFlags: (() -> Void)?
    let onPick: (FlagReason) -> Void
    let onCancel: () -> Void

    @State private var contentHeight: CGFloat = 420

    var body: some View {
        ZStack {
            Cute.pageBackground.ignoresSafeArea()
            ScrollView {
                VStack(spacing: 14) {
                    Text(FlagCopy.pickerTitle(word))
                        .font(CuteFont.body(19, weight: "Bold", relativeTo: .headline))
                        .foregroundStyle(Cute.ink)
                        .multilineTextAlignment(.center)
                        .fixedSize(horizontal: false, vertical: true)
                        .accessibilityAddTraits(.isHeader)
                        .accessibilityIdentifier("FlagPickerTitle")
                    ForEach(choices, id: \.kind) { group in
                        VStack(spacing: 8) {
                            Text(FlagCopy.heading(group.kind))
                                .font(CuteFont.body(12, weight: "Bold", relativeTo: .caption))
                                .tracking(0.6)
                                .textCase(.uppercase)
                                .foregroundStyle(Cute.inkFaint)
                                .accessibilityLabel(FlagCopy.heading(group.kind))
                                .accessibilityAddTraits(.isHeader)
                            ForEach(group.choices, id: \.reason) { option in
                                let label = FlagCopy.choice(option.reason, card: card, grade: grade)
                                if option.flagged {
                                    flagged(label)
                                } else {
                                    choice(label, ink: Cute.accentDeep, edge: Cute.accent) { onPick(option.reason) }
                                }
                            }
                        }
                    }
                    choice(FlagCopy.cancel, ink: Cute.inkFaint, edge: Cute.rule, action: onCancel)
                    if let onYourFlags {
                        Button(action: onYourFlags) {
                            Text(FlagCopy.yourFlags)
                                .font(CuteFont.body(13, weight: "SemiBold", relativeTo: .footnote))
                                .foregroundStyle(Cute.accentDeep)
                                .underline()
                                .frame(minHeight: 44)
                                .padding(.horizontal, 8)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(FlagCopy.yourFlags)
                    }
                }
                .padding(.horizontal, 24)
                .padding(.top, 30)
                .padding(.bottom, 16)
                .background {
                    GeometryReader { proxy in
                        Color.clear
                            .onAppear { contentHeight = proxy.size.height }
                            .onChange(of: proxy.size.height) { _, height in contentHeight = height }
                    }
                }
            }
            .scrollBounceBehavior(.basedOnSize)
            .accessibilityIdentifier("FlagPicker")
        }
        // Taller than the screen is held to full height by the sheet itself.
        .presentationDetents([.height(contentHeight)])
        .presentationDragIndicator(.visible)
    }

    /// A reason already flagged: ticked, in the faint ink, and text rather
    /// than a button, so neither a tap nor Voice Control picks it twice.
    private func flagged(_ label: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("✓").accessibilityHidden(true)
            Text(label)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .font(CuteFont.body(15, weight: "SemiBold", relativeTo: .subheadline))
        .foregroundStyle(Cute.inkFaint)
        .frame(maxWidth: .infinity, minHeight: 44)
        .padding(.horizontal, 16)
        .padding(.vertical, 4)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(FlagCopy.choiceFlagged(label))
    }

    private func choice(_ label: String, ink: Color, edge: Color,
                        action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(label)
                .font(CuteFont.body(15, weight: "SemiBold", relativeTo: .subheadline))
                .foregroundStyle(ink)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, minHeight: 44)
                .padding(.horizontal, 16)
                .padding(.vertical, 4)
                .background(RoundedRectangle(cornerRadius: 26, style: .continuous).stroke(edge, lineWidth: 1))
                .contentShape(RoundedRectangle(cornerRadius: 26, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
    }
}
