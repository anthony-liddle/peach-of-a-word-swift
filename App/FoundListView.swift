import SwiftUI
import PeachEngine

/// A wrapping row layout, the equivalent of CSS `flex-wrap: wrap`.
///
/// SwiftUI has no wrapping stack, so this is the one piece of layout that had to
/// be written by hand rather than expressed. The web says
/// `display: flex; flex-wrap: wrap; gap: 0.3rem 0.75rem` and is done.
struct FlowLayout: Layout {
    // The web uses `gap: 0.3rem 0.75rem`: a small row gap and a larger column
    // gap. The asymmetry is the point. An equal gap makes wrapped rows read as
    // separate lines rather than as one continuous flow of words.
    //
    // Rows are sized from the chips' own heights, which are now sized from the
    // text rather than from a tap target. See `WordChip`.
    var horizontalSpacing: CGFloat = 12
    var verticalSpacing: CGFloat = 5

    /// Whether a subview wider than the whole row is offered the row's width,
    /// so its words wrap, rather than placed on one line past the edge. The
    /// web's flex items do this. Only the found list's key asks: its last
    /// entry, "the peach of a word", is wider than the key at the largest
    /// sizes, and Antoine chose a second line at full size (5 November 2026).
    var wrapsWideSubviews = false

    /// Split the subviews into rows that fit the proposed width. Each keeps the
    /// proposal it was measured with, so it's placed at that one: a wrapped
    /// subview offered back its own measured width can wrap differently.
    private func rows(_ subviews: Subviews, width: CGFloat) -> [[(Int, CGSize, ProposedViewSize)]] {
        var rows: [[(Int, CGSize, ProposedViewSize)]] = [[]]
        var x: CGFloat = 0
        for index in subviews.indices {
            var size = subviews[index].sizeThatFits(.unspecified)
            var proposal = ProposedViewSize(size)
            if wrapsWideSubviews && size.width > width {
                proposal = ProposedViewSize(width: width, height: nil)
                size = subviews[index].sizeThatFits(proposal)
            }
            let needed = rows[rows.count - 1].isEmpty ? size.width : size.width + horizontalSpacing
            if x + needed > width && !rows[rows.count - 1].isEmpty {
                rows.append([(index, size, proposal)])
                x = size.width
            } else {
                rows[rows.count - 1].append((index, size, proposal))
                x += needed
            }
        }
        return rows
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        let laid = rows(subviews, width: width)
        let height = laid.reduce(into: CGFloat.zero) { total, row in
            total += (row.map(\.1.height).max() ?? 0) + verticalSpacing
        }
        return CGSize(width: width, height: max(0, height - verticalSpacing))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize,
                       subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in rows(subviews, width: bounds.width) {
            var x = bounds.minX
            let rowHeight = row.map(\.1.height).max() ?? 0
            for (index, size, proposal) in row {
                subviews[index].place(
                    at: CGPoint(x: x, y: y + (rowHeight - size.height) / 2),
                    proposal: proposal
                )
                x += size.width + horizontalSpacing
            }
            y += rowHeight + verticalSpacing
        }
    }
}

/// One found word: its mark, the word, and what it was worth.
struct WordChip: View {
    /// Read so the slanted face is sized, and redrawn, with the text size
    /// (`CuteFont.bodyOblique`).
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    @Environment(\.peachCostume) private var costume
    let found: FoundWord
    /// The glint's count when this chip is a new Mythic find's, so its gem
    /// glints once; nil for every other chip. See `GameModel.glint`.
    var glint: Int? = nil
    /// What tapping this chip does. Nil draws the same chip as a word, not a
    /// button: a read-only surface, such as a run while its clock runs, has
    /// nothing to open, and a button that opens nothing promises VoiceOver an
    /// action that never comes (vault, `reports/2026-11-25 Accessibility
    /// Labels.md`, finding 2).
    var onSelect: (() -> Void)? = nil
    /// The chip's LAYOUT height, matching the web's `min-height: 24px`.
    ///
    /// This is not the tap target. The touch region is expanded separately
    /// below, so a small chip carries a large one without inflating the row.
    ///
    /// **Why 24 and not 44, on the record rather than as a quietly lowered
    /// standard.** 44pt is Apple's figure for standalone controls. WCAG 2.5.8
    /// sets 24 by 24 as the minimum and carves out an explicit exception for
    /// inline targets constrained by the line height of surrounding text, which
    /// is exactly what these are: words in a flowing paragraph, not buttons in
    /// a row. Sizing them as standalone controls gave roughly 30pt of box
    /// around 20pt of text and broke the flow the list depends on. The web
    /// settled the same question the same way, and its 24px chips are tapped
    /// daily on a phone without complaint.
    @ScaledMetric(relativeTo: .body) private var chipHeight: CGFloat = 24

