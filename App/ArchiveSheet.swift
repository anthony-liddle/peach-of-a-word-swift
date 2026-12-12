import SwiftUI
import PeachEngine

/// The calendar of past boards.
///
/// **Intensity carries achievement, and that is the whole principle.** An empty
/// cell reads as nothing and a solid one reads as done, which is how every
/// calendar anyone has used already works. The first version inverted it: a
/// finished day was an outlined ring and an unplayed day was a filled white
/// square, so the achieved states were visually LIGHTER than the unachieved
/// ones, and seventy transferred days in a row read as one texture rather than
/// as seventy days of achievement.
///
/// The fills are a lightness ramp, measured rather than picked. Each fill is
/// composited over the sheet's paper, then reported in CIE L*, which is the
/// scale that matches how large a step looks, alongside the contrast ratio for
/// the number it carries:
///
///   still on the tree  #FFF4EE  L* 96.9  faint ink  5.52:1
///   started            #FFD9C8  L* 89.4  ink        6.27:1   step  7.5
///   finished           #ECB5C1  L* 78.9  ink        4.68:1   step 10.5
///   basket full        #C42E60  L* 45.0  white      5.38:1   step 33.9
///
/// Those are the colours the app actually renders, sampled from a
/// `simctl io screenshot` PNG rather than computed from the blend. The two
/// differ: the blend is a float and the frame buffer is eight bits a channel,
/// which moves finished by a tenth of a point of L*. Small, and the wrong
/// direction to guess in.
///
/// **L*, not relative luminance, and the difference is not pedantry.** An
/// earlier version of this comment gave the gaps as 0.17, 0.21 and 0.40 and
/// said that was what made the grid survive desaturation. Those were relative
/// luminance, which is linear light: exactly right for the contrast ratios in
/// the right-hand column and wrong for the question the sentence was answering,
/// because a step in linear light is not a step the eye sees as that size. A
/// real number measuring the wrong thing.
///
/// **Why finished sits where it does, so nobody moves it.** A fill has to be
/// L* 77.6 or lighter to carry `Cute.ink` at 4.5:1, and L* 49.9 or darker to
/// carry white. Nothing passes between those two, and that gap is exactly where
/// a mid pink lives. So there is no mid fill available at all: finished sits at
/// 78.9, the darkest pink ink can still carry, one point inside the ceiling.
/// The design this came from asked for "mid pink, white number", which has no
/// solution rather than a difficult one.
///
/// **The weakest greyscale pair is Started against Still on the tree**, 7.5
/// points of L* apart, 246 against 225 in eight-bit grey. Accepted deliberately: for the player this is built for,
/// who finishes nearly every day, Started is the rarest state on the calendar.
/// Hue moves as well, paper to peach to pink to deep pink, but it is
/// reinforcement rather than the signal.
///
/// **The heart is the shape half of the top state**, so a full basket does not
/// rest on fill alone. Not a peach: a bare peach means the source word on both
/// surfaces, and `DayOutcome` records no source-word bit, so a peach here would
/// claim a fact that is not stored. The heart already means "in the basket" in
/// the key, and a full basket is every basket word found, so it is the mark that
/// already means the thing being marked. It also survives 8pt, where `PeachMark`
/// drops its face because it turns to mud.
///
/// **A peach does mark a day now, for the fact a peach means (23 October
/// 2026).** Every past day keeps its found words since the prune went, so
/// whether the day's own word is among them is stored after all, in the words
/// rather than in `DayOutcome`, which still has no such bit. So the heart stays
/// the full basket's, and a day you found the peach of a word on carries the
/// source word's own mark in its corner (`ArchiveCellFace`), read by the rule
/// a board is restored by (`daysWithTheirWordFound`).
///
/// **One month at a time, decided 2026-09-10.** A grid rather than a list, and a
/// page rather than a scroll of every month: a month is at most 42 cells, so it
/// is built eagerly and costs the same on the day the archive holds three years
/// as on the day it holds seventy-nine.
struct ArchiveSheet: View {
    /// The width the sheet is laid out in, passed in rather than read from a
    /// `GeometryReader` around the whole body.
    ///
    /// **A `GeometryReader` root has no ideal height: it takes whatever it is
    /// offered.** That is invisible while the sheet is `.large` and fatal when
    /// the sheet has to be sized to its content, because measuring the view
    /// then just hands back the number that was proposed. With the width given,
    /// the body is a plain `VStack` whose height is its content's.
    let width: CGFloat

    let days: [ArchiveDay]
    let canPlay: Bool
    let onPick: (Int) -> Void
    let onClose: () -> Void
    /// The way out's words. "Back to the basket" from the board, and "Close"
    /// from the title, which has no basket to go back to, as Settings and How
    /// to play say there.
    let closeTitle: String

    /// The months, grouped once.
    ///
    /// Stored rather than computed, because a computed property regroups every
    /// day in history on every body evaluation, including every page change.
    /// The sheet draws one month and should do work proportional to one month.
    let months: [[ArchiveDay]]

    /// Which month is on screen.
    ///
    /// **Held here, and set before the first layout, deliberately.** Four
    /// attempts at landing a continuous scroll on today failed because the
    /// position was the framework's to decide and the answer depended on when it
    /// decided it. A page index is ours and it is correct before anything is
    /// drawn.
    ///
    /// The scroll inside the month is still the framework's, and at
    /// accessibility sizes it still runs: a month is about 300pt against
    /// viewports of 173.3, 92.0 and 41.5pt, and a probe that delayed it
    /// measured today moving 40.3pt after the cell appeared. What changed is
    /// that it now aims at a fixed row in a month whose height is known from
    /// the start, rather than at a lazy stack's estimate that settled 873pt
    /// wrong while it was being aimed at. The target stopped moving, which is
    /// not the same as there being no target. `2026-09-10 What Eager Layout
    /// Really Costs.md` has what the alternatives cost.
    @State private var monthIndex: Int

