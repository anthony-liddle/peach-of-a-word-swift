import SwiftUI
import PeachEngine

/// The goal bar: a points climb toward the rack's reachable score.
///
/// **Everything here is read off `TierStanding`.** Nothing is recomputed. The
/// score, the split, the fraction, the rank index and the next rung all come
/// from the one standing the rest of the screen reads, so the label, the bar and
/// the totals cannot drift apart. This project has already found two web bugs
/// caused by computing the same fact twice.
struct TierMeterView: View {
    let standing: TierStanding
    let streak: Int

    /// The day this board belongs to, when it is not today's.
    ///
    /// Nil for the live daily. Non-nil turns the caption's trailing slot from
    /// the streak into the date, which is two fixes in one: a past board gets
    /// the "which day am I on" signal it otherwise has nowhere to put, and the
    /// streak stops being shown beside a board it has nothing to do with.
    var archiveDate: Date?

    /// Opens the title screen, from today's board or a past one: the back
    /// chevron at the top left.
    ///
    /// Nil draws no chevron, which is the meter the top-row guard holds this one
    /// to (`TitleAndTopRowAtEverySize`).
    var onHome: (() -> Void)?

    /// Opens the calendar of past days, from the slot at the top right.
    ///
    /// Nil draws no glyph and keeps its reserve.
    var onOpenArchive: (() -> Void)?

    /// Leaves a past board for the live daily.
    var onReturnToToday: () -> Void = {}

    /// The most points this board can show: its score with every word on it
    /// found. The top row is chosen by it, not by today's score, so it can't
    /// change as the points grow. Nil holds today's score's width.
    var widestScore: Int? = nil

    /// VoiceOver's focus on the way back, so the board can start VoiceOver
    /// there when the title steps aside. Nil where nothing asks.
    var homeFocus: AccessibilityFocusState<Bool>.Binding?

    /// Off-page points can push the score past reachable. The bar fills to full
    /// and the named rank caps at the top; the overflow is the climb toward the
    /// completion peak, which this bar does not measure.
    private var percent: Int { min(100, Int((standing.fraction * 100).rounded())) }

    /// The reserved height for the caption row. Scaled, so Dynamic Type still
    /// grows it, but fixed at any given size so the content cannot move it.
    @ScaledMetric(relativeTo: .caption) private var captionHeight: CGFloat = 17

    /// Whether the caption row may take a second line: on a past board, at
    /// the accessibility sizes. See the row.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    private var captionGrows: Bool { dynamicTypeSize.isAccessibilitySize && archiveDate != nil }

    /// Whether the next rank takes a line of its own, under the caption row:
    /// on today's board at the accessibility sizes. See the line.
    private var nextOnItsOwnLine: Bool { dynamicTypeSize.isAccessibilitySize && archiveDate == nil }

    /// The six ranks' names. Not the crown's: see the top row.
    private static let rankNames = Vocabulary.tierNames

    /// The most points the top row holds room for.
    private var widestPoints: Int { max(widestScore ?? standing.score, standing.score) }

    /// Every line the next rank can show: each rank above the first at its
    /// threshold, and the top of the ladder.
    private static let nextLines: [String] =
        (1..<tiers.count).map { nextLine(Vocabulary.tierNames[$0], at: tiers[$0].threshold) }
        + [Vocabulary.ladderPeak, Vocabulary.basketFull]

    private static func nextLine(_ name: String, at threshold: Double) -> String {
        "Next: \(name) at \(Int((threshold * 100).rounded()))%"
    }

    /// The next rank and how far it is, or the top of the ladder.
    private var nextText: String {
        if let next = standing.next {
            return Self.nextLine(Vocabulary.tierNames[next.index], at: next.threshold)
        }
        // "Top rung" is enough. The explanation that the full set is the peak
        // does not need to live here permanently; the completion card says it
        // properly. "Basket full" only once it is.
        return completed ? Vocabulary.basketFull : Vocabulary.ladderPeak
    }