    /// How far the touch region extends past the chip, per side.
    ///
    /// **Half the gap, not the 10pt this used to hold, and the difference is
    /// not a lowered standard.** The old value was written for a button that
    /// was removed before it ever ran, alongside a claim that it took the
    /// effective target "to roughly 44pt without costing a single point of row
    /// height". The first half was true and the second half was true, and the
    /// two together are not: `FlowLayout` sets a 12pt column gap and a 5pt row
    /// gap, so two neighbouring chips each reaching 10pt outward **overlap by
    /// 8pt horizontally and 15pt vertically**. SwiftUI resolves an overlapping
    /// content shape in favour of the later subview, so taps in the seam open
    /// the next word along, systematically and in one direction. A target that
    /// opens the wrong word is worse than a small one.
    ///
    /// Half the gap on each side tiles instead: every point in the list belongs
    /// to exactly one chip, with no overlap and no dead space between them. The
    /// effective target becomes 29pt tall by the word's width plus 12.
    ///
    /// **24pt was already the defended figure**, and the comment on
    /// `chipHeight` makes that case: WCAG 2.5.8 sets 24 by 24 and carves out an
    /// explicit exception for inline targets constrained by surrounding text,
    /// which is exactly what a word in a flowing paragraph is. Tiling to the
    /// gaps is a strict improvement on that floor rather than a retreat from
    /// 44, which was never reachable here without taking a neighbour's taps.
    private let horizontalTouchInset: CGFloat = 6
    private let verticalTouchInset: CGFloat = 2.5

    /// **A button again.**
    ///
    /// These were built as real buttons so the definition reveal could drop in
    /// later, then made inert, because the reveal was blocked and a control
    /// that invites a tap and then ignores it is worse than a label: it reads
    /// as broken, and VoiceOver announces "button" and promises an action that
    /// never comes. The corpus ships as of this change, so the promise can be
    /// kept and the announcement is now accurate.
    ///
    /// It is the wrapper that comment predicted rather than a rebuild. The chip
    /// structure, the marks, the points and the row rhythm are untouched: what
    /// is added is a `Button`, a content shape, and the pad-out-then-pad-back
    /// sandwich that grows the touch region without growing the layout. That
    /// last part is why `FlowLayout` still measures the same chip: it asks each
    /// subview for `sizeThatFits(.unspecified)`, and the negative padding
    /// returns that answer to what it was.
    var body: some View {
        if let onSelect {
            Button(action: onSelect) { content }
                // Plain, so the chip keeps its own colours. The default style
                // would tint the word and the mark accent blue, which would
                // make the rarity marks mean nothing.
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .spokenName(spoken, shown: found.word)
                .accessibilityHint(Self.hint)
        } else {
            // The same chip, measured the same, with nothing to open.
            content
                .accessibilityElement(children: .combine)
                .spokenName(spoken, shown: found.word)
        }
    }

    /// The chip itself: its mark, the word, and what an off-page find earned.
    private var content: some View {
        HStack(spacing: 5) {
            RarityMark(category: found.category)
                // Over the mark and behind it, never in the row, so the
                // chip's layout is the same while it glints.
                .glinting(glint, in: "list")
            // The web sets the source word in a semibold oblique and every
            // off-page rung in the discovery ink; the app painted all of
            // them `ink`, so the ladder's colour stopped at the mark. See
            // `WordCategory.textTint`.
            Text(found.word)
                .font(found.category == .source
                      ? CuteFont.bodyOblique(17, weight: "SemiBold", relativeTo: .body, at: dynamicTypeSize)
                      : CuteFont.body(17, relativeTo: .body))
                .foregroundStyle(found.category.textTint)
            if found.category.isOffPage {
                // Off-page finds show what they were worth. Set words do not:
                // the group's "X of Y" already accounts for them, and a
                // number on every chip would bury the ones that earned extra.
                //
                // **A deliberate difference from the web, decided rather
                // than overlooked.** The web prints points on every find,
                // set words included, in a muted ink. Reviewed on
                // 2026-08-29 alongside the three found-list mismatches Bea
                // did raise, and kept: she did not raise this one, the
                // reason above still holds, and matching the web here would
                // make the list noisier for no stated benefit. Recorded so
                // the next person to diff the two surfaces finds a decision
                // instead of what looks like an omission.
                Text("+\(found.score)")
                    .font(CuteFont.body(13, weight: "SemiBold", relativeTo: .caption))
                    .foregroundStyle(Cute.discovery)
                    .monospacedDigit()
            }
        }
        .frame(minHeight: chipHeight)
        .padding(.horizontal, horizontalTouchInset)
        .padding(.vertical, verticalTouchInset)
        .contentShape(Rectangle())
        .padding(.horizontal, -horizontalTouchInset)
        .padding(.vertical, -verticalTouchInset)
    }