    /// Which way the last step went, so the slide goes that way too.
    @State private var advancing = true

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The chevron glyph, scaled with the month name it sits beside.
    ///
    /// **A fixed 15pt mark next to a title several times its size is the one
    /// thing on the sheet a low vision reader is hunting for and the one thing
    /// that did not grow.** The 44pt target was always there and was never the
    /// problem: the target is what the finger needs and the glyph is what the
    /// eye needs, and they are different measurements. Relative to `.caption`,
    /// which is the month name's own style, so the two keep their proportions
    /// at every size.
    @ScaledMetric(relativeTo: .caption) private var chevron: CGFloat = 15

    /// A target that is still 44pt of glass after the card scales it.
    ///
    /// **The minimum is about the finger, and the finger touches glass, not
    /// layout.** The card scales what is laid out inside it, so a control given
    /// exactly `Cute.minTapTarget` arrives smaller: 42.2pt on a 390pt phone.
    /// Dividing by the scale puts it back, and dividing rather than rounding to
    /// a number that happened to work means it stays right if the measured
    /// scale is ever revised. See `cardScale` for the measurements.
    ///
    /// The grid does not use this. Cells are sized by dividing the width seven
    /// ways, and where that leaves them too small after the card the answer is
    /// to drop the card, which is `cardKeepsTheTapTarget`. This is for the two
    /// controls that are not cells: the month chevrons and the way out.
    static var cardSafeTapTarget: CGFloat { Cute.minTapTarget / cardScale }

    init(width: CGFloat, days: [ArchiveDay], canPlay: Bool,
         closeTitle: String = Vocabulary.revealClose,
         onPick: @escaping (Int) -> Void, onClose: @escaping () -> Void) {
        self.width = width
        self.days = days
        self.canPlay = canPlay
        self.closeTitle = closeTitle
        self.onPick = onPick
        self.onClose = onClose
        let grouped = Self.group(days)
        self.months = grouped
        _monthIndex = State(initialValue: Self.openingIndex(in: grouped))
    }

    /// The space between cells. **Fixed, not scaled, and that is deliberate.**
    ///
    /// A scaled gap does not make the grid more legible at large text sizes: the
    /// column count is fixed at seven, so every point the gap grows is a point
    /// taken off the cells. At AX5 on an iPhone SE 3 it took them to 36.5, under
    /// the 44pt tap target, which is the opposite of what scaling it was for.
    private static let gap: CGFloat = 5

    private static let gutter: CGFloat = 18

    #if DEBUG
    /// Extra header height, in points, from `-headerPad`. Zero in every run
    /// that does not ask for it, including every run on a device.
    private var headerPad: Double { UserDefaults.standard.double(forKey: "headerPad") }
    #endif

    var body: some View {
        let cell = Self.cellSize(in: width)
        return VStack(spacing: 0) {
            header
            #if DEBUG
            // `-headerPad 50.4` grows the header, and it is a permanent
            // fixture because it is the only reproducer issue #65 ever had.
            //
            // #65 bisected to the commit that renamed the empty state, which
            // took the key from two wrapped lines to four and cost the scroll
            // view 50.4pt off its top edge. Every other lever moved the whole
            // sheet; this one shrinks the scroll view's container while the
            // content stays the length it was, which is the shape of the bug.
            // Growing the header by the same amount reproduces the shortfall
            // on phones where nothing else did.
            //
            // It grows before the first layout rather than after it, so what
            // it reproduces is a header that is taller, not one that changes
            // height late. Those are different failures and only the first is
            // #65.
            //
            // What it holds now is no longer #65 itself. The landing that
            // #65 described is gone: a month page has nowhere to scroll to
            // and nothing to get wrong. What the grown header still buys is
            // the squeezed container, and on an SE 3 at AX5 it squeezes the
            // grid to 41.5pt, which is shorter than one 44pt cell and
            // shorter than the 50pt ring. Nothing can draw a whole ring in
            // that space, so the guard stops asking for one there and asks
            // for today to be centred instead. Read the fixture as the
            // smallest viewport the sheet is known to survive, not as a bug
            // still in the tree.
            Color.clear.frame(height: CGFloat(headerPad))
            #endif

            monthPage(cell: cell)

            // The key reads after the grid it explains, which is the whole
            // reason it moved: a legend arriving before the thing it
            // explains is one nobody has a use for yet. At accessibility
            // sizes it is inside the grid's scroll instead, so the grid
            // keeps the viewport. See `key(cell:)`.
            if !dynamicTypeSize.isAccessibilitySize {
                key(cell: cell)
                    .padding(.horizontal, Self.gutter)
                    .padding(.top, 14)
            }

            Button(action: onClose) {
                Text(closeTitle)
                    .font(CuteFont.display(16, relativeTo: .headline))
                    // Sized to survive the card, like the chevrons.
                    .frame(maxWidth: .infinity, minHeight: Self.cardSafeTapTarget)
                    // **The shape is the target, and without it the target was
                    // the lettering.** A plain button reports and hits what its
                    // label drew, and the label here is one line of text: 18.86pt
                    // tall on a 390pt phone, inside a band asking for 46.11. The
                    // chevrons already do this, which is why they measured.
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Close from the title; from the board, the way back to the
            // basket, "Basket" as well.
            .voiceControlNames(closeTitle)
            .foregroundStyle(Cute.accentDeep)
            .padding(.horizontal, Self.gutter)
            .padding(.bottom, 8)
        }
        // Flat paper rather than the play screen's gradient. The sheet is a
        // different surface from the board and is allowed to say so. It began as
        // a requirement of the pinned month headings, which needed an opaque
        // band to sit on; those are gone with the scroll, and the flat paper is
        // kept because it was right on its own.
        .background(Cute.paper.ignoresSafeArea())
    }

    /// The cell size: the column, divided seven ways.
    ///
    /// **The width drives at every size, and it used to drive at almost none.**
    /// This read `min(idealCell, available / 7)` with `idealCell` a 30pt
    /// `@ScaledMetric`, added to stop the grid overflowing at accessibility
    /// sizes. It did stop that, and it also won everywhere else: below the
    /// accessibility range the width never binds, so every phone drew a 30pt
    /// cell. Measured on an iPhone SE 3, 30.00 by 30.00 at default against a
    /// 44pt tap target, in a grid 240pt wide inside a 339pt column. A cap
    /// written for one end of the range was being applied across all of it.
    ///
    /// Dividing the column is the rule the cap was standing in for, and it
    /// cannot overflow by construction. Measured after: 44.14 on an SE 3 at
    /// every text size, 46.29 on a 390pt phone.
    ///
    /// The floor stays for the pathological case of a container narrower than
    /// anything Apple ships.
    ///
    /// Accessibility sizes now get a cell of the same size as everywhere else
    /// with a number that does not scale past it, which is a capped grid by
    /// another name. That remains a decision rather than an omission: a real
    /// treatment is a second layout for a case nobody has reported.
    static func cellSize(in width: CGFloat) -> CGFloat {
        let available = width - gutter * 2 - gap * 6
        return max(18, available / 7)
    }

    // MARK: The top

    /// The sheet's own title, and nothing else.
    ///
    /// The key and the weekday row both used to live here, above the scroll of
    /// every month. Neither belongs to the sheet now that the sheet shows one
    /// month: the weekday letters head one month's columns and travel with the
    /// page, and a legend reads after the thing it explains.
    private var header: some View {
        Text(Vocabulary.archiveTitle)
            .font(CuteFont.display(22, relativeTo: .title3))
            .foregroundStyle(Cute.ink)
            // A heading, above the month's (fix 15).
            .accessibilityAddTraits(.isHeader)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, Self.gutter)
            // The grabber sits above this. Without the top padding the title is
            // pressed against it.
            .padding(.top, 26)
            .padding(.bottom, 12)
    }