    /// Completion is the word-count peak above the named ladder. Once reached,
    /// the label holds the crown so the achievement stays visible while play
    /// continues. It is not a points rank.
    private var completed: Bool { isComplete(standing) }

    private var label: String {
        completed ? Vocabulary.crownName : Vocabulary.tierNames[min(standing.index, Vocabulary.tierNames.count - 1)]
    }

    /// The rank's name, with the way back in the margin before it.
    /// A string in the caption row's font, for its probes.
    private func captionText(_ string: String) -> Text {
        Text(string).font(CuteFont.body(12, relativeTo: .caption))
    }

    /// A rank's name in the top row's font.
    private func rankLine(_ name: String) -> Text {
        Text(name).font(CuteFont.display(18, relativeTo: .headline))
    }

    /// Points in the top row's font.
    private func pointsLine(_ points: Int) -> some View {
        Text(counted(points, "point"))
            .font(CuteFont.body(15, weight: "Bold", relativeTo: .subheadline))
            .monospacedDigit()
    }

    /// The rank's name over a hidden copy of every name it can show, so its
    /// room is the widest name's and, stacked, the tallest's. See the top row.
    private func rankSlot(stacked: Bool) -> some View {
        ZStack(alignment: .topLeading) {
            ForEach(Self.rankNames, id: \.self) { name in
                rankLine(name)
                    .fixedSize(horizontal: false, vertical: stacked)
                    .hidden()
                    .accessibilityHidden(true)
            }
            rankText
                .fixedSize(horizontal: false, vertical: stacked)
        }
    }

    /// The points over a hidden copy of the most this board can show, so
    /// their room is the widest the points will be. See the top row.
    private var pointsSlot: some View {
        ZStack(alignment: .trailing) {
            pointsLine(widestPoints)
                .hidden()
                .accessibilityHidden(true)
            pointsText
        }
    }

    private var rankText: some View {
        rankLine(label)
            // The peach's colour as text is `crownDeep`: `crown` is a
            // fill, 1.89:1 on the page (`LightContrastTests`).
            .foregroundStyle(completed ? Cute.crownDeep : Cute.ink)
            // A heading for the rotor, so a swipe by headings lands on where
            // the board stands (vault, `reports/2026-11-25 Accessibility
            // Labels.md`, fix 15). On the name only, before the overlay, so
            // the way back beside it stays a button. `RotorHeadings`.
            .accessibilityAddTraits(.isHeader)
            .probingWordBreaks("rank", words: label.split(separator: " ").map(String.init)) {
                Text($0).font(CuteFont.display(18, relativeTo: .headline))
            }
            // In the margin before the name, on its first line: an
            // overlay, so the name keeps its width. See `backButton`.
            .overlay(alignment: Alignment(horizontal: .leading, vertical: .firstTextBaseline)) {
                if let onHome { backButton(onHome).offset(x: -(chevronWidth + chevronGap)) }
            }
    }

