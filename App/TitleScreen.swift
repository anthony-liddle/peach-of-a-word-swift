import PeachEngine
import SwiftUI

/// What the title screen can ask of the board.
struct TitleActions {
    /// Today's board, from Play or Continue.
    let play: () -> Void
    /// The calendar of past days.
    let pastDays: () -> Void
    /// A day from the week, by storage day index, today among them.
    let openDay: (Int) -> Void
    /// A past day, chosen for the player.
    let randomDay: () -> Void
    /// How to play, from the link: it ends with Close.
    let howToPlay: () -> Void
    /// The settings sheet.
    let settings: () -> Void
    /// Peach rush: a run to start, the run waiting, or today's result.
    let run: () -> Void
}

/// The title screen: the peach and the name, then today and the last seven
/// days, then Play.
///
/// **It replaces the splash rather than sitting over it.** It draws at once,
/// because nothing above Play needs the word lists: the date, the streak, the
/// week and whether today has started all come from the store. Play waits for
/// the board, disabled and saying so in the splash's own words, and the line
/// under it is reserved, so nothing moves when the board arrives.
///
/// Built from the design pass's direction C (`reports/2026-10-21 A Title
/// Screen And Settings.md`), with A's "Pick the peaches" under the name.
struct TitleScreen: View {
    let model: GameModel
    let actions: TitleActions

    @State private var arrived = false
    /// The stage drawn, which follows `model.todaysStage` so a change can be
    /// animated, or cut under Reduce Motion.
    @State private var shownStage: GrowthStage?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var ready: Bool {
        if case .ready = model.phase { return true }
        return false
    }

    /// Today's board, once it is the board in play.
    private var standing: TierStanding? {
        guard ready, !model.isArchiveBoard else { return nil }
        return model.standing
    }

    private var started: Bool { model.todayStarted }

    /// From the board in play when it is today's, and otherwise from the
    /// stage the peach beside it draws, so a full basket stays full back from
    /// a past day.
    private var complete: Bool { standing.map(isComplete) ?? (model.todaysStage == .crown) }

    private var buttonTitle: String {
        guard started else { return Vocabulary.titlePlay }
        // A day ended today says where the button goes, as a full basket does:
        // "Continue" would promise more to do.
        return complete || model.todayEnded ? Vocabulary.titleBasketFull : Vocabulary.titleContinue
    }

    /// The calendar's own words for a day not started, and the rank with the
    /// basket once the board is known.
    ///
    /// **Before then, the rank alone,** from the stage the peach draws: back
    /// on the title from a past day, or while the word lists load. The count
    /// comes with today's board. The calendar's "Played" is left only for a
    /// day started before this build remembered stages. Its word, "Started"
    /// then, used to stand for every day started, until a fresh install's walk
    /// on 24 October 2026 found the line reading "Started" under a peach that
    /// had grown.
    private var stateLine: String {
        guard started else { return Vocabulary.markNoRecord }
        guard let standing else {
            guard let stage = model.todaysStage else { return Vocabulary.markIncomplete }
            if stage == .crown { return Vocabulary.crownName }
            let rank = GrowthStage.allCases.firstIndex(of: stage) ?? 0
            return Vocabulary.tierNames[min(rank, Vocabulary.tierNames.count - 1)]
        }
        let rank = complete
            ? Vocabulary.crownName
            : Vocabulary.tierNames[min(standing.index, Vocabulary.tierNames.count - 1)]
        return Vocabulary.titleStanding(rank: rank, found: standing.setFound,
                                        total: standing.setTotal)
    }

    private var today: Date { GameModel.date(forStorageDay: GameModel.todayStorageIndex) }

    /// Whether Peach rush's button is on the title today.
    private var runShown: Bool { model.runOffer != .none }

    private var streak: Int { ready ? model.streak : model.storedStreak }