    /// What VoiceOver hears for the chip, button or not.
    private var spoken: String {
        "\(found.word), \(found.category.spokenName), "
            + (found.category == .source ? costume.map { "\($0.spoken), " } ?? "" : "")
            + counted(found.score, "point")
    }

    /// What a chip does, as VoiceOver hints it. The well's line says the same,
    /// since a tap on it opens the same card.
    static let hint = "Shows the definition"
}

struct FoundListView: View {
    /// Read so the slanted face is sized, and redrawn, with the text size
    /// (`CuteFont.bodyOblique`).
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let puzzle: Puzzle
    let found: [String]
    let standing: TierStanding
    /// The date the board belongs to, so a share names the right day even if
    /// midnight has passed while the app stayed open.
    var boardDate: Date = Date()
    /// What tapping a chip does, threaded down to `WordChip`.
    ///
    /// A closure rather than the model, so this view keeps taking only the data
    /// it renders. It is already built from a puzzle, a word list and a
    /// standing rather than from `GameModel`, and handing it the model to reach
    /// one method would trade that for nothing.
    /// The glosses, carried through to the summary's rung sheets.
    var definitions: [String: String] = [:]
    /// Who wrote them, carried the same way and for the same distance.
    let provenance: GlossProvenance
    /// A new Mythic find to glint, from the model. See `GameModel.glint`.
    var glint: GameModel.Glint? = nil
    var onSelect: (FoundWord) -> Void = { _ in }

    /// Seeing what you missed: the basket words not found, once the board has
    /// ended; empty before.
    var missed: [String] = []
    /// The button under the key, while it's offered; nil when it isn't.
    var onEnd: (() -> Void)? = nil
    /// A missing word's card.
    var onMissed: (String) -> Void = { _ in }
    /// The board ended on this screen, so the reveal takes the focus.
    var endedHere = false

    /// Word counts by length, from Settings. See `LengthCountsSetting`.
    @AppStorage(LengthCountsSetting.key) private var lengthCounts = true

    #if DEBUG
    /// The key's numbers for `-exposeKeyFit 1`. See `KeyFitProbe`.
    @State private var keyFit: [String: KeyFitProbe.Reading] = [:]
    @State private var keyRoom: CGFloat = 0
    #endif

    init(puzzle: Puzzle, found: [String], standing: TierStanding,
         boardDate: Date = Date(),
         definitions: [String: String] = [:],
         provenance: GlossProvenance,
         glint: GameModel.Glint? = nil,
         missed: [String] = [],
         onEnd: (() -> Void)? = nil,
         onMissed: @escaping (String) -> Void = { _ in },
         endedHere: Bool = false,
         onSelect: @escaping (FoundWord) -> Void = { _ in }) {
        self.missed = missed
        self.onEnd = onEnd
        self.onMissed = onMissed
        self.endedHere = endedHere
        self.puzzle = puzzle
        self.found = found
        self.standing = standing
        self.boardDate = boardDate
        self.definitions = definitions
        self.provenance = provenance
        self.glint = glint
        self.onSelect = onSelect
        self.words = classifyFound(found, in: puzzle)
    }

    // One classification pass, shared by the summary and the groups, so a word
    // is never Rare in one readout and something else in the other.
    /// Classified once, at init.
    ///
    /// This was a computed property read eight times per render, so
    /// `classifyFound` ran over every found word eight times for one pass of
    /// the view. Measured at 43 microseconds over 75 words, so it was never the
    /// input problem it was investigated as, and it is still the same
    /// one-source-of-truth shape this project keeps hitting.
    private let words: [FoundWord]

    /// The space between the list's rows, and so between the empty basket's
    /// line and the key under it.
    private static let rowSpacing: CGFloat = 18
    /// The empty basket's line's own space over it.
    private static let emptyLineLead: CGFloat = 24