    /// Weekday letters on their own columns, directly above the grid.
    ///
    /// **The same `gap`, the same `cell` and the same `gutter` as a grid row,
    /// because the letters are only useful sitting on their columns.** The row
    /// is outside the scroll so it does not slide away from the grid it heads,
    /// and outside the page transition so it does not slide sideways with the
    /// month either.
    private func weekdayRow(cell: CGFloat) -> some View {
        HStack(spacing: Self.gap) {
            ForEach(Array(weekdaySymbols.enumerated()), id: \.offset) { _, symbol in
                Text(symbol)
                    .font(CuteFont.body(10, weight: "Bold", relativeTo: .caption2))
                    .foregroundStyle(Cute.inkFaint)
                    .frame(width: cell)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, Self.gutter)
        .accessibilityHidden(true)
    }

    /// The key, as a ramp rather than as a list of annotated examples.
    ///
    /// Four cells left to right with their labels underneath. What this
    /// replaces was a sentence under the calendar explaining nine cells, which
    /// is the tell that the cells were not carrying their own meaning: a scale
    /// reads at a glance.
    ///
    /// **Then the peach, on its own line under the four,** since 24 October
    /// 2026: a day you found the Peach of a Word on wears it over its state,
    /// so it is not a step on the ramp, and it is drawn alone, with no cell
    /// behind it. At accessibility sizes it is the fifth row.
    ///
    /// **It sits below the grid now, which reverses the reason first given for
    /// putting it above.** That reason was that a legend arriving after the
    /// thing it explains has already failed. What was actually failing was a
    /// paragraph of prose, not its position, and above the grid the key pushed
    /// the calendar down the sheet and took the top of it at accessibility
    /// sizes. Every calendar puts its legend under the month. Decided
    /// 2026-09-11 with the page reorder.
    ///
    /// It draws the same faces the grid draws, so the two cannot drift into
    /// meaning different things.
    @ViewBuilder
    private func key(cell: CGFloat) -> some View {
        let size = min(cell, 26)
        if dynamicTypeSize.isAccessibilitySize {
            // **One row per state, because four columns is what broke the
            // words.** Each item took a quarter of the width, about 97pt on a
            // 390pt phone, and at AX5 "Started" does not fit in 97pt. A `Text`
            // only breaks inside a word when the word cannot fit the line at
            // all, so "Star / ted", "Finis / hed" and "Bask / et / full" were
            // the column width being reported, not a wrapping setting. Given
            // the row, the same `Text` wraps between words on its own.
            VStack(alignment: .leading, spacing: 14) {
                keyRow(.noRecord, Vocabulary.markNoRecord, size)
                keyRow(.incomplete, Vocabulary.markIncomplete, size)
                keyRow(.cleared(onTheDay: true, fromStreak: false), Vocabulary.markCleared, size)
                keyRow(.basket(onTheDay: true), Vocabulary.markBasket, size)
                keyRow(Vocabulary.keySourceFound) { peachSwatch(size) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            VStack(spacing: 12) {
                HStack(alignment: .top, spacing: 10) {
                    keyItem(.noRecord, Vocabulary.markNoRecord, size)
                    keyItem(.incomplete, Vocabulary.markIncomplete, size)
                    keyItem(.cleared(onTheDay: true, fromStreak: false), Vocabulary.markCleared, size)
                    keyItem(.basket(onTheDay: true), Vocabulary.markBasket, size)
                }
                // **Under the ramp, not a fifth column on it.** As a fifth
                // column it took a fifth of the width from every state, and at
                // XXXL on the SE "Finished" broke as "Finishe / d", the defect
                // the AX rows exist for (#66).
                keyPeach(size)
            }
        }
    }

    /// The peach's entry below the ramp: its swatch, and its label beside it
    /// on one line, centred under the four.
    private func keyPeach(_ size: CGFloat) -> some View {
        HStack(alignment: .center, spacing: 8) {
            peachSwatch(size)
            Text(Vocabulary.keySourceFound)
                .font(CuteFont.body(10, relativeTo: .caption2))
                .foregroundStyle(Cute.inkFaint)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(Vocabulary.keySourceFound)
        .accessibilityIdentifier("ArchiveKeyItem")
    }

    /// The peach's swatch: the peach alone, at a swatch's size, since a day of
    /// any state can wear it. On a Started square, as first built, it read as
    /// a fifth cell colour, and next to Started itself it looked the same
    /// (Antoine, 24 October 2026).
    private func peachSwatch(_ size: CGFloat) -> some View {
        PeachMark()
            .frame(width: size, height: size)
    }

    /// One state of the key on its own line, swatch first.
    private func keyRow(_ mark: DayMark, _ label: String, _ size: CGFloat) -> some View {
        keyRow(label) { ArchiveCellFace(mark: mark, day: nil, size: size) }
    }

    /// One entry of the key on its own line, swatch first.
    ///
    /// The label takes the rest of the row, so its wrapping is decided by the
    /// sheet's width rather than by a quarter of it.
    private func keyRow<Swatch: View>(_ label: String,
                                      @ViewBuilder swatch: () -> Swatch) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            swatch()
            Text(label)
                .font(CuteFont.body(10, relativeTo: .caption2))
                .foregroundStyle(Cute.inkFaint)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityIdentifier("ArchiveKeyItem")
    }

    private func keyItem(_ mark: DayMark, _ label: String, _ size: CGFloat) -> some View {
        VStack(spacing: 5) {
            ArchiveCellFace(mark: mark, day: nil, size: size)
            Text(label)
                .font(CuteFont.body(10, relativeTo: .caption2))
                .foregroundStyle(Cute.inkFaint)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
        .accessibilityLabel(label)
        .accessibilityIdentifier("ArchiveKeyItem")
    }

    /// Weekday initials in the reader's own order, since the week does not start
    /// on the same day everywhere.
    private var weekdaySymbols: [String] {
        let calendar = Foundation.Calendar.current
        let symbols = calendar.veryShortWeekdaySymbols
        let first = calendar.firstWeekday - 1
        return Array(symbols[first...] + symbols[..<first])
    }

    // MARK: Months

    private static func group(_ days: [ArchiveDay]) -> [[ArchiveDay]] {
        let calendar = Foundation.Calendar.current
        var grouped: [[ArchiveDay]] = []
        for day in days {
            if let last = grouped.last?.last,
               calendar.isDate(last.date, equalTo: day.date, toGranularity: .month) {
                grouped[grouped.count - 1].append(day)
            } else {
                grouped.append([day])
            }
        }
        return grouped
    }

    /// The month the sheet opens on: the current one, which is the last, because
    /// the range now runs to the end of today's month.
    private static func openingIndex(in months: [[ArchiveDay]]) -> Int {
        #if DEBUG
        // `-archiveMonth 2026-07` opens on that month instead.
        //
        // The same argument as `-openArchive`: simctl cannot tap, so a month
        // that can only be reached by a finger can only be reasoned about. This
        // replaces `-archiveTop`, which named an end of a scroll that no longer
        // exists.
        if let wanted = UserDefaults.standard.string(forKey: "archiveMonth"),
           let found = months.firstIndex(where: { monthKey($0) == wanted }) {
            return found
        }
        #endif
        return months.indices.last ?? 0
    }

    /// A month's stable name, for `-archiveMonth` and for view identity.
    private static func monthKey(_ month: [ArchiveDay]) -> String {
        let parts = Foundation.Calendar.current
            .dateComponents([.year, .month], from: month[0].date)
        return String(format: "%04d-%02d", parts.year ?? 0, parts.month ?? 0)
    }

    /// The month on screen, and nothing else.
    ///
    /// **One month is at most 42 cells, so it is built eagerly and costs the
    /// same on every day the archive ever has.** The sheet used to scroll every
    /// month at once, which had to land on today: in a lazy stack that landing
    /// depended on timing and missed in two different ways on the two launch
    /// paths (#65, #67), and making the stack eager fixed the landing at a main
    /// thread stall that grew with every day of history, 599ms at 1080 days.
    /// `2026-09-10 What Eager Layout Really Costs.md` has the measurements.
    ///
    /// A page has no scroll position to resolve, so there is nothing to land on
    /// and nothing to get wrong.
    @ViewBuilder
    private func monthPage(cell: CGFloat) -> some View {
        if let index = safeIndex {
            monthPage(months[index], cell: cell)
        }
    }

    private func monthPage(_ month: [ArchiveDay], cell: CGFloat) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            monthBar(month)
            weekdayRow(cell: cell)
            ScrollViewReader { scroller in
                ScrollView(.vertical) {
                    VStack(alignment: .leading, spacing: 0) {
                        monthGrid(month, cell: cell)
                            .padding(.horizontal, Self.gutter)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        // At accessibility sizes the key is the largest thing
                        // on the sheet, and above the grid it left 173.3pt of
                        // viewport on a 390pt phone and 92.0pt on an SE. Below
                        // the grid and inside the same scroll, the grid gets
                        // the viewport and the key is one scroll away.
                        if dynamicTypeSize.isAccessibilitySize {
                            key(cell: cell)
                                .padding(.horizontal, Self.gutter)
                                .padding(.top, 24)
                        }
                    }
                    // Room for the today ring above the first row; see the
                    // negative padding on the scroll view below.
                    .padding(.top, ArchiveCellFace.ringOutset)
                    .padding(.bottom, 16)
                }
                // The grid alone scrolls, and the month's name does not go with
                // it. At AX5 on a 390pt phone the space under the fixed header
                // measured about 227pt against about 300pt for a six row month,
                // so at those sizes a month does not fit and this is the only
                // way to reach the rest of it. It is one eager month, where the
                // eager probe showed `scrollTo` landing exact.
                .accessibilityIdentifier("ArchiveScroll")
                // No scrolling at all when the month fits, which is every case
                // below the accessibility sizes.
                .scrollBounceBehavior(.basedOnSize)
                // **Six rows of grid, on every month, below the accessibility
                // sizes.** June 2026 draws two rows and August six. Without the
                // reservation a fitted sheet would be a different height on
                // each, and a sheet that resizes as you page through it is
                // worse than one with a little room to spare on a short month.
                //
                // It also makes the height measurable. A `ScrollView` takes the
                // height it is offered, so an unpinned one reports back
                // whatever a measuring pass proposed rather than what it holds.
                // Pinned, the sheet has one finite height that does not depend
                // on how it is asked.
                //
                // At accessibility sizes there is no reservation: the month does
                // not fit whatever is reserved, so the scroll earns its keep and
                // the sheet stays large.
                // A ceiling rather than an exact height, and the difference
                // matters in both directions. Measuring proposes an enormous
                // height and a `ScrollView` takes whatever it is offered, so
                // without the ceiling the measurement reports the proposal. A
                // ceiling also lets the grid give a point or two back if the
                // sheet turns out slightly shorter than it asked for, which
                // scrolls rather than clips.
                .frame(maxHeight: dynamicTypeSize.isAccessibilitySize
                       ? nil : reservedGridHeight(cell: cell))
                // **The ring's room above the first row, taken back from the
                // gap above the grid.** The ring is drawn 3pt outside its cell
                // and the scroll view clips at its own top edge, so a today in
                // the first row lost the top 3pt of its ring. Measured on 1 and
                // 2 November 2026, the first week's days, and never mid-month,
                // which is where the guard had always happened to run. The
                // content now starts 3pt down and the scroll view 3pt up, out
                // of the 10pt gap under the weekday row, so the first row stays
                // where it was and the sheet's height does not move.
                .padding(.top, -ArchiveCellFace.ringOutset)
                // **No bottom content margin for the today ring, and that is a
                // measurement rather than an omission.** The old scroll put
                // today's bottom edge exactly on the viewport's, so the ring,
                // drawn 3pt outside the cell, was clipped on every open and a
                // margin was the fix. Centring today inside its own month never
                // puts the ring against an edge: measured -72.67 and -48.33 on a
                // 390pt phone at AX5, and -21.00 both ways on an SE 3. The one
                // case that clips has 41.5pt of viewport for a 50pt ring, which
                // no margin can help.
                //
                // **That held for the bottom and not the top.** A today in the
                // first row cannot be centred, and below the accessibility sizes
                // the grid does not scroll at all, so its ring met the top edge;
                // those measurements were all taken mid-month. The top margin
                // above is the fix.
                .task {
                    // The current month opens with today in view. Every other
                    // month opens at the top, which is its first week.
                    guard let today = month.first(where: { $0.isToday })?.day else { return }
                    await Task.yield()
                    scroller.scrollTo(today, anchor: .center)
                }
            }
            // **A fresh scroll for each month, and this is not cosmetic.** The
            // scroll view is reused across page changes and keeps its offset, so
            // paging back from a September scrolled to today would open August
            // at September's offset rather than at its first week. Invisible at
            // default size, where nothing scrolls at all.
            .id(Self.monthKey(month))
            .transition(slide)
        }
        .clipped()
        // Swipe is an enhancement on top of the buttons, doing the same thing.
        // Simultaneous rather than exclusive so it takes nothing from the day
        // cells underneath or from the grid's own vertical scrolling, and
        // horizontal dominance so a vertical drag at AX5 still scrolls.
        .simultaneousGesture(
            DragGesture(minimumDistance: 30)
                .onEnded { drag in
                    guard abs(drag.translation.width) > abs(drag.translation.height) else { return }
                    step(drag.translation.width > 0 ? -1 : 1)
                }
        )
    }

    /// The month's name is the page title, with the previous and next buttons
    /// either side of it. The buttons are the primary path and the accessible
    /// one; the swipe only repeats what they do.
    private func monthBar(_ month: [ArchiveDay]) -> some View {
        HStack(spacing: 0) {
            stepButton(-1)
            Text(monthName(month[0].date))
                .font(CuteFont.body(11, weight: "Bold", relativeTo: .caption))
                .tracking(1.4)
                .textCase(.uppercase)
                .foregroundStyle(Cute.inkFaint)
                .lineLimit(1)
                .minimumScaleFactor(0.6)
                .frame(maxWidth: .infinity)
                .accessibilityAddTraits(.isHeader)
                .accessibilityIdentifier("ArchiveMonthTitle")
            stepButton(1)
        }
        .padding(.horizontal, Self.gutter - 10)
    }

    private func stepButton(_ delta: Int) -> some View {
        let target = (safeIndex ?? 0) + delta
        let reachable = months.indices.contains(target)
        // The greater of the target and the glyph with room around it, so it
        // never drops below the minimum and never crops the mark either.
        let tap = max(Self.cardSafeTapTarget, chevron + 12)
        return Button { step(delta) } label: {
            Image(systemName: delta < 0 ? "chevron.left" : "chevron.right")
                .font(.system(size: chevron, weight: .bold))
                .frame(width: tap, height: tap)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(reachable ? Cute.accentDeep : Cute.inkFaint.opacity(0.30))
        .disabled(!reachable)
        .accessibilityIdentifier(delta < 0 ? "ArchivePreviousMonth" : "ArchiveNextMonth")
        .accessibilityLabel(stepLabel(delta, target: target, reachable: reachable))
    }

    /// "Previous month, August 2026", so the button names where it goes.
    private func stepLabel(_ delta: Int, target: Int, reachable: Bool) -> String {
        let which = delta < 0 ? Vocabulary.archivePreviousMonth : Vocabulary.archiveNextMonth
        guard reachable else {
            let none = delta < 0 ? Vocabulary.archiveNoEarlierMonth : Vocabulary.archiveNoLaterMonth
            return "\(which), \(none)"
        }
        return "\(which), \(monthName(months[target][0].date))"
    }

    private func step(_ delta: Int) {
        let target = (safeIndex ?? 0) + delta
        guard months.indices.contains(target) else { return }
        advancing = delta > 0
        if reduceMotion {
            monthIndex = target
        } else {
            withAnimation(.easeInOut(duration: 0.22)) { monthIndex = target }
        }
    }

    /// The month slides the way it was asked to go. With Reduce Motion on it
    /// does not slide at all.
    private var slide: AnyTransition {
        guard !reduceMotion else { return .identity }
        return .asymmetric(
            insertion: .move(edge: advancing ? .trailing : .leading),
            removal: .move(edge: advancing ? .leading : .trailing)
        )
    }

    /// The month on screen, or nil when there is no archive to show.
    ///
    /// **The one place emptiness is decided.** It used to clamp to 0 and call
    /// itself safe, which is still out of range when there are no months, so
    /// `monthPage` trapped on exactly the case `openingIndex` was separately
    /// guarding. An optional makes the two agree by making the question
    /// unavoidable: nothing can index without asking it first.
    ///
    /// Clamped as well, because `days` can change under a sheet that is
    /// already open.
    private var safeIndex: Int? {
        guard let last = months.indices.last else { return nil }
        return min(max(monthIndex, 0), last)
    }

    private func monthGrid(_ month: [ArchiveDay], cell: CGFloat) -> some View {
        // Eager rows of seven. No `Lazy` container anywhere in the sheet: a
        // month is at most 42 cells, and a lazy container's estimate of what it
        // has not built is the whole of issue #65.
        let blanks = leadingBlanks(before: month[0].date)
        var slots: [ArchiveDay?] = Array(repeating: nil, count: blanks) + month.map { $0 }
        // **Six rows on every month, below the accessibility sizes.** June 2026
        // draws two rows and August six. The sheet is sized to its content
        // there, so without the empty rows it would be a different height on
        // every month and would resize as you page through it.
        //
        // Reserved in the content rather than by a frame around the scroll: a
        // frame that only caps the height lets a short month shrink back under
        // it, which is the same problem with an extra step.
        //
        // At accessibility sizes the sheet stays large and the grid scrolls, so
        // empty rows would only be something else to scroll past.
        if !dynamicTypeSize.isAccessibilitySize {
            slots += Array(repeating: nil, count: max(0, 42 - slots.count))
        }
        let rows = stride(from: 0, to: slots.count, by: 7).map {
            Array(slots[$0..<min($0 + 7, slots.count)])
        }
        return VStack(alignment: .leading, spacing: Self.gap) {
            ForEach(Array(rows.enumerated()), id: \.offset) { _, row in
                HStack(spacing: Self.gap) {
                    ForEach(Array(row.enumerated()), id: \.offset) { _, slot in
                        if let day = slot {
                            ArchiveCell(day: day, size: cell, canPlay: canPlay) { onPick(day.day) }
                                // The ForEach id is the column, so the day id
                                // that `scrollTo` resolves has to be restated.
                                .id(day.day)
                        } else {
                            Color.clear.frame(width: cell, height: cell)
                        }
                    }
                }
            }
        }
    }

    /// Six rows of cells, the gaps between them, and the padding underneath.
    ///
    /// Six is the most rows a month can need: 31 days starting on the last day
    /// of the week spans six.
    /// Six rows, the gaps between them, the bottom margin, and the ring's room
    /// above the first row, which the scroll view takes back from the gap above
    /// it, so this grows by the ring and the sheet does not.
    private func reservedGridHeight(cell: CGFloat) -> CGFloat {
        cell * 6 + Self.gap * 5 + 16 + ArchiveCellFace.ringOutset
    }

    private func monthName(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Foundation.Calendar.current
        formatter.setLocalizedDateFormatFromTemplate("MMMM y")
        return formatter.string(from: date)
    }

    private func leadingBlanks(before date: Date) -> Int {
        let calendar = Foundation.Calendar.current
        let weekday = calendar.component(.weekday, from: date)
        return (weekday - calendar.firstWeekday + 7) % 7
    }
}

extension ArchiveSheet {
    /// The height this sheet wants, measured from the sheet itself.
    ///
    /// **Measured rather than derived, and measured before the sheet is
    /// presented.** Deriving it would mean restating every padding, font
    /// metric and line count of the header, the month bar, the key and the way
    /// out, in a second place that has to be kept in step with the first. This
    /// lays out the real view at the real width and asks how tall it came out.
    ///
    /// It is safe to call ahead of presentation because nothing in the result
    /// depends on which month is showing: the grid is pinned to six rows, and
    /// the month name is one line at any length. That is what lets the caller
    /// have the number before the first frame, which is what stops the sheet
    /// resizing in front of the reader.
    ///
    /// Returns nil for an empty archive, which has no month to size to.
    @MainActor
    static func fittedHeight(width: CGFloat, days: [ArchiveDay], canPlay: Bool,
                             closeTitle: String = Vocabulary.revealClose,
                             dynamicTypeSize: DynamicTypeSize) -> CGFloat? {
        guard !days.isEmpty, width > 0 else { return nil }
        let probe = ArchiveSheet(width: width, days: days, canPlay: canPlay,
                                 closeTitle: closeTitle, onPick: { _ in }, onClose: {})
            .environment(\.dynamicTypeSize, dynamicTypeSize)
        let host = UIHostingController(rootView: probe)
        // The measuring host is in no window, and its own safe area is not the
        // sheet's. Left in, it added 40pt to every reading.
        host.safeAreaRegions = []
        let fitted = host.sizeThatFits(
            in: CGSize(width: width, height: .greatestFiniteMagnitude))
        // **The indicator's inset is added only where the sheet sits on the
        // indicator.** A `.height` detent measures the sheet, and a sheet that
        // reaches the screen's bottom edge is handed the detent minus that
        // inset: without the addition its content is squeezed by 34pt and an
        // unpainted band appears under the way out, sampled at 240,229,225
        // against the paper's 255,244,238. A floating card does not reach the
        // bottom edge, so adding it there only buys empty paper inside the
        // card: measured on a 390pt phone, 89.3pt under the way out against
        // 30.3pt above the title, and 56.7pt once this stopped being added.
        return floatsAsACard ? fitted.height : fitted.height + bottomSafeArea
    }

    /// Whether a sheet at a custom detent floats clear of the screen's edges.
    ///
    /// **Measured, not assumed.** From iOS 26 such a sheet is a card inset from
    /// every edge: on a 390pt phone it spans 8.0..381.7pt of a 390pt screen and
    /// stops 8.0pt above the bottom. On iOS 17.5 there is no card and no
    /// scaling, on the same phones. That is the same split `cardScale` records,
    /// seen from the other side.
    static var floatsAsACard: Bool {
        if #available(iOS 26, *) { return true }
        return false
    }

    /// **What the system scales a fitted card down by, measured.**
    ///
    /// A sheet at a custom detent is not drawn at the size it is laid out.
    /// From iOS 26 it is presented as a floating card and scaled, so a 44pt tap
    /// target laid out inside it does not arrive as 44pt of glass. Measured at
    /// default size, reading a day cell out of the running app:
    ///
    /// | Device | Screen | iOS | Cell laid out | On the glass | Ratio |
    /// |---|---|---|---|---|---|
    /// | iPhone 16 | 393x852 | 26.4 | 46.71 | 44.77 | 0.9584 |
    /// | iPhone 13 | 390x844 | 26.4 | 46.29 | 44.43 | 0.9599 |
    /// | iPhone 13 mini | 375x812 | 26.4 | 44.14 | 42.12 | 0.9542 |
    /// | iPhone SE 3 | 375x667 | 26.4 | 44.14 | 42.12 | 0.9542 |
    /// | iPhone 13 mini | 375x812 | 17.5 | 44.14 | 44.00 | no card |
    /// | iPhone SE 3 | 375x667 | 17.5 | 44.14 | 44.00 | no card |
    ///
    /// **It is the OS, not the home indicator.** An earlier reading of one
    /// phone put the scale at 810/844 and called it the indicator's inset. The
    /// SE 3 has no indicator and is scaled by the same amount as the 13 mini,
    /// which has one. The same SE 3 on iOS 17.5 is not scaled at all.
    ///
    /// **The ratio is not a function of width, and the iPhone 16 is what showed
    /// that.** A ratio rising with width was the reading from two widths. A
    /// third, 393pt, comes back at 0.9584, which is below the 390pt phone rather
    /// than above it, so width alone does not order these.
    ///
    /// An inset of about 8pt a side accounts for the two wider phones:
    /// `(W - 16) / W` is 0.9593 and 0.9590 against 0.9584 and 0.9599 measured,
    /// and the card on the 390pt phone was separately seen to span 8.0 to 381.7
    /// of 390. It does not account for 375, where it predicts 0.9573 against
    /// 0.9542 measured, a third of a point on the cell. So the mechanism is
    /// close to a fixed inset and is not exactly one, and no model here is
    /// trusted to extrapolate.
    ///
    /// 0.9542 is the smallest of the measured scales, from both 375pt phones.
    /// Taking the smallest is the safe direction: it can only refuse the card
    /// to a phone that would have survived it, never hand it to one that will
    /// not. It also gives one answer on every OS, so a phone that is not scaled
    /// today is judged as though it were. It is a floor, not a curve, and the
    /// third width did not move it.
    static let cardScale: CGFloat = 0.9542

    /// Whether the fitted card leaves a day cell big enough to tap.
    ///
    /// The card is worth having only where it does not cost the grid its tap
    /// target. Where it would, the sheet is presented at `.large`, which is not
    /// scaled. Decided from the cell and the scale rather than from a list of
    /// phones, so a screen nobody has tried is judged by the same arithmetic.
    static func cardKeepsTheTapTarget(width: CGFloat) -> Bool {
        cellSize(in: width) * cardScale >= Cute.minTapTarget
    }

    /// The width of the window the sheet will cover.
    ///
    /// A fallback for the moment before any geometry has been read. The archive
    /// can be asked for in the same turn the app appears, and a width of zero
    /// makes `cardKeepsTheTapTarget` compute an 18pt cell and refuse the card
    /// on every phone.
    static var windowWidth: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .bounds.width ?? 0
    }

    /// The home indicator's inset, from the window the sheet will cover.
    private static var bottomSafeArea: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first { $0.isKeyWindow }?
            .safeAreaInsets.bottom ?? 0
    }
}

/// One day, ready to draw.
struct ArchiveDay: Equatable {
    let day: Int
    let date: Date
    let mark: DayMark
    let isToday: Bool
    /// Whether that day's words include its own, the peach of a word.
    var foundItsWord = false