    var body: some View {
        ZStack {
            Cute.pageBackground.ignoresSafeArea()
            TitleFit {
                TitleTop(arrived: arrived, stage: shownStage, grows: true)
            } lead: {
                VStack(alignment: .leading, spacing: 10) {
                    ViewThatFits(in: .horizontal) {
                        HStack(alignment: .firstTextBaseline) { heading(inRow: true) }
                        VStack(alignment: .leading, spacing: 4) { heading(inRow: false) }
                    }
                    // Today is today's board, not Play (Antoine, 28 November
                    // 2026): it opens on the start while the run is offered.
                    WeekStrip(days: model.titleWeek(), ready: ready) { day in
                        actions.openDay(day.day)
                    }
                }
                .padding(.bottom, 16)
            } foot: {
                VStack(spacing: 6) {
                    TitlePlayButton(title: buttonTitle, stateLine: stateLine, started: started,
                                    ready: ready, action: actions.play)
                    // Before the basket's first find, the run's button says
                    // what "Still on the tree" says, and takes its place
                    // (Antoine, 24 November): with both, the SE's title no
                    // longer fitted at L.
                    if started || !runShown {
                        TitleStateLine(text: stateLine, crowned: complete)
                    }
                }
            } run: {
                // Peach rush, under Play: offered before the basket's first
                // find, and once played, its result.
                if runShown {
                    TitleRunButton(offer: model.runOffer, ready: ready, streak: model.rushStreak,
                                   action: actions.run)
                        .id(TitleFitAnchor.run)
                }
            } extras: {
                VStack(spacing: 8) {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { pills(fills: false) }
                        VStack(spacing: 8) { pills(fills: true) }
                    }
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 18) { links }
                        VStack(spacing: 0) { links }
                    }
                }
            }
            #if DEBUG
            // `-exposeGrowingPeach 1` lists every change of the peach while the
            // title was up, and how it was drawn, so `GrowingPeach` can hold a
            // change to a cut under Reduce Motion, and to an animation without.
            if UserDefaults.standard.bool(forKey: "exposeGrowingPeach") {
                Text(model.growthChanges.isEmpty ? "none" : model.growthChanges.joined(separator: ","))
                    .font(.caption2)
                    .accessibilityIdentifier("DebugGrowingPeach")
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
            }
            #endif
        }
        // The peach settles in. Under Reduce Motion it is simply there.
        .onAppear {
            if reduceMotion { arrived = true } else { withAnimation(Feel.settle) { arrived = true } }
        }
        // **The peach grows while the title is up** when the board arrives
        // with a stage the store did not have, at midnight, or when a seed
        // plays. Animated, or a cut under Reduce Motion: the animation is the
        // one thing decided here, so the probe reports what was drawn.
        .onChange(of: model.todaysStage, initial: true) { old, new in
            guard old != new else {
                shownStage = new
                return
            }
            let animation: Animation? = GameModel.reduceMotion ? nil : Feel.settle
            #if DEBUG
            model.growthChanges.append("\(old?.rawValue ?? "plain")>\(new?.rawValue ?? "plain") "
                                       + (animation == nil ? "cut" : "animated"))
            #endif
            withAnimation(animation) { shownStage = new }
        }
        .accessibilityElement(children: .contain)
    }

    /// Today's date heads the week, with the streak beside it.
    @ViewBuilder private func heading(inRow: Bool) -> some View {
        Text(today.formatted(.dateTime.weekday(.wide).day().month(.wide)))
            .font(CuteFont.display(19, relativeTo: .title3))
            .foregroundStyle(Cute.ink)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityIdentifier("TitleDate")
        if inRow { Spacer(minLength: 8) }
        if streak > 0 { TitleStreak(streak: streak) }
    }

    @ViewBuilder private func pills(fills: Bool) -> some View {
        TitlePill(title: Vocabulary.archiveTitle, systemImage: "calendar",
                  identifier: "TitlePastDays", fills: fills, action: actions.pastDays)
        TitlePill(title: Vocabulary.titleRandomDay, systemImage: "dice",
                  identifier: "TitleRandomDay", disabled: !ready, fills: fills,
                  hint: Vocabulary.titleRandomDayHint, action: actions.randomDay)
    }

    /// The quiet ways out: underlined links, below the pills.
    @ViewBuilder private var links: some View {
        TitleLink(title: Vocabulary.howToPlayTitle, identifier: "TitleHowToPlay",
                  action: actions.howToPlay)
        TitleLink(title: Vocabulary.settingsTitle, identifier: "TitleSettings",
                  action: actions.settings)
    }
}