    var body: some View {
        VStack(alignment: .leading, spacing: Self.rowSpacing) {
            // The heading the app never had, and the total that goes with it.
            //
            // Both live here rather than in the pinned summary, and that is the
            // point: the pinned row is set progress ("35 of 85 words"), while
            // this total counts every find including off-page ones. They are
            // different numbers, so putting the new one in the pinned row would
            // read as a contradiction of the number beside it, and would grow
            // that row to a fourth line at accessibility sizes, where it
            // already stacks. The pinned row was pinned so it would stop
            // moving; this leaves it alone.
            //
            // Together they also sit where the web puts them, immediately above
            // the word groups.
            // The heading, with Share on its trailing edge.
            //
            // A section header carrying its own action is the standard iOS
            // shape, it reclaims a row on a screen where 62pt of chrome was a
            // project, and it keeps Share reachable without scrolling to it.
            // It moves an existing pairing rather than inventing one: Share sat
            // with the summary row before this.
            HStack(alignment: .firstTextBaseline) {
                Text(Vocabulary.glossaryTitle)
                    .font(CuteFont.display(20, relativeTo: .title3))
                    .foregroundStyle(Cute.ink)
                Spacer(minLength: 8)
                // Invisible rather than absent before the first find, which is
                // the argument `FoundSummary` already makes about its own
                // zeros: a control that appears later is a row that changes
                // height later.
                ShareSummaryButton(puzzle: puzzle, found: found,
                                   standing: standing, boardDate: boardDate)
                    .opacity(found.isEmpty ? 0 : 1)
                    .allowsHitTesting(!found.isEmpty)
                    .accessibilityHidden(found.isEmpty)
            }

            // The counts, no longer pinned above the scroll. See `ContentView`
            // for the reversal this is.
            FoundSummary(puzzle: puzzle, found: found, standing: standing,
                         boardDate: boardDate, definitions: definitions,
                         provenance: provenance)

            if !found.isEmpty {
                Text("\(counted(words.count, "word")) found")
                    .font(CuteFont.body(13, relativeTo: .footnote))
                    .foregroundStyle(Cute.inkFaint)
                    .monospacedDigit()
            }

            bestWord

            if found.isEmpty {
                // The line, and florettes around it. This is the screen she
                // sees first every morning and it was one sentence alone in the
                // region.
                //
                // The florettes are a background on a frame that claims no extra
                // height, so the empty state measures exactly what it measured
                // before. That matters more here than anywhere: the decoration
                // vanishes when the first word lands, and the empty state and
                // the first-find state are different heights by definition, so
                // anything that added height would shove the list at the worst
                // possible moment. `FirstFindShove` is the check.
                Text(Vocabulary.emptyFoundList)
                    .font(CuteFont.body(15, relativeTo: .subheadline))
                    .foregroundStyle(Cute.inkFaint)
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.top, Self.emptyLineLead)
                    // **In the two bands round the line that keep their
                    // height at every text size:** its lead over it, and the
                    // list's row spacing under it, before the key. The same
                    // two constants set those bands and place the florettes,
                    // so a change to either moves both.
                    //
                    // **They were placed by fractions of an 84pt frame from
                    // the lead's top, and that stopped fitting.** 84pt was the
                    // line and the slack beneath it on an iPhone 16 Pro, when
                    // the credits came next, 49.7pt below. Then the key came
                    // between, 18pt below. Shot on 23 October 2026 on an iPhone
                    // SE and an iPhone 18 Pro Max:
                    // - where the line is one line, two florettes sat on the
                    //   key's first line, at L on both;
                    // - where it wraps, at XXXL on the SE and at the
                    //   accessibility sizes on both, the frame's lower part
                    //   is the sentence, so they sat on its words.
                    .background {
                        EmptyBasketDecoration(above: Self.emptyLineLead, below: Self.rowSpacing)
                    }
            } else {
                // The summary is no longer here. It is pinned above the scroll
                // as `FoundSummary`, because a status line you have to scroll
                // to find is not a status line.
                // Every length from the first find, each with its count, as the
                // web shows them (Antoine and Bea, 21 November 2026). With Word
                // counts by length off, a length shows once she has a word that
                // long, of either kind, which is how the app showed them before.
                ForEach(buildGroups(words, in: puzzle)) { group in
                    if lengthCounts || !group.setWords.isEmpty || !group.offPageWords.isEmpty {
                        groupView(group)
                    }
                }
            }
            // The reveal above the key, and the button under it.
            if !missed.isEmpty {
                MissedSection(puzzle: puzzle, missed: missed, focusNow: endedHere, onSelect: onMissed)
            }
            legend
            if let onEnd {
                MissedEndButton(action: onEnd)
            }
            Colophon()
        }
        #if DEBUG
        // `-exposeKeyFit 1` prints how far the key's entries reach, how wide
        // the key is, the widest entry's one-line width and the most lines any
        // entry takes, so `KeyAtEverySize` can hold every entry inside, and
        // wrapped only where one line can't fit.
        .overlay(alignment: .bottomLeading) {
            if KeyFitProbe.isOn {
                Text(String(format: "reach=%.2f room=%.2f wide=%.2f lines=%d",
                            keyFit.values.map(\.reach).max() ?? 0, keyRoom,
                            keyFit.values.map(\.line.width).max() ?? 0,
                            keyFit.values.map(\.lines).max() ?? 0))
                    .font(.caption2)
                    .accessibilityIdentifier("DebugKeyFit")
            }
        }
        #endif
    }

    /// The glint's count when this chip is the new Mythic find's, so its gem
    /// glints; nil for every other chip.
    private func glintSeq(for word: FoundWord) -> Int? {
        guard word.category == .mythic, let glint, glint.word == word.word else { return nil }
        return glint.seq
    }

    /// The single highest-scoring find.
    ///
    /// Ported from the web's `bestOf`: the highest score wins and a tie goes to
    /// the earliest found, since its reduce keeps the incumbent on equality.
    /// The chip is the same one the list below renders, so the mark, the colour
    /// and the points agree by construction rather than by being copied.
    @ViewBuilder
    private var bestWord: some View {
        if let best = words.reduce(nil, { (b: FoundWord?, w) in
            b == nil || w.score > b!.score ? w : b
        }) {
            // The chip beside its label where both fit on one line, and under
            // it where they don't: side by side at the largest sizes, the chip
            // was squeezed narrower than its word, "acin" over "g" on an
            // iPhone 17 Pro Max at AX5 (21 November 2026).
            // `WholeWordsAtEverySize` holds it.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 8) {
                    bestWordLabel
                    bestWordChip(best)
                }
                VStack(alignment: .leading, spacing: 4) {
                    bestWordLabel
                    bestWordChip(best)
                }
            }
        }
    }

    private var bestWordLabel: some View {
        Text("Best word")
            .font(CuteFont.body(12, weight: "SemiBold", relativeTo: .caption))
            .tracking(1.4)
            .textCase(.uppercase)
            .foregroundStyle(Cute.inkFaint)
    }

    private func bestWordChip(_ best: FoundWord) -> some View {
        WordChip(found: best, glint: glintSeq(for: best)) { onSelect(best) }
            // One word, so any second line is a broken word.
            .probingWordBreaks("best", words: [best.word]) { _ in WordChip(found: best) }
    }

    /// What the marks mean.
    ///
    /// The app has never had this and the web has always had it, which makes it
    /// the one item in this pass that adds an element rather than moving one.
    /// It earns its place because the rung marks are implicitly labelled by the
    /// tally row above and the other two are not: nothing in the app says what
    /// the heart or the peach stand for.
    ///
    /// Last, after the groups, where the web puts it and where space is
    /// cheapest: the foot of a scroll region.
    ///
    /// `accessibilityHidden`, as the web's is. It is a key to a visual code,
    /// and every chip it explains already says its own category aloud.
    private var legend: some View {
        // The mark stays centred against a wrapped entry's two lines, as the
        // web's `align-items: center` holds it.
        FlowLayout(horizontalSpacing: 12, verticalSpacing: 6, wrapsWideSubviews: true) {
            Text(Vocabulary.legendCaption)
                .font(CuteFont.body(11, weight: "SemiBold", relativeTo: .caption2))
                .tracking(1.2)
                .textCase(.uppercase)
            entry(.set, Vocabulary.keyInContainer)
            entry(.uncommon, "Uncommon")
            entry(.rare, "Rare")
            entry(.mythic, "Mythic")
            entry(.source, Vocabulary.keySourceWord)
            if !missed.isEmpty {
                HStack(spacing: 4) {
                    MissedMark(isPeach: false)
                    Text(Vocabulary.notFound)
                }
            }
        }
        #if DEBUG
        .modifier(KeyFitProbe(room: $keyRoom))
        #endif
        .font(CuteFont.body(11, relativeTo: .caption2))
        .foregroundStyle(Cute.inkFaint)
        .padding(.top, 10)
        .accessibilityHidden(true)
        #if DEBUG
        // `-exposeKeyFrame 1` stands an element over the key, which VoiceOver
        // skips, so the missed words' tests can measure where the button and
        // the reveal sit against it.
        .overlay {
            if UserDefaults.standard.bool(forKey: "exposeKeyFrame") {
                Color.clear
                    .accessibilityElement()
                    .accessibilityLabel("key")
                    .accessibilityIdentifier("DebugKeyFrame")
            }
        }
        #endif
    }

    private func entry(_ category: WordCategory, _ label: String) -> some View {
        HStack(spacing: 4) {
            RarityMark(category: category)
            Text(label)
        }
        #if DEBUG
        .modifier(KeyFitProbe.Entry(label: label, readings: $keyFit))
        #endif
    }


    private func groupView(_ group: LengthGroup) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .firstTextBaseline) {
                Text(counted(group.length, "letter"))
                    .font(CuteFont.display(15, relativeTo: .subheadline))
                    .foregroundStyle(Cute.inkSoft)
                Spacer(minLength: 8)
                if group.setTotal > 0 {
                    Text("\(group.setFound) of \(group.setTotal)")
                        .font(CuteFont.body(13, relativeTo: .footnote))
                        .foregroundStyle(Cute.inkFaint)
                        .monospacedDigit()
                }
            }
            .accessibilityElement(children: .combine)

            if !group.setWords.isEmpty {
                FlowLayout() {
                    ForEach(group.setWords) { word in
                        WordChip(found: word, glint: glintSeq(for: word)) { onSelect(word) }
                    }
                }
            }

            // Only when a group carries both. Without it a row reads "1 of 2"
            // above two chips and looks wrong, because the count describes the
            // set list only. Set-only groups stay clean and label-free.
            if group.needsAlsoFound {
                // Obliqued rather than italicised, matching the web's
                // `.found__rung-note`. See `CuteFont.bodyOblique`.
                Text("also found")
                    .font(CuteFont.bodyOblique(12, relativeTo: .caption1, at: dynamicTypeSize))
                    .foregroundStyle(Cute.inkFaint)
                    .padding(.top, 2)
            }

            if !group.offPageWords.isEmpty {
                FlowLayout() {
                    ForEach(group.offPageWords) { word in
                        WordChip(found: word, glint: glintSeq(for: word)) { onSelect(word) }
                    }
                }
            }
        }
    }
}