    /// What the day says after its date, spoken: its state, whether it was
    /// caught up later or kept by the streak, its own word, and "today".
    ///
    /// **One list for Past days and the title's week,** so the same day can't
    /// be told two ways. The week used to leave out "caught up later" and "kept
    /// by your streak", which Past days says of the same day.
    var said: [String] {
        var parts: [String] = []
        switch mark {
        case .notYet: parts.append(Vocabulary.markNotYet)
        case .noRecord: parts.append(Vocabulary.markNoRecord)
        case .incomplete: parts.append(Vocabulary.markIncomplete)
        case .cleared(let onTheDay, let fromStreak):
            parts.append(Vocabulary.markCleared)
            if !onTheDay { parts.append(Vocabulary.markCaughtUpLater) }
            if fromStreak { parts.append(Vocabulary.markFromStreak) }
        case .basket(let onTheDay):
            parts.append(Vocabulary.markBasket)
            if !onTheDay { parts.append(Vocabulary.markCaughtUpLater) }
        }
        if foundItsWord { parts.append(Vocabulary.markSourceFound) }
        if isToday { parts.append(Vocabulary.markToday) }
        return parts
    }
}

// MARK: - The cell

/// The drawing, with no behaviour, so the key and the grid share one face.
struct ArchiveCellFace: View {
    /// How far the today ring is drawn beyond the cell.
    ///
    /// Shared with the scroll view, which has to leave this much room at the
    /// bottom edge, and with the test that checks it does. Three copies of one
    /// number is how the ring got clipped in the first place.
    static let ringOutset: CGFloat = 3