/// A link on the title: underlined text in a 44pt target.
struct TitleLink: View {
    let title: String
    let identifier: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(CuteFont.body(15, weight: "SemiBold", relativeTo: .subheadline))
                .foregroundStyle(Cute.accentDeep)
                .underline()
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .frame(minHeight: Cute.minTapTarget)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityIdentifier(identifier)
        // How to play: "Rules" as well.
        .voiceControlNames(title)
    }
}

// MARK: - The top

/// The peach, the name and "Pick the peaches": the title's top, and the whole
/// of what shows while the board loads on a launch that skips the title, so
/// the app has one loading look rather than two.
///
/// **On the title, the peach grows with today's rank** (`GrowthStage`), and
/// VoiceOver says how far: "The peach is in blossom." The splash passes no
/// stage and keeps the plain peach, as the app icon does.
///
/// **A costume wins over the stage,** since the title shows today: the costume
/// table decides it as it decides a board's, by date, and `-costumeDate`
/// previews it. VoiceOver says what it wears. With neither, the plain peach is
/// decoration and is not a stop.
struct TitleTop: View {
    let arrived: Bool
    var costume: Costume? = TitleTop.todaysCostume
    /// Today's stage, on the title; nil on the splash.
    var stage: GrowthStage? = nil
    /// On the title, the peach may take some of a tall screen's spare height,
    /// up to `tallest`, when `TitleColumn` offers it. The splash keeps 96pt.
    var grows = false

    /// The peach's size, as it has been since the title arrived (#93), and
    /// the most a tall screen's title grows it to.
    static let size: CGFloat = 96
    static let tallest: CGFloat = 144

    static var todaysCostume: Costume? {
        boardCostume(storageDay: GameModel.todayStorageIndex, preview: GameModel.costumePreview)
    }

    /// A new stage grows in over the old one, which fades.
    private static let growth: AnyTransition = .asymmetric(
        insertion: .scale(scale: 0.8).combined(with: .opacity), removal: .opacity
    )