#if DEBUG
/// How the key fits, in the layout's own numbers, for `-exposeKeyFit 1`.
///
/// The key is hidden from VoiceOver, so XCUITest can't find it, and the frame
/// XCUITest reports is the ink rather than the layout anyway. The key's
/// `FlowLayout` wraps an entry wider than the key onto more lines. This
/// reports, in the key's own space, how far each entry reaches, the key's
/// width, and each entry's lines against a copy of it on one line. Reach alone
/// can't tell a wrapped entry from one cut short, which stays inside too.
struct KeyFitProbe: ViewModifier {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "exposeKeyFit") }
    static let space = "KeyFitProbe"

    /// One entry as laid out, and the size it takes on one line.
    struct Reading: Equatable {
        var reach: CGFloat = 0
        var height: CGFloat = 0
        var line: CGSize = .zero
        /// Its height over its one-line height, so a second line reads as 2.
        var lines: Int { line.height > 0 ? Int((height / line.height).rounded()) : 0 }
    }

    @Binding var room: CGFloat

    func body(content: Content) -> some View {
        if Self.isOn {
            content
                .coordinateSpace(.named(Self.space))
                .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { room = $0 }
        } else {
            content
        }
    }

    /// One entry, reporting how far right it reaches and how tall it is, and
    /// the size of a hidden copy that's held to one line. The latest of each,
    /// so a pass laid out at another width can't leave a stale one.
    struct Entry: ViewModifier {
        let label: String
        @Binding var readings: [String: Reading]

        func body(content: Content) -> some View {
            if KeyFitProbe.isOn {
                content
                    .onGeometryChange(for: CGRect.self) {
                        $0.frame(in: .named(KeyFitProbe.space))
                    } action: {
                        readings[label, default: Reading()].reach = $0.maxX
                        readings[label, default: Reading()].height = $0.height
                    }
                    .background {
                        content.fixedSize().hidden()
                            .onGeometryChange(for: CGSize.self) { $0.size } action: {
                                readings[label, default: Reading()].line = $0
                            }
                    }
            } else {
                content
            }
        }
    }
}
#endif
