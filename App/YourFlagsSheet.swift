import PeachEngine
import SwiftUI

/// Your flags, on its own (Antoine, 22 November): a sheet, never inside
/// Settings, so the list can't push the game's settings out of view. Opened
/// from Settings' row, or over a card from its line. The web's `YourFlags`.
///
/// Each flag, newest first: the word over its reason, "Waiting to send" only
/// on a flag that waits, and Take back (Antoine, 14 December). No row says
/// Sent, the usual case. Taking back the last one closes the list. At the
/// default size Take back sits beside its flag; at the accessibility sizes,
/// under it, the same on every row, so the word keeps the row's width.
struct YourFlagsSheet: View {
    let store: FlagStore
    let onClose: () -> Void

    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var hadFlags = false

    private var card: RoundedRectangle {
        RoundedRectangle(cornerRadius: Cute.cardRadius, style: .continuous)
    }

    var body: some View {
        let newest = Array(store.list.reversed())
        ZStack {
            Cute.pageBackground.ignoresSafeArea()
            // The rows' word-break readings under `-exposeWordBreaks 1`: the
            // list is a sheet, which can take the board's readout out of
            // XCUITest's reach.
            #if DEBUG
            WordBreakReport()
                .dynamicTypeSize(.large)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
            #endif
            VStack(spacing: 0) {
                ScrollView {
                    VStack(alignment: .leading, spacing: 18) {
                        Text(FlagCopy.yourFlags)
                            .font(CuteFont.display(26, relativeTo: .title2))
                            .foregroundStyle(Cute.ink)
                            .frame(maxWidth: .infinity)
                            .accessibilityAddTraits(.isHeader)
                            .accessibilityIdentifier("YourFlagsTitle")
                        VStack(spacing: 0) {
                            ForEach(Array(newest.enumerated()), id: \.element.id) { index, flag in
                                row(flag, index)
                                if flag.id != newest.last?.id {
                                    Rectangle().fill(Cute.rule).frame(height: 1).padding(.leading, 18)
                                }
                            }
                        }
                        .background(card.fill(Cute.paperDeep))
                        Text(store.isFull ? FlagCopy.listNote + " " + FlagCopy.full : FlagCopy.listNote)
                            .font(CuteFont.body(13, relativeTo: .footnote))
                            .foregroundStyle(Cute.inkFaint)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                    .padding(.horizontal, 22)
                    .padding(.vertical, 28)
                }
                .scrollBounceBehavior(.basedOnSize)
                SheetCloseButton(identifier: "YourFlagsClose", action: onClose)
            }
        }
        .onAppear { hadFlags = !store.list.isEmpty }
        // Taking back the last flag leaves nothing to show, so the list closes.
        .onChange(of: store.list.isEmpty) { _, empty in
            if empty && hadFlags { onClose() }
        }
    }

    private static let stateFont = CuteFont.body(13, relativeTo: .footnote)

    /// A row's reason over its state, each a line of its own.
    private func stateLines(_ flag: DeviceFlag, waiting: Bool, index: Int) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(FlagCopy.reasonLine(flag.reason))
                .probingWordBreaks("flagReason\(index)", words: [FlagCopy.reasonLine(flag.reason)]) {
                    Text($0).font(Self.stateFont)
                }
            if waiting {
                Text(FlagCopy.waiting)
                    .foregroundStyle(Cute.accentDeep)
                    .probingWordBreaks("flagWaiting\(index)", words: [FlagCopy.waiting]) {
                        Text($0).font(Self.stateFont)
                    }
            }
        }
    }

    /// `index` is the row's place in the list, newest first, which names its
    /// word-break readings.
    private func row(_ flag: DeviceFlag, _ index: Int) -> some View {
        let large = typeSize.isAccessibilitySize
        let waiting = flag.state == .waiting
        let spoken = FlagCopy.rowSpoken(word: flag.word, reason: flag.reason, waiting: waiting)
        let layout = large
            ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6))
            : AnyLayout(HStackLayout(alignment: .center, spacing: 12))
        return layout {
            VStack(alignment: .leading, spacing: 2) {
                Text(flag.word)
                    .font(CuteFont.body(16, weight: "SemiBold", relativeTo: .body))
                    .foregroundStyle(Cute.ink)
                Group {
                    // The reason and "Waiting to send" share a line where it
                    // fits. Where it doesn't, and at the accessibility sizes,
                    // the state has a line of its own, so it never breaks
                    // inside "Waiting to send" or ends a line on the dot.
                    if large {
                        stateLines(flag, waiting: waiting, index: index)
                    } else if waiting {
                        ViewThatFits(in: .horizontal) {
                            Text("\(FlagCopy.reasonLine(flag.reason))  ·  \(Text(FlagCopy.waiting).foregroundStyle(Cute.accentDeep))")
                                .probingWordBreaks("flagLine\(index)",
                                                   words: ["\(FlagCopy.reasonLine(flag.reason))  ·  \(FlagCopy.waiting)"]) {
                                    Text($0).font(Self.stateFont)
                                }
                            stateLines(flag, waiting: waiting, index: index)
                        }
                    } else {
                        Text(FlagCopy.reasonLine(flag.reason))
                    }
                }
                .font(Self.stateFont)
                .foregroundStyle(Cute.inkFaint)
            }
            .fixedSize(horizontal: false, vertical: true)
            // One line for VoiceOver, the row as Take back carries it.
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(spoken)
            .accessibilityIdentifier("YourFlagsRow")
            if !large { Spacer(minLength: 8) }
            Button { Task { await store.takeBack(flag.id) } } label: {
                Text(FlagCopy.takeBack)
                    .font(CuteFont.body(14, weight: "SemiBold", relativeTo: .subheadline))
                    .foregroundStyle(Cute.accentDeep)
                    .frame(minHeight: 44)
                    .padding(.horizontal, 4)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Named "Take back" on every row, and told apart by its row's
            // words, as the web's `aria-describedby` does.
            .accessibilityLabel(FlagCopy.takeBack)
            .accessibilityValue(spoken)
        }
        .padding(.horizontal, 18)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