    let mark: DayMark
    /// The day of the month, or nil in the key, where a number would be a date
    /// that does not exist.
    let day: Int?
    let size: CGFloat
    /// Whether the day's words include its own, the peach of a word.
    var foundItsWord = false
    /// What that day's peach wears, by the board's own date.
    var costume: Costume? = nil

    var body: some View {
        let radius = size * 0.3
        ZStack {
            RoundedRectangle(cornerRadius: radius)
                .fill(fill)
                .overlay {
                    if case .noRecord = mark {
                        RoundedRectangle(cornerRadius: radius)
                            .strokeBorder(Cute.rule, lineWidth: 1)
                    }
                }

            if let day {
                VStack(spacing: 0) {
                    Text("\(day)")
                        // **Fixed, not scaled, and this is the one place in the
                        // app where that is right.** The cell is capped so the
                        // grid fits the width, and a number that keeps growing
                        // after its box has stopped does not get bigger, it gets
                        // replaced by an ellipsis: at AX5 every date in the grid
                        // rendered as three dots. Once the container stops
                        // scaling, its contents have to stop with it.
                        .font(.custom("Nunito-SemiBold", fixedSize: numberPoints))
                        .monospacedDigit()
                        .lineLimit(1)
                        .minimumScaleFactor(0.5)
                        .foregroundStyle(numberColor)
                    if showsHeart {
                        Image(systemName: "heart.fill")
                            .font(.system(size: max(5, size * 0.19)))
                            .foregroundStyle(Cute.paperDeep)
                    }
                }
            } else if showsHeart {
                Image(systemName: "heart.fill")
                    .font(.system(size: max(6, size * 0.3)))
                    .foregroundStyle(Cute.paperDeep)
            }

            // **A day caught up after the day carries no mark, deliberately.**
            //
            // There was a corner dot here, and a dashed border before that. Both
            // are gone for the same reason: when she played is provenance, not
            // achievement. That is the argument that keeps any mark off
            // transferred days, and this is the same fact wearing a different
            // hat. The game was built by taking the clock out of it, so the grid
            // does not grade her on timeliness either.
            //
            // Nothing was lost from storage. The outcome still records `on`, and
            // the spoken label still says "caught up later", which is where that
            // fact belongs: available to anyone who asks a day about itself,
            // absent from a glance across seventy of them.
            //
            // If this looks like a missing feature, it is a removed one.
        }
        .frame(width: size, height: size)
        // The peach of a word, found that day: the source word's own mark, as
        // a badge in the cell's lower corner, beside the heart and clear of
        // the number. An overlay, so the cell is the same size with it or
        // without.
        //
        // **Inside the cell, big enough to be a peach, and with its face.**
        // At 0.3 of the cell and set over its top edge it read as an orange
        // dot at L, even on the Pro Max (Antoine, 24 October 2026). Measured on
        // the SE at L, larger alone did not fix it: at 0.38 and 0.44 without
        // the face it was a bigger orange ball, and from about 18pt the face is
        // what says it is the game's peach. The top corner, where it was, met
        // the number at any size that read; the lower one clears the number
        // and the heart.
        .overlay(alignment: .bottomTrailing) {
            if foundItsWord {
                PeachMark(showsFace: true, costume: costume)
                    .frame(width: peachSize, height: peachSize)
                    // The drawing's body stops short of its frame, by 16% at
                    // the right and 10% at the bottom, so the frame overhangs
                    // by that much and the peach itself sits in the corner.
                    .offset(x: peachSize * 0.16, y: peachSize * 0.1)
                    .padding(peachInset)
            }
        }
    }