    var body: some View {
        VStack(spacing: 12) {
            peach
                .accessibilityIdentifier("TitlePeach")
            TitleWordmark()
            Text(Vocabulary.mastheadSubline)
                .font(CuteFont.body(12, weight: "SemiBold", relativeTo: .caption))
                .tracking(4.4)
                .textCase(.uppercase)
                .foregroundStyle(Cute.accentDeep)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
    }

    /// **What is drawn and what VoiceOver hears are decided in one branch,** so
    /// the two cannot disagree, and a test that reads the label reads the
    /// drawing. Decided apart, a title that drew the plain peach while saying
    /// "a first sprout" passed every test.
    private var peach: some View {
        ZStack {
            if let costume {
                PeachMark(costume: costume)
                    .sayingWhatThePeachWears(costume)
            } else if let stage {
                GrowthMark(stage: stage)
                    .sayingTheStage(stage)
                    .id(stage)
                    .transition(Self.growth)
            } else {
                PeachMark()
                    .accessibilityHidden(true)
            }
        }
        // Square, at 96pt unless offered more, so a column that offers
        // nothing extra lays out exactly as a fixed 96pt frame did.
        .aspectRatio(1, contentMode: .fit)
        .frame(minHeight: Self.size, idealHeight: Self.size,
               maxHeight: grows ? Self.tallest : Self.size)
        .scaleEffect(arrived ? 1 : 0.88)
        .opacity(arrived ? 1 : 0)
    }
}

/// The name, as the masthead set it, and with it the splash before the title.
///
/// "Peach" keeps the pink oblique, the half of the wordmark that is not just
/// words. `displayOblique` shears Fredoka by hand, because Fredoka has no
/// italic face and `.italic()` selects nothing; see `CuteFont`. The halves are
/// joined with `+`, one text run, so they wrap and scale as a unit rather than
/// as two views in a stack. It wraps rather than shrinking: the splash's
/// `minimumScaleFactor` is not carried over, since a name drawn smaller than
/// the size asked for passes a truncation check and fails a reader.
struct TitleWordmark: View {
    /// Read so the slanted face is sized, and redrawn, with the text size
    /// (`CuteFont.displayOblique`).
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    var body: some View {
        (Text("Peach").font(CuteFont.displayOblique(30, relativeTo: .largeTitle, at: dynamicTypeSize))
            .foregroundColor(Cute.accent)
         + Text(" of a Word").font(CuteFont.display(30, relativeTo: .largeTitle))
            .foregroundColor(Cute.ink))
            .multilineTextAlignment(.center)
            .fixedSize(horizontal: false, vertical: true)
            .accessibilityAddTraits(.isHeader)
    }
}

/// What shows while the board loads on a launch that opens on the board: the
/// title's top, and the splash's spinner and line under it.
struct LoadingTop: View {
    var body: some View {
        VStack(spacing: 18) {
            TitleTop(arrived: true)
            ProgressView().tint(Cute.accent)
            Text(Vocabulary.loadingLine)
                .font(CuteFont.body(14, relativeTo: .subheadline))
                .foregroundStyle(Cute.inkFaint)
                .multilineTextAlignment(.center)
        }
        .padding(.horizontal, 24)
    }
}

// MARK: - Play

/// Play, Continue or back to a full basket, or the load still running.
///
/// **Disabled until the board is ready, in the splash's own words.** The line
/// moves into the button, so the load keeps the voice it has always had, and
/// the button is where the eye already is when it ends.
struct TitlePlayButton: View {
    let title: String
    let stateLine: String
    let started: Bool
    let ready: Bool
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 56

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                if !ready { ProgressView().tint(Cute.accent) }
                Text(ready ? title : Vocabulary.loadingLine)
                    .font(CuteFont.body(17, weight: "SemiBold", relativeTo: .body))
                    .tracking(ready ? 2.4 : 0.3)
                    .textCase(ready ? .uppercase : nil)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(ready ? Cute.paper : Cute.inkFaint)
            .padding(.horizontal, 18)
            .padding(.vertical, 6)
            .frame(maxWidth: .infinity)
            .frame(minHeight: height)
            .background(Capsule().fill(ready ? Cute.button : Cute.paperDeep))
            .overlay(Capsule().stroke(ready ? Cute.button : Cute.rule, lineWidth: 1))
        }
        .buttonStyle(PillPressStyle())
        .disabled(!ready)
        // The button it will be, then why it waits, or what it opens onto: the
        // line under it is not a second stop.
        .spokenName(ready ? (started ? "\(title), \(stateLine)" : title)
                          : "\(title), \(Vocabulary.loadingLine)",
                    shown: title)
        .accessibilityIdentifier("TitlePlay")
    }
}

/// The line under Play. One line reserved below the accessibility sizes and
/// two at them, so the rank arriving with the board never shoves the screen.
struct TitleStateLine: View {
    let text: String
    let crowned: Bool
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    var body: some View {
        Text(text)
            .font(CuteFont.body(14, weight: "SemiBold", relativeTo: .subheadline))
            .foregroundStyle(crowned ? Cute.crownDeep : Cute.inkFaint)
            .multilineTextAlignment(.center)
            .lineLimit(dynamicTypeSize.isAccessibilitySize ? 2 : 1, reservesSpace: true)
            .frame(maxWidth: .infinity)
            .accessibilityHidden(true)
    }
}

// MARK: - Pieces

/// A quiet pill, as the board's utility controls are drawn.
struct TitlePill: View {
    let title: String
    var systemImage: String? = nil
    let identifier: String
    var disabled: Bool = false
    /// Full width in a stack; hugging its label in a row, so a row is only
    /// chosen when every label fits on one line.
    var fills: Bool = true
    var hint: String? = nil
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 46

    var body: some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let systemImage {
                    Image(systemName: systemImage)
                        .font(.footnote.weight(.semibold))
                        .accessibilityHidden(true)
                }
                Text(title)
                    .font(CuteFont.body(14, weight: "SemiBold", relativeTo: .subheadline))
                    .tracking(1.4)
                    .textCase(.uppercase)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
            }
            .foregroundStyle(disabled ? Cute.inkFaint : Cute.inkSoft)
            .padding(.horizontal, 14)
            .padding(.vertical, 6)
            .frame(maxWidth: fills ? .infinity : nil)
            .frame(minHeight: height)
            .background(Capsule().fill(Cute.paperDeep))
            .overlay(Capsule().stroke(Cute.rule, lineWidth: 1))
        }
        .buttonStyle(PillPressStyle())
        .disabled(disabled)
        .accessibilityLabel(title)
        .accessibilityHint(hint ?? "")
        .accessibilityIdentifier(identifier)
    }
}