    /// The points total, with the calendar riding it.
    private var pointsText: some View {
        Text(counted(standing.score, "point"))
            .font(CuteFont.body(15, weight: "Bold", relativeTo: .subheadline))
            .foregroundStyle(Cute.ink)
            .monospacedDigit()
            .accessibilityIdentifier("MeterPoints")
            .probingWordBreaks("points", words: counted(standing.score, "point")
                .split(separator: " ").map(String.init)) {
                Text($0).font(CuteFont.body(15, weight: "Bold", relativeTo: .subheadline))
                    .monospacedDigit()
            }
            // **Overlaid on the points total, not on the row.**
            //
            // Anchoring to the row centres the glyph on the row, and the
            // row is not what it should line up with: the HStack aligns
            // its two texts on their first baseline, so an 18pt rank
            // label and a 15pt points total have different centres, and
            // the row's centre is neither. That left the glyph 1.25pt
            // off at default and 1.75pt at XXXL after it was moved off
            // the meter's corner, where it had been 9.25pt off.
            //
            // Overlaid on the points total itself, the vertical answer
            // is exact at every text size by construction. The offset
            // then puts it back where it was horizontally: the box's
            // trailing edge lands on the column edge, inside the width
            // the row reserves above.
            .overlay(alignment: .trailing) {
                if let onOpenArchive { archiveButton(onOpenArchive).offset(x: glyphReserve) }
            }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            // A baseline-aligned row, rank on the left and the bold total on the
            // right, spaced apart.
            //
            // **Each on its own line where the two can't share one.** In one
            // row at the largest sizes, the two split the width and each could
            // be left narrower than a word: "First Spro" over "ut", and "point"
            // over "s", on an SE at AX5 (24 November 2026). Stacked, each has
            // the whole width, and a line breaks only at a space. Where the row
            // fits, it's the row, as it always was. `WholeWordsAtEverySize`
            // holds both.
            //
            // **Chosen by the widest it can be at any rank, and as tall as the
            // tallest.** The name changes mid-game and the points grow with
            // every find. Chosen by today's, reaching Sweet moved the board up
            // 44 points at AX3 on an SE, where "Sweet" and its points share a
            // line and "Ripening" and its points don't, and reaching the top
            // rank moved it down by up to 91 points on an iPhone 16, where
            // "Perfectly Peachy" takes a second line (4 December 2026). A board
            // that jumps as a find takes a player up a rank can put their next
            // tap on the wrong tile. So the row is chosen by the longest of
            // the six names beside the most points this board can show, and
            // stacked, the name's room is the tallest name's: when the rank
            // changes, nothing below moves, and the board stays fixed or
            // scrolling as it was. `RankChangeHoldsTheBoard` holds it.
            //
            // **Not the crown's name.** "Peachy Keen Supreme" comes with the
            // find that fills the basket, and that find opens the completion
            // card over the board, so the board can move under the card
            // without costing a tap. Holding its room at every rank cost the
            // board 25 to 62 points of height, where the crown's name is
            // longer than any rank's (an SE and an iPhone 16, 4 December).
            // `RankChangeHoldsTheBoard` holds the exception too: the board
            // moves only while the card is open, and is settled when it
            // closes.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline) {
                    rankSlot(stacked: false)
                    Spacer(minLength: 8)
                    pointsSlot
                }
                VStack(alignment: .leading, spacing: 2) {
                    rankSlot(stacked: true)
                    // Trailing, so the calendar keeps its corner.
                    pointsSlot
                        .frame(maxWidth: .infinity, alignment: .trailing)
                }
            }
            // Width reserved for the calendar, which is drawn as an overlay
            // rather than as a third item in this row. See `archiveButton` for why.
            .padding(.trailing, glyphReserve)
            // The glyph rides the points total inside this row; see there.

            track

            // A fixed single-line height, reserved.
            //
            // This row wrapped to two lines at the top rank and pushed the whole
            // layout down, mid-play, as the score changed. Shortening the copy
            // fixes today's string; reserving the height fixes the class, so no
            // future wording can shift the board underneath someone's thumb.
            //
            // **Except on a past board at the accessibility sizes, where it may
            // take a second line.** One line there, even at the 0.6 floor, cut
            // the way back to "Back to to…" on the SE and "Back to tod…" on the
            // 17 Pro (25 November 2026), and a control's name that ends in "…"
            // is one a player has to guess. The reserve was for the fixed
            // layout, and the row takes its second line only where one line
            // won't hold it, at sizes where the board scrolls already: on the
            // SE at every accessibility size, and on the iPhone 16 and 17 Pro
            // from AX XL (3 December 2026). At AX M and AX L those two keep
            // the fixed layout, with this row on one line as before. Below the
            // accessibility sizes it's the one line `LayoutBudget` prices,
            // unchanged. `WholeTextAtTheLargestSize` holds it whole.
            captionRow(nextInRow: !nextOnItsOwnLine)

            // **The next rank on a line of its own, on today's board at the
            // accessibility sizes, as tall as its longest line.** In the row
            // with the percentage and the streak it was cut from AX3 up on the
            // SE and the iPhone 16: "Next: Sweet at 6…" and "Next: Perfectly
            // P…" (4 December 2026). Here it has the whole width and two lines,
            // and its room is the longest line's at every rank, so a find that
            // takes the rank up doesn't move the board: on its own, "Next:
            // Sweet at 60%" took one line where "Next: Perfectly Peachy at
            // 80%" took two, and reaching Sweet moved everything under it 40
            // to 52 points. Below the accessibility sizes it stays in the row.
            if nextOnItsOwnLine {
                nextOwnLine
            }
        }
        // The button is lifted out of the combined element, or it becomes a
        // fragment of one long label with no way to activate it. `MessageLine`
        // and the rack both record the same trap: a container that combines its
        // children swallows anything tappable inside it.
        .accessibilityElement(children: .contain)
    }

    /// The caption row: the percentage, the next rank and the streak, or on a
    /// past board the percentage, the date and the way back.
    private func captionRow(nextInRow: Bool) -> some View {
        HStack(spacing: 8) {
            // Where the row may take a second line, the percentage holds the
            // room of its widest, so the row can't take that line mid-game as
            // the percentage grows.
            ZStack(alignment: .leading) {
                if captionGrows {
                    Text("100%").hidden().accessibilityHidden(true)
                }
                Text("\(percent)%")
            }
            .monospacedDigit()
            Group {
                if archiveDate != nil {
                    // Yields. Three tenants do not fit one reserved
                    // line at XXXL, and this is the one the bar
                    // directly above already says.
                    EmptyView()
                } else if nextInRow {
                    Text(nextText)
                } else {
                    // On its own line, under this row.
                    EmptyView()
                }
            }
            Spacer(minLength: 4)
            if let archiveDate {
                // The date and the way back live in the caption's own row.
                //
                // **A row of their own was built first, then measured out of
                // existence.** `LayoutBudget.testArchiveSweep` priced it at
                // 24.5, 27.5 and 22.5 points on an iPhone SE 3, taking the
                // list from 150.00 to 125.50 at L and from 86.50 at XXXL
                // into the scrolling fallback. XXXL has about sixteen points
                // of slack and one line of text at that size already costs
                // sixteen, so a second text row does not fit on that phone
                // at all: the shape asked for does not exist there.
                //
                // This row is reserved height already paid for, and on an
                // archive board its other two tenants are idle: a streak has
                // nothing to do with a past board, and the next rank is
                // legible from the bar directly above. So the date and the
                // way back take space rather than adding it, and the fixed
                // layout keeps every size it had.
                let date = archiveDate.formatted(.dateTime.weekday(.abbreviated)
                    .day().month(.abbreviated))
                Text(date)
                    .accessibilityIdentifier("ArchiveDateRow")
                    .probingWholeText("date", date, floor: 0.6) { captionText($0) }
                Spacer(minLength: 6)
                Button(action: onReturnToToday) {
                    Text(Vocabulary.backToToday)
                        .foregroundStyle(Cute.accentDeep)
                        .probingWholeText("today", Vocabulary.backToToday, floor: 0.6) {
                            captionText($0)
                        }
                }
                .buttonStyle(.plain)
                .voiceControlNames(Vocabulary.backToToday)
            } else if streak > 0 {
                streakLabel(streak)
            }
        }
        .lineLimit(captionGrows ? 2 : 1)
        .minimumScaleFactor(0.6)
        // Fixed below the accessibility sizes, at least that tall at them.
        .frame(height: captionGrows ? nil : captionHeight)
        .frame(minHeight: captionGrows ? captionHeight : nil)
        .font(CuteFont.body(12, relativeTo: .caption))
        .foregroundStyle(Cute.inkFaint)
    }

    /// The streak, as a flame and the days.
    private func streakLabel(_ days: Int) -> some View {
        // A flame and a number said nothing about what it counted.
        // The word is short enough to just print.
        HStack(spacing: 3) {
            // Seen, not said: VoiceOver read it as "Flame, image",
            // a stop of its own before the days.
            Image(systemName: "flame.fill")
                .accessibilityHidden(true)
            Text(counted(days, "day"))
                .monospacedDigit()
        }
        // As the title's streak: text, so `crownDeep`, not the fill.
        .foregroundStyle(Cute.crownDeep)
    }

    /// The next rank on its own line, drawn over a hidden copy of every line
    /// it can show: two lines and the 0.6 floor, at the height of its longest
    /// line whatever the rank.
    private var nextOwnLine: some View {
        ZStack(alignment: .topLeading) {
            ForEach(Self.nextLines, id: \.self) { line in
                Text(line)
                    .hidden()
                    .accessibilityHidden(true)
            }
            Text(nextText)
                .probingWholeText("next", nextText, floor: 0.6) { captionText($0) }
                .accessibilityIdentifier("NextRankLine")
        }
        .lineLimit(2)
        .minimumScaleFactor(0.6)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxWidth: .infinity, alignment: .leading)
        .font(CuteFont.body(12, relativeTo: .caption))
        .foregroundStyle(Cute.inkFaint)
    }

    /// Width held back on the top row so the overlay has somewhere to sit.
    ///
    /// Slightly under the target, because the row already ends in a gutter and
    /// the glyph is centred in its 44pt box: reserving the full 44 would leave a
    /// visible gap between the points total and the icon.
    @ScaledMetric(relativeTo: .subheadline) private var glyphReserve: CGFloat = 34

    /// The way in to the archive, in the top row's trailing slot.
    ///
    /// **It is the calendar again, as it was before the title screen.** #93 put
    /// the way back to the title in this slot, a peach, because the slot was
    /// free at every size; Antoine's note on that build was that a peach at the
    /// top right is not read as "back", and that top right is not where iOS
    /// puts the way back. So the way back is the chevron at the top left
    /// (`backButton`), and the calendar has its slot, its reserve and its box
    /// again, one tap from the board.
    ///
    /// **It rides this row rather than sitting in a toolbar, and that was
    /// measured rather than preferred.** On an iPhone SE 3 at XXXL the fixed
    /// layout has about sixteen points of slack before it falls back to
    /// scrolling, and the smallest real tap target is forty-four; nothing that
    /// could hold one fits in a row of its own. A third item in an `HStack` that
    /// already exists costs **zero vertical points** and turns the question into
    /// width on a 375pt screen, which the `ViewThatFits` budget never sees.
    ///
    /// The trade is the rank label's width, and this row already competes: see
    /// `Vocabulary.ladderPeak`, which was shortened after being measured against
    /// the caption at accessibility sizes rather than guessed at.
    ///
    /// **"Costs zero vertical points" is a claim about the design and was not
    /// true of the first implementation, which is why it was measured.** A 44pt
    /// button placed as a third item in the top row sets that row's height to
    /// 44, where the text alone was about 26. Measured on an iPhone SE 3 that
    /// cost the found list 21pt at L and 13pt at XXXL, taking the XXXL cell from
    /// 86.50 to 73.50 against a floor near 70: it still fitted, with about three
    /// points to spare, on the cell the source already calls one small
    /// regression away from falling back.
    ///
    /// Drawn as an overlay instead, and the overlay adds no height wherever it
    /// is anchored, which is the property worth keeping.
    ///
    /// **It hangs off the points total, not off the meter's corner, and that
    /// moved once.** Anchored to the corner, a 44pt box centres its glyph 22pt
    /// down from the meter's top, where the row's text centres near 13: the
    /// glyph sat 9.25pt below the points label and its box lay across the track.
    /// Anchoring to the row got that to 1.25pt and no further, because the row
    /// baseline-aligns an 18pt rank label with a 15pt points total and the row's
    /// centre is neither of theirs. On the label itself it is exact at every
    /// text size by construction, measured at +0.25pt at L and at XXXL.
    ///
    /// The row still reserves the width, so nothing is drawn over the points
    /// total. Measured off a screenshot on an iPhone SE 3, the drawn glyph
    /// clears the track by 9.00pt at L and 10.50pt at XXXL, and clears the
    /// points total by 6.00pt and 14.00pt. The 44pt hit box does lie across the
    /// track, which is not interactive and is the whole point of the overlay.
    private func archiveButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: "calendar")
                .font(CuteFont.body(15, weight: "SemiBold", relativeTo: .subheadline))
                .foregroundStyle(Cute.accentDeep)
                // The drawn mark, identified separately from the 44pt box around
                // it, so a test can ask where the glyph is rather than where the
                // hit area is. The two are allowed to differ and the difference
                // is the whole point of the overlay.
                .accessibilityIdentifier("ArchiveGlyph")
                .frame(width: Cute.minTapTarget, height: Cute.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Vocabulary.archiveTitle)
    }

    /// The space between the chevron and the rank's name, and the chevron's
    /// width, which stops growing at L.
    private let chevronGap: CGFloat = 4
    private let chevronWidth: CGFloat = 11

    /// The way back to the title screen: a back chevron before the rank's name,
    /// where iOS puts the way back, on today's board and on a past one.
    ///
    /// **In the margin, not in the row, because the row has no width to give.**
    /// Measured with the meter's harness at all nine sizes on an iPhone SE and
    /// an iPhone 18 Pro Max, against `main`, on the near-complete board:
    /// - **In the row, before the name,** it took the SE into the scrolling
    ///   layout at XXXL, where the row had 2pt to spare, and cost the largest
    ///   phone 32.33pt of list at AX1 and 47pt at AX3, and its fixed layout at
    ///   AX4.
    /// - **In the row, capped at L,** it still took the SE into scrolling at
    ///   XXXL and cost the largest phone the same at AX1 and AX3.
    /// - **Here,** an overlay on the name that hangs into the board's 18pt
    ///   margin, it costs nothing at any size on either phone, and the name
    ///   keeps its place on the column, over the bar.
    /// `TitleAndTopRowAtEverySize` holds that.
    ///
    /// **Capped at L,** so it always fits the margin: 11pt of glyph, 4 from
    /// the name, about 3 from the screen's edge.
    ///
    /// **So at the accessibility sizes a long press shows it large,** in the
    /// Large Content Viewer: the chevron and its name, as iOS shows a tab bar's
    /// items, which don't grow with the text either. The viewer comes only at
    /// those sizes, which is iOS's rule, not this view's.
    ///
    /// **Its 44pt box starts at the glyph and runs over the name's first
    /// letters,** which take no taps, rather than off the screen's edge. It is
    /// an overlay, so it takes no width either way. The swipe from the left
    /// edge (`EdgeSwipeBack`) does the same as a tap.
    ///
    /// **VoiceOver hears "Back to the title screen", and first:** the meter's
    /// elements are its children, and this one is sorted ahead of the name.
    /// Why not a bare "Back" is `Vocabulary.backToTitle`'s.
    private func backButton(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(Image(systemName: "chevron.backward"))
                .font(.system(.headline).weight(.semibold))
                .foregroundStyle(Cute.accentDeep)
                .dynamicTypeSize(...DynamicTypeSize.large)
                .frame(width: chevronWidth, alignment: .leading)
                .accessibilityIdentifier("BackChevron")
                .frame(width: Cute.minTapTarget, height: Cute.minTapTarget, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Vocabulary.backToTitle)
        .voiceControlNames(Vocabulary.backToTitle)
        .accessibilityShowsLargeContentViewer {
            Label(Vocabulary.backToTitle, systemImage: "chevron.backward")
        }
        .accessibilitySortPriority(1)
        .accessibilityIdentifier("BoardHome")
        .modifier(FocusedWhenAsked(focus: homeFocus))
    }

    /// Segments fill the track: on-page set points, a thin divider where
    /// off-page points follow them, the off-page discovery points, then the
    /// transparent remainder.
    ///
    /// **The two-tone fill is the point of this bar.** Set points render in the
    /// on-page colour and off-page points in the discovery purple, so where the
    /// score came from reads at a glance. Set plus off-page is the score, so the
    /// coloured portion is exactly the fraction reached.
    ///
    /// **The divider is the track showing through** (`MeterFill`). The pink
    /// and the purple are one grey in grayscale, so without it the split was
    /// said by colour alone (vault, `reports/2026-11-25 Accessibility
    /// Labels.md`, fix 12). It's taken from the wider colour, so a first rarer
    /// find keeps its whole width, and it moves with the fill under the same
    /// animation, so with Reduce Motion it moves no more than the fill does.
    private var track: some View {
        GeometryReader { geo in
            let fill = MeterFill(setPoints: standing.setPoints, offPagePoints: standing.offPagePoints,
                                 reachable: standing.reachable, width: geo.size.width)
            HStack(spacing: 0) {
                Rectangle().fill(Cute.accent)
                    .frame(width: fill.pinkEnd)
                Color.clear
                    .frame(width: fill.gap)
                Rectangle().fill(Cute.discovery)
                    .frame(width: fill.end - fill.purpleStart)
                Spacer(minLength: 0)
            }
        }
        // A fixed height, so the GeometryReader above only ever reads width.
        // Deriving a height from one is what broke Dynamic Type in an earlier
        // session: a GeometryReader consumes all offered space rather than
        // reporting an intrinsic size.
        .frame(height: 12)
        // The percentage beside it says what it draws, so VoiceOver skips
        // it: it was an element with no name on every board (vault,
        // `reports/2026-11-25 Accessibility Labels.md`, finding 4).
        .accessibilityHidden(true)
        .accessibilityIdentifier("MeterTrack")
        .motion(Feel.settle, value: standing.score)
        .background(Cute.paperDeep)
        .clipShape(Capsule())
        .overlay(Capsule().stroke(Cute.ink, lineWidth: 1))
    }
}