    /// The badge's share of the cell.
    private var peachSize: CGFloat { size * 0.44 }

    /// How far the peach's body is held off the cell's two edges, so it stays
    /// inside the rounded corner. The body is near enough a circle of 0.35 of
    /// its frame, and a circle touching both edges pokes out past a corner of
    /// a larger radius, as the Pro Max showed. Held off each edge by
    /// (1 - 1/√2) of the difference, it touches the corner's curve instead.
    private var peachInset: CGFloat {
        let corner = size * 0.3
        let body = peachSize * 0.35
        return max(0, (1 - 1 / 2.squareRoot()) * (corner - body))
    }

    private var numberPoints: CGFloat { max(8, size * 0.38) }

    private var fill: Color {
        switch mark {
        case .notYet, .noRecord: .clear
        case .incomplete: Cute.paperEdge
        case .cleared: Cute.finishedDay
        case .basket: Cute.accent
        }
    }

    private var numberColor: Color {
        switch mark {
        case .notYet: Cute.inkFaint.opacity(0.35)
        case .noRecord: Cute.inkFaint
        case .incomplete, .cleared: Cute.ink
        case .basket: Cute.paperDeep
        }
    }

    private var showsHeart: Bool {
        if case .basket = mark { return true }
        return false
    }

}

/// One cell, and whether it can be opened.
private struct ArchiveCell: View {
    let day: ArchiveDay
    let size: CGFloat
    let canPlay: Bool
    let action: () -> Void