/// The streak, as the meter's caption draws it.
struct TitleStreak: View {
    let streak: Int

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: "flame.fill")
            Text(counted(streak, "day")).monospacedDigit()
        }
        .font(CuteFont.body(15, weight: "SemiBold", relativeTo: .subheadline))
        .foregroundStyle(Cute.crownDeep)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Streak, \(counted(streak, "day"))")
        .accessibilityIdentifier("TitleStreak")
    }
}

/// Fits the screen when it can, and scrolls with Play pinned when it cannot.
///
/// The board's own rule, `ContentView.game`: chosen by `ViewThatFits` on
/// height, and in the scrolling branch the most used target stays put. Text in
/// the fixed branch is held to its ideal height, so the choice is never made on
/// a layout that only holds by squeezing a label. `lead` sits just above Play
/// in the fixed branch and scrolls in the other, so only the button and its
/// line are ever pinned.
///
/// **Where Play is pinned, it is read last, where it is drawn.** The scroll
/// view and the inset holding Play are siblings to VoiceOver, and the week and
/// the links are both inside the scroll view, so no sort priority can put Play
/// between them: tried, it put Play first and cost the button its hit test at
/// some sizes. The fixed layout reads top to bottom, Play after the week.
/// What a Debug hook can scroll the title to.
enum TitleFitAnchor: Hashable {
    case run
}

struct TitleFit<Content: View, Lead: View, Foot: View, Run: View, Extras: View>: View {
    @ViewBuilder let content: Content
    @ViewBuilder let lead: Lead
    @ViewBuilder let foot: Foot
    /// Peach rush's button. Under Play where the title fits; where it
    /// scrolls, first of the choices above the pills, since pinned beside
    /// Play it took 511 of an SE's 667pt at AX5 (`reports/2026-11-24 Timed
    /// Mode.md`).
    @ViewBuilder let run: Run
    @ViewBuilder let extras: Extras

    var body: some View {
        ViewThatFits(in: .vertical) {
            TitleColumn {
                content
                lead
                VStack(spacing: 10) {
                    foot
                    run
                }
                extras.padding(.top, 14)
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 16)
            .frame(maxWidth: 520)

            ScrollViewReader { reader in
                ScrollView {
                    VStack(spacing: 0) {
                        content
                        lead.padding(.top, 20)
                        run.padding(.top, 20)
                        extras.padding(.top, 20)
                    }
                    .padding(.horizontal, 24)
                    .padding(.vertical, 16)
                }
                #if DEBUG
                // `-titleScrollToRun 1`: Peach rush's button in view, for
                // pictures at the sizes where the title scrolls.
                .onAppear {
                    if UserDefaults.standard.bool(forKey: "titleScrollToRun") {
                        reader.scrollTo(TitleFitAnchor.run, anchor: .center)
                    }
                }
                #endif
            }
            .safeAreaInset(edge: .bottom, spacing: 0) {
                foot
                    .padding(.horizontal, 24)
                    .padding(.vertical, 10)
                    .background(Cute.pageFoot.ignoresSafeArea(edges: .bottom))
            }
        }
    }
}