#if DEBUG
/// `-exposeTopRow 1`: the meter's height, and the height of a copy of it with
/// no way back, laid out at the same width, so a test can hold the way back to
/// costing nothing at every text size.
///
/// **A copy measured in the same layout pass, not a number recorded once.**
/// Heights differ by phone and by text size, so a table would be a second
/// truth to keep current. The copy is the meter as it would be without the back
/// chevron, the calendar's reserve kept as the real one keeps it. It is hidden
/// and drawn behind the real one, so it moves nothing. Opt in, as
/// `-exposeToday` is, so no other test's tree carries a second meter.
struct TopRowProbe: ViewModifier {
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "exposeTopRow") }

    let standing: TierStanding
    let streak: Int
    let archiveDate: Date?
    let widestScore: Int?
    @Binding var real: CGFloat
    @Binding var bare: CGFloat

    func body(content: Content) -> some View {
        if Self.isOn {
            content
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { real = $0 }
                .background(alignment: .top) {
                    TierMeterView(standing: standing, streak: streak, archiveDate: archiveDate,
                                  widestScore: widestScore)
                        .fixedSize(horizontal: false, vertical: true)
                        .hidden()
                        .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { bare = $0 }
                }
        } else {
            content
        }
    }
}
#endif

/// VoiceOver's focus, bound only where a binding is passed.
private struct FocusedWhenAsked: ViewModifier {
    let focus: AccessibilityFocusState<Bool>.Binding?

    @ViewBuilder func body(content: Content) -> some View {
        if let focus { content.accessibilityFocused(focus) } else { content }
    }
}