    private var isPlayable: Bool {
        // The seventh state. `dailySourceWord` will compute any day including
        // next year, so a future cell is inert here as well as refused in the
        // model: two refusals, because handing out tomorrow's board is the one
        // mistake the archive cannot take back.
        day.mark != .notYet && canPlay
    }

    var body: some View {
        Button(action: action) {
            ArchiveCellFace(
                mark: day.mark,
                day: number,
                size: size,
                foundItsWord: day.foundItsWord,
                costume: boardCostume(storageDay: day.day)
            )
            .overlay {
                // Today, ringed outside its own fill, so the ring says "here"
                // without overwriting what the day achieved.
                if day.isToday {
                    RoundedRectangle(cornerRadius: size * 0.3 + ArchiveCellFace.ringOutset)
                        .strokeBorder(Cute.ink, lineWidth: 1.5)
                        .padding(-ArchiveCellFace.ringOutset)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!isPlayable)
        // Identified, never matched on its date: the archive's dates move every
        // morning and `LayoutBudget` records what a date-dependent query costs.
        .accessibilityIdentifier(day.isToday ? "ArchiveTodayCell" : "ArchiveDayCell")
        .spokenName(label, shown: "\(number)")
        .accessibilityAddTraits(isPlayable ? [.isButton] : [])
        // The day's number is fixed to the cell and doesn't grow with the
        // text, so at the accessibility sizes a long press shows the date
        // large, as VoiceOver says it (vault, `reports/2026-11-25
        // Accessibility Labels.md`, fix 11). `LargeContentOnTheDays`.
        .accessibilityShowsLargeContentViewer { Text(dateText) }
    }

    /// The day of the month, as the cell prints it.
    private var number: Int {
        Foundation.Calendar.current.component(.day, from: day.date)
    }

    private var label: String {
        ([dateText] + day.said).joined(separator: ", ")
    }

    private var dateText: String {
        let formatter = DateFormatter()
        formatter.calendar = Foundation.Calendar.current
        formatter.setLocalizedDateFormatFromTemplate("MMMM d")
        return formatter.string(from: day.date)
    }
}