/// The fixed title's column: the top, then the date and the week, Play and its
/// line, and the pills and links, in that order and nothing else.
///
/// **Up to `evenShare` of spare height, it lays out as the spacers did:** half
/// above the peach and half between "Pick the peaches" and the date, at least
/// 8pt and 16pt. Its ideal height is the spacers' too, so `ViewThatFits`
/// chooses between the branches exactly as before.
///
/// **Past it, the excess no longer opens one band in the middle.** On an
/// iPhone 18 Pro Max at L the spacers left 169pt between the line and the
/// date, with the controls held to the bottom. Now a third of the excess grows
/// the peach, up to `TitleTop.tallest`. Of the rest, a quarter widens the
/// band, but never by more than `bandGrowth`, and a third of what remains goes
/// under the links, the rest above the peach. That Pro Max's band is 112pt,
/// its peach 144pt; an SE never has the spare, so it lays out as it did.
struct TitleColumn: Layout {
    static let aboveMinimum: CGFloat = 8
    static let bandMinimum: CGFloat = 16
    static let evenShare: CGFloat = 160
    static let bandGrowth: CGFloat = 32

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let sizes = subviews.map { $0.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)) }
        let ideal = sizes.map(\.height).reduce(0, +) + Self.aboveMinimum + Self.bandMinimum
        return CGSize(width: proposal.width ?? sizes.map(\.width).max() ?? 0,
                      height: max(proposal.height ?? ideal, ideal))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews,
                       cache: inout ()) {
        let width = ProposedViewSize(width: bounds.width, height: nil)
        var heights = subviews.map { $0.sizeThatFits(width).height }
        let spare = max(0, bounds.height - heights.reduce(0, +))
        var band = max(Self.bandMinimum, spare / 2)
        var below: CGFloat = 0
        if spare > Self.evenShare, let top = subviews.first {
            let excess = spare - Self.evenShare
            let offered = ProposedViewSize(width: bounds.width, height: heights[0] + excess / 3)
            let grown = max(heights[0], top.sizeThatFits(offered).height)
            let rest = excess - (grown - heights[0])
            heights[0] = grown
            let widened = min(rest / 4, Self.bandGrowth)
            band = Self.evenShare / 2 + widened
            below = (rest - widened) / 3
        }
        let above = max(Self.aboveMinimum, bounds.height - heights.reduce(0, +) - band - below)
        var y = bounds.minY + above
        for (index, subview) in subviews.enumerated() {
            subview.place(at: CGPoint(x: bounds.midX, y: y), anchor: .top,
                          proposal: ProposedViewSize(width: bounds.width, height: heights[index]))
            y += heights[index] + (index == 0 ? band : 0)
        }
    }
}

// MARK: - The week

/// Seven days drawn by the calendar's own face, with their weekdays. A tap
/// opens that day's board, through `openArchiveDay`, the archive's one gate.
struct WeekStrip: View {
    let days: [ArchiveDay]
    let ready: Bool
    let onPick: (ArchiveDay) -> Void

    /// Sized from the window, as the calendar sizes its cells, and capped: the
    /// numbers inside are fixed to the cell, not to the text setting.
    private var cell: CGFloat {
        min(46, floor((ArchiveSheet.windowWidth - 48 - 6 * 6) / 7))
    }

    var body: some View {
        HStack(spacing: 6) {
            ForEach(days, id: \.day) { day in
                VStack(spacing: 4) {
                    Text(day.date.formatted(.dateTime.weekday(.narrow)))
                        .font(.custom("Nunito-SemiBold", fixedSize: 12))
                        .foregroundStyle(Cute.inkFaint)
                        .accessibilityHidden(true)
                    Button { onPick(day) } label: {
                        ArchiveCellFace(
                            mark: day.mark,
                            day: number(day),
                            size: cell,
                            foundItsWord: day.foundItsWord,
                            costume: boardCostume(storageDay: day.day)
                        )
                        .overlay {
                            if day.isToday {
                                RoundedRectangle(cornerRadius: cell * 0.3 + ArchiveCellFace.ringOutset)
                                    .strokeBorder(Cute.ink, lineWidth: 1.5)
                                    .padding(-ArchiveCellFace.ringOutset)
                            }
                        }
                        .frame(minHeight: Cute.minTapTarget)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(!ready)
                    .spokenName(label(day), shown: "\(number(day))")
                    // A long press at the accessibility sizes shows the date
                    // large, as Past days' cells do. See `ArchiveCell`.
                    .accessibilityShowsLargeContentViewer { Text(date(day)) }
                    .accessibilityIdentifier(day.isToday ? "WeekToday" : "WeekDay")
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
    }

    /// The day of the month, as the cell prints it.
    private func number(_ day: ArchiveDay) -> Int {
        Foundation.Calendar.current.component(.day, from: day.date)
    }

    /// The date, as it's heard and as a long press shows it.
    private func date(_ day: ArchiveDay) -> String {
        day.date.formatted(.dateTime.weekday(.wide).day().month(.wide))
    }

    /// The calendar's words: the date, then what Past days says of the day.
    private func label(_ day: ArchiveDay) -> String {
        ([date(day)] + day.said).joined(separator: ", ")
    }
}
