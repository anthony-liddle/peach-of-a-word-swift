import AVFoundation
import SwiftUI
import PeachEngine

struct ContentView: View {
    /// Fill the board on appear, for judging the visual work. Previews do not
    /// receive launch arguments, so the `-seedBoard` hook is unreachable from
    /// the canvas and this is how a preview gets a played board.
    private let debugSeed: String?

    /// `@State` owns the model for the lifetime of the view.
    ///
    /// The name is misleading coming from React: this is not `useState`. It is
    /// closer to a ref that SwiftUI keeps alive across re-renders, and with
    /// `@Observable` it is also how the view subscribes to changes. A `let`
    /// here would work for reading but the view would never update.
    @State private var model: GameModel

    /// At accessibility text sizes the fixed play surface cannot fit, so the
    /// whole screen falls back to scrolling. See `game`.
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize

    /// The smallest found list worth calling a list: a group heading and a row
    /// of chips. Scales with Dynamic Type, because a floor in fixed points
    /// would itself be crushed at large sizes.
    ///
    /// **52 was chosen before it was measured, and it has now been measured.**
    /// `LayoutBudget.testHeaderAndRow` reads the first group's header down to
    /// the bottom of the first chip beneath it, on an iPhone SE 3:
    ///
    ///   L 51.92   XL 56.50   XXL 60.50   XXXL 66.00   AX1 76.00   AX5 132.50
    ///
    /// So 52 is the header and the row at the default size to within a tenth
    /// of a point, and scaling with `.body` keeps it above them at every size
    /// after that (about 58, 64, 70, 86 and 162), because the header and the
    /// chips are set in smaller styles that grow more slowly than body text.
    /// The ~27pt an earlier note called unusable is half of it.
    ///
    /// **Whether the fixed layout is used is still decided by this floor and
    /// not by a text size**, through `ViewThatFits` in `game`, which is the
    /// shape the calendar's card rule has: computed from the space rather than
    /// listed by device or category. `RackAtLargeText` holds the list to the
    /// measured header and row at every size from L to AX5, and was shown red
    /// with the floor removed, where an SE at AX1 took the fixed layout with a
    /// 44.5pt list.
    ///
    /// **This floor used to decide that a 667pt phone scrolled at every text
    /// size. It no longer does, and the reasoning that accepted that outcome
    /// has been overtaken rather than overruled.**
    ///
    /// The argument was that the 40pt the SE got from the fixed layout "was
    /// never a list", so trading a real list for the touch-down commit on the
    /// one phone that could not show a list was the wrong way round. That was
    /// correct about 40pt. After the chrome reclaim (the wordmark and the
    /// message row, 61.67pt on a 390pt phone) the same phone measures
    /// **107.5pt of list at default size**, which is more than two and a half
    /// times what the argument was written about. The premise changed, so the
    /// conclusion changed with it, and the SE now takes the fixed layout at L,
    /// XL and XXL.
    ///
    /// **The cost is the other half of the old argument, and it is real.** That
    /// phone no longer has one layout at every size: it switches regimes
    /// between XXL and XXXL. "Same shape at every size" was a genuine property
    /// and it has been spent to buy a usable list and the touch-down commit at
    /// the three sizes most people actually use. Flagged here rather than
    /// smoothed over, because it was a deliberate decision once and is now a
    /// consequence of a different one.
    ///
    /// What has not changed is what the floor is for: it makes "fits" mean
    /// "fits with a list worth having" rather than "fits with the list crushed
    /// to nothing". On the SE at XXL that is doing visible work, holding the
    /// list at 63.5pt, which is the tightest cell in the whole matrix and sits
    /// essentially on the floor itself. That phone at that size is one small
    /// regression away from falling back, which is the floor working rather
    /// than a problem, but it is the cell to re-measure after any change to the
    /// furniture above it.
    ///
    /// **Re-measured when the controls moved up under the rack, and it held at
    /// 63.5pt.** That move reorders the furniture without changing how much of
    /// it there is, so this cell was expected to be untouched and is. Recorded
    /// because the instruction above is to re-measure rather than to reason,
    /// and a re-measurement that confirms the prediction is still the thing
    /// that was asked for.
    @ScaledMetric(relativeTo: .body) private var minimumListHeight: CGFloat = 52
    /// Foreground and background transitions.
    ///
    /// Was declared only for the tap recorder. The shipping build needs it too
    /// now: coming back to the app is where the day catches up, and that is not
    /// a diagnostic concern.
    @Environment(\.scenePhase) private var scenePhase

    /// Whether the calendar of past days is on screen.
    /// The archive, and the height it was measured at, as one value.
    ///
    /// **Not a flag and a separate height, because the two have to arrive
    /// together.** Measuring when the sheet is asked for means the height
    /// changes in the same turn the sheet appears, and a detent set that only
    /// becomes right as the sheet presents does not take: the sheet came up
    /// large on a phone the rule had just said could keep the card, with 576.0
    /// sitting in state and one height detent reaching the modifier. Carrying
    /// the height in the presented value hands it to the sheet as it is built
    /// rather than asking the view to have caught up.
    private struct ArchivePresentation: Identifiable {
        let id = UUID()
        /// nil means the large detent, which is the sheet unscaled.
        let height: CGFloat?
        /// The way out's words: "Close" from the title, the basket's from the board.
        let closeTitle: String
    }

    @State private var archivePresentation: ArchivePresentation?

    /// The width the sheet will be laid out in, which on iPhone is the screen's.
    @State private var archiveWidth: CGFloat = 0

    /// Whether the app has been away since launch.
    ///
    /// Only the debug clock needs this; the rollover itself is safe on any
    /// activation, since it compares the day and does nothing when it matches.
    @State private var wentAway = false

    /// Whether the title screen is up. Decided at launch by `TitleSchedule`,
    /// which also opens on it when she left the app there earlier today, and
    /// again on every return to the foreground; the way back on the board
    /// raises it too. Every change is remembered; see `TitleSchedule.remember`.
    @State private var titleShown: Bool

    /// VoiceOver on the board's way back to the title. See
    /// `startVoiceOverAtTheTop`.
    @AccessibilityFocusState private var boardTopFocused: Bool

    /// Whether the settings sheet is up, from the title's link.
    @State private var settingsShown = false
    /// The refused word the popup is asking about, nil while it's closed. At
    /// the root, since the well is built once per layout arm.
    @State private var suggesting: String?

    /// How to play, if it is up, and why: a first run goes on to the board.
    private enum HowToPlayShown: Identifiable {
        /// A phone that has never played: from Play, then on to the board;
        /// or from Peach rush's button, then on to the run.
        case firstRun, firstRunThenRush, fromLink
        var id: Self { self }
    }

    @State private var howToPlay: HowToPlayShown?

    /// End's question, asked on the way into today's basket while today's run
    /// waits, paused, and what End goes on to. See `intoTheBasket`.
    @State private var askingForBasket = false
    @State private var basketAfterEnd: (() -> Void)?
    /// Play's question, and where its Play goes (Antoine, 27 December 2026).
    @State private var askingToSkip = false
    @State private var lettersAfterSkip: (() -> Void)?
    /// Seeing what you missed: the question before the board ends, and
    /// whether it ended on this screen, so the reveal is brought into view and
    /// takes VoiceOver's focus.
    @State private var askingToEnd = false
    @State private var endedHere = false
    /// Asked once as the board ends, and cleared once the reveal is in view.
    /// A request rather than a change to watch: the ended board is a scroll
    /// view made new at that moment, and a new view sees no change.
    @State private var revealWanted = false

    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    #if DEBUG
    /// The meter's height, and its copy's with no way back. See `TopRowProbe`.
    @State private var topRowReal: CGFloat = 0
    @State private var topRowBare: CGFloat = 0
    #endif

    /// `storage` is injectable so a preview does not scribble on the real
    /// UserDefaults every time the canvas re-renders.
    init(debugSeed: String? = nil, storage: GameStorage = .appDefault) {
        self.debugSeed = debugSeed
        _model = State(initialValue: GameModel(storage: storage))
        #if DEBUG
        TitleSchedule.resetForFreshInstall()
        #endif
        // A day with an outcome has words: the first find writes one.
        Reminder.shared.played = { storage.outcome(dayIndex: $0) != nil }
        _titleShown = State(initialValue: TitleSchedule.atLaunch(today: GameModel.todayStorageIndex))
    }

    /// One month's worth of sheet, or the large detent when a month cannot fit.
    private func archiveDetents(_ height: CGFloat?) -> Set<PresentationDetent> {
        guard let height else { return [.large] }
        return [.height(height)]
    }

    /// Opens the archive, taking its height first.
    ///
    /// **The measurement belongs here and not at launch.** It walks the whole
    /// archive and lays the sheet out in a hosting controller, and doing that
    /// when the width first became known put both on the launch path of a
    /// session that may never open the calendar. Taken here it still lands
    /// before the sheet's first frame, because this runs in the same update
    /// that presents it.
    private func openArchive() {
        // The width can still be unread here: the archive is reachable in the
        // same turn the app appears, and a zero width makes the rule compute an
        // 18pt cell and refuse the card on every phone.
        let width = archiveWidth > 0 ? archiveWidth : ArchiveSheet.windowWidth
        let closeTitle = titleShown ? Vocabulary.close : Vocabulary.revealClose
        archivePresentation = ArchivePresentation(
            height: archiveHeight(width: width, closeTitle: closeTitle),
            closeTitle: closeTitle)
    }

    /// The height this opening wants, or nil for the large detent.
    private func archiveHeight(width: CGFloat, closeTitle: String) -> CGFloat? {
        // No height means the large detent, which is the sheet unscaled.
        //
        // Two reasons to refuse the fitted card. At accessibility sizes a month
        // does not fit whatever the sheet is given. And on a narrow screen the
        // card's own scaling takes the day cells under the tap target: 44.14pt
        // laid out reaches the glass at 42.12pt on both 375pt phones. The empty
        // space the card was for is worth less than a grid you can hit.
        guard !dynamicTypeSize.isAccessibilitySize,
              ArchiveSheet.cardKeepsTheTapTarget(width: width) else { return nil }
        return ArchiveSheet.fittedHeight(
            width: width,
            days: model.archiveDays(),
            canPlay: model.canPlayArchive,
            closeTitle: closeTitle,
            dynamicTypeSize: dynamicTypeSize)
    }

    var body: some View {
        ZStack {
            Cute.pageBackground.ignoresSafeArea()

            switch model.phase {
            case .loading:
                // **The splash is the title's own top now.** When the title is
                // up it is the whole of what shows while the lists load; when a
                // launch opens on the board, the peach, the name and the line
                // show alone with the spinner, so the app has one loading look,
                // not two. The loading line stays: a bare spinner says nothing
                // about what is happening.
                if !titleShown { LoadingTop() }
            case .failed:
                ContentUnavailableView(
                    Vocabulary.startFailedTitle,
                    systemImage: "exclamationmark.triangle",
                    description: Text(Vocabulary.startFailedAdvice)
                )
            case .ready:
                // Not drawn while the title covers it, so nothing beneath the
                // title can be reached by touch or by VoiceOver. The model
                // loads from the root's `.task`, not from this view.
                // A run covers the board and the title while it's up.
                if model.run != nil {
                    PeachRushScreen(model: model, onBasket: {
                        model.closeRun()
                        leaveTitle()
                    }, onTitle: {
                        model.closeRun()
                        showTitle()
                    })
                } else if !titleShown { game.wordFlags(day: model.boardDay) }
                #if DEBUG
                // `-exposeToday 1` prints the two day indices the app computed,
                // so `TodayIsTheLocalDate` can hold them to the phone's own date.
                // Opt in, so no other test's layout ever carries it.
                if UserDefaults.standard.bool(forKey: "exposeToday") {
                    Text("\(GameModel.todayStorageIndex) \(GameModel.todayDailyIndex)")
                        .font(.caption2)
                        .accessibilityIdentifier("DebugToday")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                // `-exposeFeel 1` lists the find beats played since launch, so
                // `OneBeatPerFind` can count the patterns one submit started.
                if UserDefaults.standard.bool(forKey: "exposeFeel") {
                    Text(model.feltBeats.isEmpty
                         ? "none" : model.feltBeats.map(\.rawValue).joined(separator: ","))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugFeel")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                // `-exposeSound 1` lists the cues asked for since launch, so
                // `CueAtEachMoment` can hold each moment to its cue, or to none.
                // The opposite corner from `DebugFeel`, so both can be shown.
                if UserDefaults.standard.bool(forKey: "exposeSound") {
                    Text(model.askedCues.isEmpty
                         ? "none" : model.askedCues.map(\.name).joined(separator: ","))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugSound")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                // `-exposeSession 1` shows the audio session after the last
                // cue, so `SoundWithTheRingerOff` can hold the app to the
                // session that plays with the ringer off.
                if UserDefaults.standard.bool(forKey: "exposeSession") {
                    Text(model.sessionSeen)
                        .font(.caption2)
                        .accessibilityIdentifier("DebugSession")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                }
                // `-exposeGlint 1` lists the Mythic finds that glinted since
                // launch, so `MythicGlint` can hold the glint to a find made
                // by play, and to none under Reduce Motion.
                if UserDefaults.standard.bool(forKey: "exposeGlint") {
                    Text(model.glinted.isEmpty ? "none" : model.glinted.joined(separator: ","))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugGlint")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomTrailing)
                    // And where each glint was drawn: "list 1,well 1".
                    Text(model.glintsDrawn.isEmpty ? "none" : model.glintsDrawn.joined(separator: ","))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugGlintDrawn")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                // `-exposeAnnounced 1` lists the well's announcements since
                // launch, so `TapTheWell` can hold a find to one.
                if UserDefaults.standard.bool(forKey: "exposeAnnounced") {
                    Text(model.announced.isEmpty ? "none" : model.announced.joined(separator: " | "))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugAnnounced")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                // `-exposeSpeech 1` lists each line handed to VoiceOver with
                // its priority, and each it reported finished, so `TapTheWell`
                // and `PeachRush` can hold a find's line to one that Pick
                // word dimming can't cut off. See `SpeechLog`.
                if UserDefaults.standard.bool(forKey: "exposeSpeech") {
                    let lines = SpeechLog.shared.lines
                    Text(lines.isEmpty ? "none" : lines.joined(separator: " | "))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugSpeech")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                // `-exposeSpokenMarks 1` counts the confetti's marks VoiceOver
                // could land on, so `HiddenFromVoiceOver` can hold it to none.
                if UserDefaults.standard.bool(forKey: "exposeSpokenMarks") {
                    SpokenProbe()
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                // `-exposeAccessibilityWalk 1` lists the headings VoiceOver's
                // rotor gets and what the Large Content Viewer shows, in a
                // window of its own. See `AccessibilityWalkProbe`.
                if UserDefaults.standard.bool(forKey: "exposeAccessibilityWalk") {
                    Color.clear
                        .frame(width: 0, height: 0)
                        .accessibilityHidden(true)
                        .onAppear { AccessibilityWalkProbe.shared.start() }
                }
                // `-exposeReminder 1` prints the switch, whether iOS said no,
                // and every date last handed to iOS, so `DailyReminder` can
                // hold the schedule to the days played and to the time.
                //
                // And on its own line, how many times the game asked iOS for
                // its notification settings and how many answers came back,
                // so `ReminderEndToEnd` can tell a service that never answered
                // from a reminder that was never scheduled. Its own element,
                // because `DailyReminder` reads the first line by its spaces.
                if UserDefaults.standard.bool(forKey: "exposeReminder") {
                    let reminder = Reminder.shared
                    VStack(spacing: 0) {
                        Text("\(reminder.isOn ? "on" : "off") \(reminder.refused ? "refused" : "allowed") "
                             + (reminder.handedOver.isEmpty
                                ? "none" : reminder.handedOver.map(Reminder.stamp).joined(separator: ",")))
                            .accessibilityIdentifier("DebugReminder")
                        Text("asked \(reminder.settingsAsked) answered \(reminder.settingsAnswered)")
                            .accessibilityIdentifier("DebugReminderSettings")
                    }
                    .font(.caption2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                }
                // `-exposeWordBreaks 1` says, for the meter's rank and points
                // and the found list's best word, whether any word is wider
                // than its room, so `WholeWordsAtEverySize` can hold them whole.
                if WordBreakProbe<Text>.isOn {
                    Text(WordBreakReadings.shared.summary)
                        .font(.caption2)
                        .accessibilityIdentifier("DebugWordBreaks")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                // `-exposeFindNext 1` puts four buttons on the left edge: the
                // next word, words until the rank changes, an off-page word,
                // and the basket filled, so `RankChangeHoldsTheBoard` can move
                // the rank up on one board, mid-game, and reach the crown.
                // Over the board, so they move nothing.
                if UserDefaults.standard.bool(forKey: "exposeFindNext") {
                    VStack(alignment: .leading) {
                        Button("Find the next word") { model.findNextWord() }
                            .accessibilityIdentifier("DebugFindNext")
                        Button("Find to the next rank") { model.findToNextRank() }
                            .accessibilityIdentifier("DebugFindToNextRank")
                        Button("Find an off-page word") { model.findNextWord(offPage: true) }
                            .accessibilityIdentifier("DebugFindOffPage")
                        Button("Fill the basket") { model.fillTheBasket() }
                            .accessibilityIdentifier("DebugFillBasket")
                    }
                    .font(.caption2)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
                }
                // `-exposeBoardMoves 1` prints how often the board has moved
                // with the completion card open and without it. See
                // `BoardMoveProbe`.
                if BoardMoveLog.isOn {
                    Text(BoardMoveLog.shared.summary)
                        .font(.caption2)
                        .accessibilityIdentifier("DebugBoardMoves")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topTrailing)
                }
                // `-exposeTopRow 1` prints the meter's height beside its copy's,
                // so `TitleAndTopRowAtEverySize` can hold the way back to no cost.
                if TopRowProbe.isOn {
                    Text(String(format: "real=%.2f bare=%.2f", topRowReal, topRowBare))
                        .font(.caption2)
                        .accessibilityIdentifier("DebugTopRow")
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottomLeading)
                }
                #endif
            }

            // The title screen, over everything but a failed start, which has
            // to be read rather than hidden behind a Play that never wakes.
            if titleShown, model.run == nil, !model.failedToStart {
                TitleScreen(model: model, actions: titleActions)
                    .transition(.modifier(active: TitleFade(shown: false),
                                          identity: TitleFade(shown: true)))
                    .zIndex(1)
            }
        }
        // `.task` runs when the view appears and is cancelled automatically if
        // it disappears. It is the SwiftUI answer to useEffect with an empty
        // dependency array, minus the cleanup function.
        // What the peach wears on this board, for the source word's mark and
        // the confetti; the card sheet takes it again below.
        .environment(\.peachCostume, model.costume)
        #if DEBUG
        // Each glint's sweep as it starts, for `-exposeGlint 1`.
        .environment(\.glintDrawn) { [model] in model.glintsDrawn.append($0) }
        #endif
        // What a run left owed, a card it hasn't shown, opens on the first
        // screen after it ended, and is asked again whenever the screen, the
        // board, the load or a card changes. The start going is a change of
        // screen too: End's question from its Play ends the run on the board,
        // with no title or run screen between. See `GameModel.screenShown`.
        .task(id: "\(titleShown) \(model.run == nil) \(model.storageDayIndex ?? -1) \(model.isReady) \(model.moment == nil) \(model.startUp)") {
            model.screenShown(basket: !titleShown && model.run == nil)
        }
        .sheet(item: $model.moment) { moment in
            Group {
                switch moment {
                case .sourceWord(let word):
                    let entry = model.sourceEntries[word]
                    SourceRevealCard(
                        word: word,
                        entry: entry,
                        provenance: model.glossProvenance,
                        share: cardShare
                    ) { model.moment = nil }
                        // Large only, and the board is covered whenever this is
                        // up. No crown carrying an entry has ever fitted the
                        // medium detent, and every crown carries one, so offering
                        // medium was offering a height that truncated almost
                        // every card. The way out is pinned inside the card
                        // rather than depending on this, which is what makes
                        // the long ones usable. See `SourceRevealCard`.
                        .presentationDetents([.large])
                case .completion(let setTotal, let score):
                    CompletionCard(setTotal: setTotal, score: score, share: cardShare) { model.moment = nil }
                        // Large only, with the way out pinned inside the card,
                        // as the peach card. At medium the SE cut Keep playing
                        // off (fix 13); see `CompletionCard`.
                        .presentationDetents([.large])
                case .runPeach(let word):
                    // From a run's result, which it closes onto: Close, and
                    // no Share (Antoine, 24 November).
                    SourceRevealCard(
                        word: word,
                        entry: model.sourceEntries[word],
                        provenance: model.glossProvenance,
                        share: nil,
                        closeLabel: Vocabulary.close
                    ) { model.moment = nil }
                        .presentationDetents([.large])
                case .missedPeach(let word):
                    // Missed on a board that was ended: Close, no Share, and
                    // nothing on it about finding it.
                    SourceRevealCard(
                        word: word,
                        entry: model.sourceEntries[word],
                        provenance: model.glossProvenance,
                        share: nil,
                        closeLabel: Vocabulary.close,
                        found: false
                    ) { model.moment = nil }
                        .presentationDetents([.large])
                case .definition(let word, let category, let origin):
                    // `DefinitionSheet` rather than `DefinitionCard`, because a
                    // rung sheet now opens the same card and two constructions
                    // would be free to drift. See `DefinitionSheet`.
                    DefinitionSheet(
                        word: word,
                        category: category,
                        definition: model.definitions[word],
                        provenance: model.glossProvenance,
                        origin: origin
                    ) { model.moment = nil }
                }
            }
            // Medium rather than full, so the board stays visible behind it and
            // this reads as a moment rather than an interruption. Drag to
            // dismiss comes free, which is the reason for a sheet over an
            // overlay.
            // Large is offered as well as medium, so accessibility text sizes
            // have somewhere to go rather than being squeezed into a fixed
            // height.
            //
            // Set per card rather than once for all three, because the source
            // reveal now decides its own from its content. The other two are
            // unchanged and carry the pair explicitly, so that this comment
            // still describes what they do.
            .presentationDragIndicator(.visible)
            .environment(\.peachCostume, model.costume)
            .wordFlags(day: model.boardDay)
        }
        // The feedback line, spoken.
        //
        // The feedback is not in the accessibility tree: it renders inside
        // `ComposingStick`, which ignores its children, so before this there
        // was no way to hear a rejected guess at all. Posted here rather than
        // from the well because the well is instantiated twice, once per arm of
        // the `ViewThatFits`, and the root is instantiated once.
        //
        // Keyed on the counter rather than on `feedback` itself: the same word
        // rejected twice produces an equal value, which is not a change, and a
        // player who cannot see the line is exactly the player who has no way
        // to notice they submitted it again. See `GameModel.feedbackSeq`.
        //
        // Said through `model.say`, at high priority, because Pick word clears
        // the well, and the button VoiceOver is on turns dimmed in the same
        // update. At default priority VoiceOver said "dimmed" over the line
        // and the line was lost, on the board and in a run, until 1.4.
        .onChange(of: model.feedbackSeq) {
            guard let line = model.feedback.line else { return }
            model.say(wellLineSpoken(line))
        }
        // The calendar of past days.
        //
        // A sheet rather than a pushed screen, because there is no navigation
        // stack to push onto: the play surface has no chrome and the layout
        // budget has no room to grow any. See `ArchiveSheet`.
        .sheet(item: $archivePresentation) { presentation in
            GeometryReader { sheet in
                ArchiveSheet(
                    width: sheet.size.width,
                    days: model.archiveDays(),
                    canPlay: model.canPlayArchive,
                    closeTitle: presentation.closeTitle,
                    onPick: { day in
                        archivePresentation = nil
                        // Past days lives on the title, so a day picked there
                        // opens on the board and the title steps aside.
                        let open = {
                            if day == GameModel.todayStorageIndex {
                                // Today's board opens before the title steps
                                // aside, so a card the basket owes plays on it
                                // and not on the board it replaces.
                                Task {
                                    await model.openArchiveDay(storageDay: day)
                                    leaveTitle()
                                }
                            } else {
                                leaveTitle()
                                Task { await model.openArchiveDay(storageDay: day) }
                            }
                        }
                        // Today, with today's run waiting, lands on the start,
                        // saying the time left (Antoine, 28 November 2026,
                        // answer 3): its Play asks End's question there.
                        open()
                    },
                    onClose: { archivePresentation = nil }
                )
                // Top aligned and painted to the edges. The sheet is sized to
                // the content, so there is normally nothing left over, but a
                // point or two of slack must read as sheet rather than as a
                // band of a different colour under the way out.
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .background(Cute.paper.ignoresSafeArea())
            }
            // Sized to one month below the accessibility sizes, and large above
            // them, where a month does not fit whatever the sheet is given.
            .presentationDetents(archiveDetents(presentation.height))
            .presentationDragIndicator(.visible)
        }
        // The refused word's popup, the system's alert: it asks first, so
        // nothing is sent without its Suggest (Antoine, 21 November). Cancel
        // has the cancel role. The system stacks the two at the largest sizes.
        .alert(FlagCopy.suggestQuestion(suggesting ?? ""),
               isPresented: Binding(get: { suggesting != nil },
                                    set: { if !$0 { suggesting = nil } })) {
            Button(FlagCopy.suggestCancel, role: .cancel) { suggesting = nil }
            Button(FlagCopy.suggestSend) {
                if let word = suggesting { suggest(word) }
                suggesting = nil
            }
        }
        // Settings, from the title's link. Large, since the licences behind it
        // are pages of text and medium would open on a fragment.
        .sheet(isPresented: $settingsShown) {
            SettingsSheet(onSound: { model.soundSwitched(on: $0) },
                          onClose: { settingsShown = false },
                          onSay: { model.say($0) },
                          onPlanDays: { await model.planDaysImport($0) },
                          onBringDays: { await model.importDays($0) },
                          sampleDays: {
                              #if DEBUG
                              model.sampleDaysPayload()
                              #else
                              nil
                              #endif
                          })
                .presentationDetents([.large])
                .presentationDragIndicator(.visible)
                .wordFlags(day: nil)
        }
        // How to play: from Play on a first run, or from the title's link.
        // End's question, before the basket opens on a run left waiting.
        .alert(Vocabulary.runEndQuestion, isPresented: $askingForBasket) {
            Button(Vocabulary.runEndConfirm, role: .destructive) {
                let next = basketAfterEnd
                basketAfterEnd = nil
                // The run's words go into the basket before it opens.
                Task {
                    await model.endWaitingRunForBasket()
                    next?()
                }
            }
            Button(Vocabulary.keepPlaying, role: .cancel) {
                basketAfterEnd = nil
                openRush()
            }
        } message: {
            Text(Vocabulary.runEndQuestionMessage)
        }
        // Play's question, before today's letters end a run a streak rides on
        // (Antoine, 27 December 2026): his two answers and no others. Play has
        // no role, so it shows in the label's colour, as Peach rush does: not
        // red as End is in End's question, since the alert's glass takes the
        // title's pink Play from behind it, and red on it measured under 3 to
        // 1 in light. Peach rush is the cancel, so VoiceOver's scrub and a
        // keyboard's Escape press it: the ready screen opens, with no letters
        // and a way back, so nothing is lost.
        .alert(Vocabulary.skipRunQuestion, isPresented: $askingToSkip) {
            Button(Vocabulary.titlePlay) {
                let next = lettersAfterSkip
                lettersAfterSkip = nil
                next?()
            }
            Button(Vocabulary.runName, role: .cancel) {
                lettersAfterSkip = nil
                rushToday()
            }
        } message: {
            Text(Vocabulary.skipRunQuestionMessage(model.rushStreak))
        }
        // It goes once nothing rides on Play: a new day can take the streak
        // to 0 while it's up, and it never counts "your 0-day streak".
        .onChange(of: model.playAsksFirst) { _, asks in
            guard !asks else { return }
            askingToSkip = false
            lettersAfterSkip = nil
        }
        .sheet(item: $howToPlay) { shown in
            HowToPlayCard(firstRun: shown != .fromLink) {
                howToPlay = nil
                if shown == .firstRun { goToToday() }
                if shown == .firstRunThenRush { openRush() }
            }
            .presentationDetents([.large])
            .presentationDragIndicator(.visible)
        }
        // The width the archive will get, read from the screen it will cover.
        .background {
            GeometryReader { screen in
                Color.clear
                    .onAppear { archiveWidth = screen.size.width }
                    .onChange(of: screen.size.width) { _, width in
                        archiveWidth = width
                    }
            }
        }
        // The one-time streak transfer from the web build. Disposable: when the
        // handoff is done, this modifier, `StreakTransfer`, `adoptStreak`, and
        // the CFBundleURLTypes entry in project.yml all go together.
        //
        // No confirmation UI on purpose. A transfer that lands shows the new
        // number on the meter, which is the whole of what she is here for, and
        // one that does not land leaves the number alone. Anything more would
        // be building a feature out of a migration.
        // The second way a run pauses: the game's audio interrupted, as a
        // ringing call does, which may not take the app out of the
        // foreground. Phone check 2 says which of the two a call fires.
        .onReceive(NotificationCenter.default.publisher(
            for: AVAudioSession.interruptionNotification)) { note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  AVAudioSession.InterruptionType(rawValue: raw) == .began else { return }
            model.pauseRun()
        }
        .onOpenURL { url in
            guard let transfer = StreakTransfer(url: url) else { return }
            model.adoptTransferredStreak(transfer)
        }
        #if TAP_RECORDER
        // The window-level probe, and the flush. Backgrounding is the natural
        // end of a session: handing the phone over writes the log.
        .background(TouchProbeInstaller().allowsHitTesting(false))
        .onChange(of: scenePhase) { _, phase in
            if phase != .active { TapRecorder.shared.flush() }
        }
        #endif
        // The day catches up when she comes back.
        //
        // `.onChange` on the phase rather than `.onAppear`, because a
        // foregrounding app does not appear again: the view is already there
        // with yesterday's board on it, which is exactly what she saw.
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else {
                wentAway = true
                // A run stops its clock and hides its letters while the app
                // is away, so a phone call never eats one.
                model.pauseRun()
                return
            }
            // Flags waiting since the last time go now.
            WordFlags.becameActive()
            #if DEBUG
            // Only after actually going away. Launching runs inactive to
            // active, which is a change like any other, so setting this on any
            // activation moved the clock before the first board was even built
            // and made the return a no-op: the test then failed against a
            // working rollover.
            if wentAway { GameModel.hasResumed = true }
            #endif
            Task {
                await model.rollOverIfNewDay()
                // A new day's first open, when the app was resumed across
                // midnight rather than launched. At launch the schedule has
                // already been asked, so this finds nothing due.
                if TitleSchedule.claim(today: GameModel.todayStorageIndex) { showTitle() }
                // Every open, launch included: what iOS allows now, and the
                // fortnight from the day the rollover just settled.
                await Reminder.shared.refresh()
            }
        }
        // The clock moved under an open game: midnight, a new zone, daylight
        // saving, or a hand on the clock. The reminder's days move with it.
        .onReceive(NotificationCenter.default.publisher(
            for: UIApplication.significantTimeChangeNotification)) { _ in
            Reminder.shared.reschedule()
        }
        // The day's first find: today has words now, so today's reminder goes.
        .onChange(of: model.todayStarted) { _, started in
            if started { Reminder.shared.reschedule() }
        }
        // Continue, Play or a past day: the title steps aside onto the board.
        .onChange(of: titleShown) { _, up in
            if !up { startVoiceOverAtTheTop() }
        }
        // Where she leaves the app, title or board, so a launch later today
        // reopens there. From the first frame, so a launch that opens on the
        // board forgets a title left up by an earlier one.
        .onChange(of: titleShown, initial: true) { _, up in
            TitleSchedule.remember(up: up, today: GameModel.todayStorageIndex)
        }
        // A tap on a reminder, cold or warm, lands on the title. On a cold
        // launch the tap can come before this view exists, so it is looked
        // for on appear as well.
        .onChange(of: Reminder.shared.titleRequested) { _, requested in
            if requested { answerReminder() }
        }
        .onAppear {
            // A refusal is said through the game's one announcer (fix 17).
            // Here, not in `init`, so it's the model `State` keeps: `init`
            // can run again and build one that's thrown away.
            Reminder.shared.say = { [model] in model.say($0) }
            WordFlags.say = { [model] in model.say($0) }
            if Reminder.shared.titleRequested { answerReminder() }
            // Flags waiting from before go now, and whenever the network comes back.
            WordFlags.start()
        }
        .task {
            #if DEBUG
            // `-openArchive 1` opens the calendar at launch.
            //
            // The same argument as `-revealCard` and `-holdLoading`: `simctl`
            // has no way to tap, so a sheet that only a finger can open is a
            // sheet that can only ever be reasoned about. This is the smallest
            // thing that makes it screenshottable, and it is the only way the
            // grid reaches a pull request.
            if UserDefaults.standard.bool(forKey: "openArchive") {
                // Opened once the model says it is ready, not on appear.
                //
                // `-openArchiveDelay` used to hold this back by a fixed number
                // of milliseconds, which was a guess standing in for an
                // ordering rule. A seeded run has a real one: the seed writes
                // the archive's input and the sheet measures itself against the
                // result, so opening first measures an empty calendar.
                Task { @MainActor in
                    while case .loading = model.phase {
                        try? await Task.sleep(nanoseconds: 20_000_000)
                    }
                    openArchive()
                }
            }
            #endif
            #if TAP_RECORDER
            // A session marker written immediately, so the log exists before any
            // taps do. That is what makes "is the recorder actually live" a
            // question answerable by pulling a file rather than by grepping a
            // Release binary, which has produced a false negative in this repo
            // before.
            TapRecorder.shared.record(.marker)
            TapRecorder.shared.flush()
            #endif
            // The past day she was on earlier today, unless the title is up: a
            // new day's, which leads to today, a reminder's, which is about
            // today, or the one she left the app on, which leads to today too.
            // Read when the board opens, after any reminder has landed.
            await model.load(resumesPastDay: { !titleShown })
            #if DEBUG
            if let debugSeed { model.seedBoard(debugSeed) }
            // `-openSettings 1` and `-openHowToPlay 1` open the title's sheets
            // at launch, and `-openLicences 1` goes on to the licences: simctl
            // cannot tap, and these are what the screenshots are of. Same
            // argument as `-openArchive` and `-openExplainer`.
            if UserDefaults.standard.bool(forKey: "openSettings") { settingsShown = true }
            if UserDefaults.standard.bool(forKey: "openHowToPlay") { howToPlay = .fromLink }
            // `-timedRunAskBasket 1`, with `-timedRun waiting`: Play's
            // question over the waiting run, for a picture.
            if UserDefaults.standard.bool(forKey: "timedRunAskBasket") { goToToday() }
            // `-askSkipRun 1`, with `-seedRuns N`: Play's question over the
            // run offered, for a picture.
            if UserDefaults.standard.bool(forKey: "askSkipRun") { goToToday() }
            #endif
        }
    }

    /// What the title screen can do to the board.
    ///
    /// Every past board opens through `openArchiveDay`, the archive's one gate.
    private var titleActions: TitleActions {
        TitleActions(
            play: { playToday() },
            pastDays: { openArchive() },
            openDay: { day in
                Task { if await model.openArchiveDay(storageDay: day) { leaveTitle() } }
            },
            randomDay: {
                Task { if await model.openRandomPastDay() { leaveTitle() } }
            },
            // Read from the link, it has been seen: Play then goes straight
            // to the board rather than showing the same card again, unasked.
            howToPlay: {
                HowToPlayFirstRun.markSeen()
                howToPlay = .fromLink
            },
            settings: { settingsShown = true },
            run: { rushToday() }
        )
    }

    /// Play, on the title or the start. A phone that has never played sees
    /// How to play first, once, and its button goes on to the board. Judged
    /// here, at the tap, from the store.
    private func playToday() {
        if !HowToPlayFirstRun.seen, !model.hasAnyProgress {
            HowToPlayFirstRun.markSeen()
            howToPlay = .firstRun
        } else {
            goToToday()
        }
    }

    /// Peach rush, on the title or the start. A phone that has never played
    /// sees How to play first, once, from this button as from Play, and goes
    /// on to the run.
    private func rushToday() {
        if !HowToPlayFirstRun.seen, !model.hasAnyProgress {
            HowToPlayFirstRun.markSeen()
            howToPlay = .firstRunThenRush
        } else {
            openRush()
        }
    }

    /// Peach rush, on today's board, from a past board left open as well.
    private func openRush() {
        if model.isArchiveBoard {
            Task {
                await model.returnToToday()
                model.openRun()
            }
        } else {
            model.openRun()
        }
    }

    /// The title shows today, so Play goes there, from a past board left open
    /// as well as from today's.
    ///
    /// **Play shows today's letters, so today's run goes,** before the title
    /// steps aside (Antoine, 28 November 2026). With a run waiting, only once
    /// End's question has ended it: Keep playing shows no letters.
    private func goToToday() {
        intoTheBasket {
            model.showTodaysLetters()
            if model.isArchiveBoard {
                Task {
                    await model.returnToToday()
                    leaveTitle()
                }
            } else {
                leaveTitle()
            }
        }
    }

    /// Into today's basket, by Play, on the title or the start: the only way
    /// that shows today's letters (Antoine, 28 November 2026). Every other
    /// way onto today's board lands on the start.
    ///
    /// **The basket shows the run's letters, so a run waiting, paused, asks
    /// first,** with End's question (Antoine, 24 November), so Play can't end
    /// the day's run by accident. End ends it with what it had and goes on.
    /// Keep playing opens the run, still paused, where Resume goes on with it.
    ///
    /// **With today's run offered and a streak riding on it, Play asks
    /// first** (Antoine, 27 December 2026): the letters end the run, and he
    /// lost his streak twice tapping Play out of habit just after midnight.
    /// Peach rush opens the run, as its button does; Play goes on.
    private func intoTheBasket(_ go: @escaping () -> Void) {
        if case .paused = model.runOffer {
            basketAfterEnd = go
            askingForBasket = true
        } else if model.playAsksFirst {
            lettersAfterSkip = go
            askingToSkip = true
        } else {
            go()
        }
    }

    /// The title steps aside: a crossfade, and a cut under Reduce Motion.
    private func leaveTitle() {
        if reduceMotion { titleShown = false } else {
            withAnimation(.easeOut(duration: 0.25)) { titleShown = false }
        }
    }

    /// **VoiceOver starts at the top of the board** when the title steps
    /// aside, on the way back to the title at the top left. The board is built
    /// only once the title has gone, so VoiceOver lost Continue and took what
    /// sat nearest: Pick word, Shuffle or a letter, by the text size (Antoine's
    /// VoiceOver sitting, 4 December 2026; `VoiceOverStartsAtTheTop`).
    ///
    /// Once the title's fade is over, and only with the board on screen, not
    /// a card or a sheet, such as the full basket's card a run left owed:
    /// VoiceOver belongs in it. In the simulator the sheet kept VoiceOver even
    /// without this guard, so `testAnOwedCardKeepsVoiceOver` holds the
    /// behaviour rather than the guard.
    private func startVoiceOverAtTheTop() {
        boardTopFocused = false
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(300))
            guard !titleShown, model.run == nil, model.moment == nil,
                  archivePresentation == nil, !settingsShown, howToPlay == nil else { return }
            boardTopFocused = true
        }
    }

    /// The title comes back: the same crossfade, and the same cut.
    private func showTitle() {
        if reduceMotion { titleShown = true } else {
            withAnimation(.easeOut(duration: 0.25)) { titleShown = true }
        }
    }

    /// A reminder tapped: the title, over whatever was open, with its sheets
    /// put away, since the reminder spoke of today's board and the title is
    /// where today is.
    private func answerReminder() {
        Reminder.shared.titleRequested = false
        settingsShown = false
        archivePresentation = nil
        howToPlay = nil
        showTitle()
    }

    /// **A screen, not a page.**
    ///
    /// The web version is a page: it may be arrived at from anywhere, so it can
    /// afford a masthead announcing what it is. An app is already open, already
    /// named on the home screen, already the thing that was tapped. So the
    /// kicker is gone, the wordmark is small, and the rack and controls fit in
    /// one view with the found list scrolling beneath.
    ///
    /// **The controls sit directly under the rack, and this reverses a decision
    /// made deliberately when the fixed layout was built.** They used to be
    /// pinned to the bottom edge in comfortable thumb reach, with the found
    /// list scrolling in the loose middle between them and the rack. The
    /// argument was that phones are bottom-weighted where pages are top-
    /// weighted, and it is a good argument.
    ///
    /// It lost to two testers who reported the same friction independently and
    /// unprompted. Words arrive in bursts, so backspace, pick word, shuffle and
    /// clear are used *between* taps on the rack rather than after a run of
    /// them, and a list scrolling between the two put the whole found list's
    /// height of finger travel inside a single word. A principle about where
    /// thumbs rest lost to two reports of what hands actually did.
    ///
    /// The controls keep the size that pinning them bought. They are the
    /// most-used targets on the screen and were once the smallest; being at the
    /// bottom was never what made them big.
    ///
    /// Where none of that fits, everything but the controls becomes one scroll
    /// view, and the controls pin to the bottom edge. Dynamic Type has been
    /// regressed here once already by assuming rather than checking, so both
    /// paths are verified, at every size from L to AX5 (`RackAtLargeText`).
    private var game: some View {
        // Decided by available height, not by text size.
        //
        // It used to switch on `isAccessibilitySize`, which is a proxy for
        // "does this fit", and the proxy was measured wrong in both directions:
        // an SE and an iPhone 15 differ by 3pt across and 185pt down, and it is
        // the 185 that decides. At the largest text size the fixed furniture
        // needs roughly 1180pt against 852 on an iPhone 15 and 667 on an SE, so
        // it genuinely cannot fit at the top of the range on either. Below that
        // it often can, and every size that fits now keeps the fixed rack.
        //
        // `ViewThatFits` asks the question directly: take the fixed layout if
        // its ideal height fits, otherwise scroll everything. The minimum height
        // on the found list is what makes "fits" mean "fits with a list worth
        // having" rather than "fits with the list crushed to nothing", which is
        // the bug this replaces.
        //
        // **An ended board always scrolls.** It has no controls, so at the
        // accessibility sizes the fixed layout fitted, pinned the meter, the
        // well and the letters, and left the list, the reveal in it, a strip at
        // its minimum height. The fixed layout is there to keep the tiles quick
        // to tap, and an ended board takes no taps (`MissedWordsAtEverySize`).
        Group {
            if endedBoard {
                scrollingFallback
            } else {
                ViewThatFits(in: .vertical) {
                    fixedLayout
                    scrollingFallback
                }
            }
        }
        // The focus and the scroll are for the board ended on this screen, and
        // only that one.
        .onChange(of: model.storageDayIndex) { endedHere = false }
        // The other two ways back, beside the chevron: the swipe from the left
        // edge (`EdgeSwipeBack`), and VoiceOver's two-finger scrub, which is
        // how a VoiceOver user says "back" anywhere in iOS.
        .background(EdgeSwipeBack { showTitle() })
        .accessibilityAction(.escape) { showTitle() }
    }

    /// The rack and controls are fixed furniture; only the list scrolls.
    ///
    /// The touch-down commit is safe here because the rack is not inside a
    /// scroll view, so nothing has to guess whether a finger is tapping or
    /// panning. That is the whole reason this layout is preferred wherever it
    /// fits: it is the one that keeps input responsive.
    private var fixedLayout: some View {
        // Explicit spacing rather than one uniform VStack gap, because the gaps
        // are not all the same job: feedback belongs tight to the well it
        // reports on, and the rack wants less room beneath it than the uniform
        // 12pt was giving it.
        VStack(spacing: 0) {
            header
                // The meter at its full height, always.
                //
                // Without this the meter was compressible, and `ViewThatFits`
                // measured one height and laid out another. It asked whether
                // the furniture fit with the meter at its ideal height, took
                // yes, then squeezed the tier name to "Perfectly..." on one
                // line to make the realised layout hold: a 375 by 812 phone at
                // AX1 and a 420 by 912 phone at AX2, 36 and 42pt shorter than
                // the same meter drawn in the scrolling layout. The layout was
                // being chosen on a height that only held if the meter
                // degraded.
                //
                // Held at its ideal height, the meter costs what it measures,
                // and a smaller list or the scrolling layout is the true
                // consequence. A truncated tier name was already judged
                // broken-looking once: "The full basket" became "Basket full"
                // because it truncated at accessibility-XXXL.
                .fixedSize(horizontal: false, vertical: true)
            // Feedback lives INSIDE the well now, not in a row of its own
            // beneath it. See `ComposingStick`.
            ComposingStick(word: model.composedWord, feedback: wellFeedback,
                               feedbackSeq: model.feedbackSeq, glint: model.glint,
                               onOpen: wellOpens, onSuggest: wellSuggests,
                               spacesRefusals: model.boardDay != nil)
                #if DEBUG
                .modifier(BoardMoveProbe(cardOpen: completionCardOpen))
                #endif
                .padding(.top, 12)
            TypeCase(model: model, commitOnTouchDown: true, hidden: model.startUp)
                .padding(.top, 8)

            if model.startUp {
                // The start: Play and Peach rush where the controls go, and
                // its line under them.
                VStack(spacing: 10) {
                    startChoice
                    StartLine()
                }
                .padding(.top, 8)
            } else {
                Controls(model: model)
                    // 8 rather than 10. Taken off the gap above the block rather
                    // than out of the buttons: the utility pair stands at 46pt
                    // against a 44pt minimum target, so there are two points there
                    // and they are not the two points to spend.
                    .padding(.top, 8)
            }

            scrollingList
                // The floor. Without it the list is the flexible element and
                // absorbs every shortfall, which is how it reached zero height
                // on an SE at xxxLarge while the layout still called itself a
                // fit. With it, a squeeze past this point falls to the
                // scrolling layout instead of silently deleting the list.
                // Ideal as well as minimum, and this is the load-bearing part.
                // A ScrollView proposes its whole content as its ideal height,
                // so the found list offered every word it had, the fixed layout
                // measured as enormous, and ViewThatFits rejected it at every
                // size including the default. Pinning the ideal to the floor
                // makes the question "does the furniture plus a usable list
                // fit", which is the question actually being asked.
                .frame(minHeight: minimumListHeight,
                       idealHeight: minimumListHeight,
                       maxHeight: .infinity)
                .padding(.top, 6)
        }
        .padding(.horizontal, 18)
        .padding(.top, 4)
    }

    /// Everything but the controls scrolls, for when the fixed layout
    /// genuinely cannot fit.
    ///
    /// The rack is inside the scroll view here, so the touch-down commit is off:
    /// `RackScrollTests` measured that forcing it on stops the view scrolling
    /// and inserts a letter. A player in this layout keeps the slower tiles, and
    /// that is now a known cost of a layout that only appears when nothing else
    /// will fit.
    ///
    /// **The controls are pinned to the bottom edge in this layout, and only
    /// in this one.** They used to scroll with everything else, which meant
    /// that wherever this layout was chosen some control started below the
    /// fold: a tester at a larger text size reported CLEAR and the delete glyph
    /// cut off at the bottom edge. Untying the tiles from Dynamic Type brought
    /// the fixed layout back for that tester, but not for everyone. On an
    /// iPhone SE at AX5 the meter, the well and the rack come to about 700pt
    /// of a 667pt screen before any control is counted, so no order of one
    /// scroll can put all four on screen, and the meter is not this layout's to
    /// shrink.
    ///
    /// This is the reverse of the fixed layout's arrangement, where the
    /// controls sit directly under the rack because two testers said that is
    /// where hands are. That argument assumes the rack and the controls can
    /// both be on screen, and here they cannot always be. Given the choice
    /// between the controls scrolling away and the controls staying put, the
    /// most-used targets on the screen stay put. With the rack scrolled up to
    /// meet them, the two sit together again.
    ///
    /// `safeAreaInset` rather than an overlay, so the scroll view knows the
    /// bar is there: the last of the found list scrolls up clear of it instead
    /// of passing underneath.
    private var scrollingFallback: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(spacing: 14) {
                    header
                    ComposingStick(word: model.composedWord, feedback: wellFeedback,
                                   feedbackSeq: model.feedbackSeq, glint: model.glint,
                                   onOpen: wellOpens, onSuggest: wellSuggests,
                                   spacesRefusals: model.boardDay != nil,
                                   slideCancelsTap: false)
                        #if DEBUG
                        .modifier(BoardMoveProbe(cardOpen: completionCardOpen))
                        #endif
                    if endedBoard {
                        EndedLetters(letters: model.rackOrder.map { model.tiles[$0].letter })
                    } else {
                        TypeCase(model: model, commitOnTouchDown: false, hidden: model.startUp)
                    }
                    // The start's line scrolls with the tiles; its buttons pin
                    // where the controls do.
                    if model.startUp { StartLine() }
                    foundList
                }
                .padding(.horizontal, 18)
                .padding(.vertical, 8)
            }
            // The reveal appears above the key, where the list ends, and is
            // brought into view with its heading at the top, once its layout
            // is in.
            .task(id: revealWanted) {
                guard revealWanted else { return }
                try? await Task.sleep(for: .milliseconds(150))
                withAnimation(reduceMotion ? nil : .easeOut(duration: 0.3)) {
                    proxy.scrollTo(MissedSection.headingID, anchor: .top)
                }
                revealWanted = false
            }
            #if DEBUG
            .modifier(ScrollToMissed(proxy: proxy))
            #endif
        }
        // So content past the fold can be screenshotted. Without it the whole
        // screen is one scroll view at these sizes, simctl cannot scroll, and
        // anything below the fold could only be reasoned about.
        .modifier(DebugScrollAnchor())
        .safeAreaInset(edge: .bottom, spacing: 0) {
            // An ended board has no controls: none of them would do anything.
            // The start's buttons come first (`endedBoard`).
            if !endedBoard {
                Group {
                    if model.startUp { startChoice } else { Controls(model: model) }
                }
                    .padding(.horizontal, 18)
                    .padding(.vertical, 8)
                    // The page's own foot colour, carried through the home
                    // indicator, so the bar reads as the bottom of the page
                    // rather than as a panel laid over it.
                    .background(Cute.pageFoot.ignoresSafeArea(edges: .bottom))
            }
        }
    }

    /// The basket's board, ended, with no run on it and the start gone. **The
    /// start comes first:** today's board ended while today's run is still to
    /// play opens on the start, with its blank tiles, Play and Peach rush, as
    /// any day does, and Play opens the ended board.
    private var endedBoard: Bool { model.boardEnded && model.run == nil && !model.startUp }

    /// The well's line: the start's while it's up, an ended board's, otherwise
    /// the board's.
    private var wellFeedback: GameModel.Feedback {
        if model.startUp { return .rejected(Vocabulary.startReady) }
        if endedBoard { return .rejected(Vocabulary.missedWell) }
        return model.feedback
    }

    /// The start's two buttons, the title's own: Play shows today's letters
    /// and today's run goes, with End's question first over a run waiting,
    /// and Peach rush opens the run.
    private var startChoice: some View {
        StartChoice(model: model, onPlay: { playToday() }, onRush: { rushToday() })
    }

    /// The tier meter, and nothing else.
    ///
    /// **The wordmark is gone from the play screen**, and the `VStack` that held
    /// it went with it rather than being left behind with one child. That second
    /// half is the load-bearing half: a `VStack(spacing: 8)` with a single child
    /// still allocates nothing visible but reads as a container that wants a
    /// sibling, and the 8pt only comes back because the stack itself is gone.
    /// Measured at 34.67pt returned on an iPhone 13 at default text size, 26.67
    /// of wordmark and 8 of spacing; leaving the stack in place would have
    /// quietly returned 26.67 and looked like the same change.
    ///
    /// The argument for cutting it was already written one level up, in `game`:
    /// an app is already open, already named on the home screen, already the
    /// thing that was tapped. The kicker went for that reason in an earlier
    /// pass and the wordmark stayed on the grounds that it was small. Small is
    /// not free on the one screen that has to hold everything at once, and this
    /// is the cheapest 35pt on it.
    ///
    /// The mark is not lost from the app. `PeachMark` and the subline are on
    /// the splash, which is where a name belongs: once per session, at the
    /// moment the app is announcing itself, rather than permanently above a
    /// board being played.
    private var header: some View {
        Group {
            if let standing = model.standing {
                TierMeterView(
                    standing: standing,
                    streak: model.streak,
                    // Nil for the live daily, so the caption keeps the streak.
                    archiveDate: model.isArchiveBoard ? model.boardDate : nil,
                    onHome: { showTitle() },
                    onOpenArchive: { openArchive() },
                    // Today's board, on the start while the run is offered
                    // or waiting, where its Play asks End's question.
                    onReturnToToday: { Task { await model.returnToToday() } },
                    widestScore: model.widestScore,
                    homeFocus: $boardTopFocused
                )
                #if DEBUG
                .modifier(TopRowProbe(standing: standing, streak: model.streak,
                                      archiveDate: model.isArchiveBoard ? model.boardDate : nil,
                                      widestScore: model.widestScore,
                                      real: $topRowReal, bare: $topRowBare))
                #endif
            }
        }
    }

    /// What a tap on the well's line does: open its find's card, while the
    /// line reports one. See `GameModel.revealWellFind`.
    private var wellOpens: (() -> Void)? {
        model.wellFind == nil ? nil : { model.revealWellFind() }
    }

    /// What the well's flag does: ask to suggest the refused word. Nil, and so
    /// no flag, for any line but the refusal of a word the list doesn't have,
    /// for a word this phone has already suggested, with 50 flags waiting, and
    /// with no board.
    private var wellSuggests: (() -> Void)? {
        guard let word = model.refusedWord, model.boardDay != nil else { return nil }
        let store = WordFlags.store
        guard !store.isFull,
              !store.list.contains(where: { $0.word == word && $0.reason == .shouldCount })
        else { return nil }
        return { suggesting = word }
    }

    /// The boards, by day, on which VoiceOver has been told where the refused
    /// word's flag is since the app opened. See `wellLineSpoken(_:)`.
    @State private var flagHintBoards: Set<String> = []

    /// What VoiceOver hears for the well's line: the line, and on the board's
    /// first refusal that offers the flag, where the flag is (Antoine, 13
    /// December). A player who picks with Pick word stays on Pick word, about
    /// ten swipes from the flag. Only where the flag is offered, so never in
    /// a run, whose well has none, nor for a word this phone has already
    /// suggested. Once a board each time the app opens; the screen and the
    /// well's own label keep the line alone.
    private func wellLineSpoken(_ line: WellLine) -> String {
        guard case .refused = model.feedback, model.run == nil, wellSuggests != nil,
              let day = model.boardDay, !flagHintBoards.contains(day)
        else { return line.spoken }
        flagHintBoards.insert(day)
        return line.spoken + " " + FlagCopy.suggestHint
    }

    /// Only the popup's Suggest makes the flag. The confirmation comes once
    /// the send has answered, so the line never says saved while it's on its
    /// way, and only while that refusal is still the line (`suggested`).
    private func suggest(_ word: String) {
        guard let day = model.boardDay else { return }
        Task {
            let store = WordFlags.store
            guard await store.flag(word: word, reason: .shouldCount, day: day) == .made else { return }
            let flag = store.list.first { $0.word == word && $0.reason == .shouldCount }
            model.suggested(word, sent: flag?.state == .sent)
        }
    }

    /// Share for the two cards that open for the big finds: the found list's
    /// own control, built from the very values `foundList` builds its Share
    /// from, so a card shares what the list would at that moment. Nil until
    /// there is a board, as the list itself is.
    private var cardShare: ShareSummaryButton? {
        guard let puzzle = model.puzzle, let standing = model.standing else { return nil }
        return ShareSummaryButton(puzzle: puzzle, found: model.found,
                                  standing: standing, boardDate: model.boardDate)
    }

    private var foundList: some View {
        Group {
            if let puzzle = model.puzzle, let standing = model.standing {
                FoundListView(puzzle: puzzle, found: model.found,
                              standing: standing, boardDate: model.boardDate,
                              definitions: model.definitions,
                              provenance: model.glossProvenance,
                              glint: model.glint,
                              missed: model.missedWords,
                              onEnd: model.offersEnd ? { askingToEnd = true } : nil,
                              onMissed: { model.revealMissed($0) },
                              endedHere: endedHere) { word in
                    model.revealFound(word)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        // The question before the board ends: the system alert, as End's
        // question is, with Cancel as the default. Its button is plain, not
        // red (decided 10 December 2026).
        .alert(Vocabulary.missedTitle, isPresented: $askingToEnd) {
            Button(Vocabulary.missedButton) {
                model.endBoard()
                endedHere = model.boardEnded
                revealWanted = model.boardEnded
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text(Vocabulary.missedMessage(rank: model.rankName, pastDay: model.isArchiveBoard))
        }
        #if DEBUG
        // `-askEndBoard 1` opens the question, for the pictures.
        .task {
            guard UserDefaults.standard.bool(forKey: "askEndBoard"), model.offersEnd else { return }
            try? await Task.sleep(for: .seconds(2))
            askingToEnd = true
        }
        #endif
    }

    /// **The status row is no longer pinned, and that reverses Bea's own
    /// earlier feedback rather than overruling it.**
    ///
    /// She asked for it pinned because she missed it when it scrolled away, and
    /// that was a correction to a call made without her. What changed is the
    /// list rather than the preference. It was about 160pt then, sitting
    /// between the rack and the controls; it is 257pt now and bleeds to the
    /// screen edge, so scrolling to the counts costs less than it did.
    ///
    /// It moved because she asked for something else that this was in the way
    /// of: "I don't feel as accomplished on the app as I do on web when I can't
    /// see my counts until I share them", and a goal that someone moving
    /// between the two surfaces recognises where everything is. The web keeps
    /// the heading, the counts, the best word and Share together above the
    /// groups. Splitting the counts out to pin them was the app's own
    /// invention, and it is what made the block unrecognisable.
    ///
    /// The same shape as the control reorder: both arrangements are hers, and
    /// the axis changed rather than the taste.
    ///
    /// The argument the old note made still holds and is now made one level
    /// down, in `FoundSummary` and in the found list's header: a control or a
    /// row that appears with the first find is a row whose height arrives late,
    /// so the zeros still print and Share is still invisible rather than
    /// absent.

    /// The scrolling list, with its boundaries faded.
    ///
    /// A plain ScrollView clips its content at a hard edge, so mid-scroll a
    /// group header was sliced through the middle of its text: top half gone,
    /// bottom half sitting against the background. That reads as broken rather
    /// than as scrolled.
    ///
    /// Two fixes were available: start the scroll region below the rack so
    /// nothing ever passes under it, or fade the content out as it reaches the
    /// boundary. **The fade wins**, because the region already starts below the
    /// rack: the slicing is the ScrollView's own edge, not the rack overlapping
    /// it, so moving things would not have helped. A fade is also the native
    /// treatment and it keeps the signal that there is more above, which a hard
    /// edge with nothing cut off would lose.
    ///
    /// The gradient is opaque through the middle and only eats the outer few
    /// points, so it never dims content that is fully in view.
    ///
    /// **This is now the bottom-most view, and that is worth a number rather
    /// than a shrug.** Moving the controls up under the rack does not change
    /// how much furniture there is, so the list was expected to measure exactly
    /// the same and on an iPhone SE it did: 107.5 / 84.5 / 63.5 at L, XL and
    /// XXL, unchanged to the hundredth of a point.
    ///
    /// **Those three numbers stopped being true, and are kept as history rather
    /// than as measurements.** Re-measured on 2026-09-06, before the summary was
    /// unpinned, the same phone read 97.50 at L, 73.50 at XL, and the fallback
    /// at XXL: about 10pt shorter at the two sizes that still fitted, and one
    /// cell already over the line the note was written to protect. Something in
    /// the intervening week cost that 10pt and it has not been established
    /// what; it is filed as its own investigation rather than guessed at here.
    ///
    /// Recorded because a number in a comment that describes something which
    /// stopped being true is worse than no number: it is trusted at exactly the
    /// moment it is wrong, which is the failure this project has spent a month
    /// cataloguing.
    ///
    /// On an iPhone 13 the frame gained **34.00pt at every size**, and the 34
    /// is not a coincidence: it is the bottom safe-area inset. A scroll view
    /// sitting at the bottom edge extends its frame through the home indicator,
    /// which is the native treatment and the reason a list runs to the edge of
    /// the screen rather than stopping short of it. The controls could never
    /// claim that region, because a button under the home indicator is a button
    /// competing with a system gesture.
    ///
    /// **That 34pt is not 34pt of words, and the frame measurement cannot tell
    /// you so.** Extending through the inset comes with a matching bottom
    /// content inset, so the visible content window is exactly what it was.
    /// Screenshotted before and after at the same seed on the same phone: both
    /// end on the same last row, `7 letters / destine entries / also found`.
    /// **Zero additional rows are readable at rest.** What actually changed is
    /// that the list bleeds to the screen edge instead of stopping above a row
    /// of buttons, which is a better treatment and is not a density win.
    ///
    /// Written down because "the list gets everything below the controls"
    /// sounds like it should be worth the controls' height; because a frame
    /// that measures 34pt taller looks like it settles the question and does
    /// not; and because the answer on any phone with a home button is zero
    /// either way. The layout is height-neutral by construction. This is the
    /// one edge effect on top of it, and it is cosmetic.
    ///
    /// **Measured again on 2026-08-29, after Bea reported dead space at the
    /// bottom of the screen.** The question that measurement could not answer
    /// is what the bottom of the screen actually looks like at a given list
    /// length, so this is that, taken off screenshots rather than off frames.
    ///
    /// Space below the last row of content, to the bottom safe area:
    ///
    ///   iPhone 16 Pro   empty board      26.0pt
    ///                   12 words         31.0pt
    ///                   40 words         31.0pt
    ///                   near-complete    31.3pt
    ///   iPhone SE 3     empty board       0.5pt
    ///                   near-complete     0.5pt
    ///
    /// So it does not vary with list length, on either phone, and it is not
    /// dead space: it is the bottom safe-area inset on the phone that has one
    /// and nothing at all on the phone that does not. A fresh board and a
    /// near-complete board end in the same place, because the colophon rides at
    /// the foot of the list and fills what a short list would otherwise leave.
    ///
    /// **The colophon is one line since 22 October 2026,** the dedication, its
    /// credits and links moved to Settings, so it fills about 125pt less. Shot
    /// that day at L, an empty board's list still runs past its own height on
    /// an iPhone SE and on an iPhone 17: it scrolls, the key and "for Bea" are
    /// its foot, and the bottom of the screen shows the list, not a gap. The
    /// pictures are in the report Peach 1.1 Notes On The First Build.
    ///
    /// One measurement worth not repeating: the largest continuous band of
    /// blank pixels below the rack is 46pt, which looks like a finding and is
    /// not. It sits between the label of the top control row and the label of
    /// the bottom one, so it is the lower half of one pill, the 7pt between the
    /// rows, and the upper half of the next. Intra-component whitespace, not a
    /// gap in the layout.
    ///
    /// **The current matrix, after the summary left the fixed furniture.**
    /// Measured on an iPhone SE 3 on 2026-09-06 by `LayoutBudget.testSweep`:
    ///
    ///   L      FIXED  150.00      XXXL             FIXED  86.50
    ///   XL     FIXED  130.50      AccessibilityM   fallback
    ///   XXL    FIXED  113.00      AccessibilityXXXL fallback
    ///
    /// Unpinning gave the list roughly 55pt at every size, because the summary
    /// stopped being furniture the fixed layout had to fit around. XXL and XXXL
    /// came back from the fallback with it, so the cell that had already
    /// crossed the line is inside it again by a wide margin.
    private var scrollingList: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // Padding inside the scrolled content, so at rest the fade eats
                // this rather than the first row. Without it the summary line
                // sat inside the gradient and rendered dimmed while fully in
                // view.
                foundList.padding(.vertical, 16)
            }
            #if DEBUG
            .modifier(ScrollToMissed(proxy: proxy))
            #endif
        }
        .scrollIndicators(.hidden)
        // Debug only: anchoring to the bottom shows the scrolled state, which
        // is the only state the clipping bug appears in and the only way to see
        // it without a gesture, since simctl cannot scroll.
        .modifier(DebugScrollAnchor())
        .frame(maxHeight: .infinity)
        .mask(alignment: .center) {
            LinearGradient(
                // The fade band is kept smaller than the 16pt content padding
                // above, so at rest it falls entirely inside the padding and
                // never dims a row that is fully in view. Mid-scroll it is what
                // content dissolves into instead of being sliced.
                stops: [
                    .init(color: .clear, location: 0),
                    .init(color: .black, location: 0.032),
                    .init(color: .black, location: 0.95),
                    .init(color: .clear, location: 1),
                ],
                startPoint: .top,
                endPoint: .bottom
            )
        }
    }
}

/// The title's crossfade, which stops taking taps the moment it starts to go.
///
/// **`.opacity` alone left a leaving title on top and taking taps** for the
/// whole fade, so the way back tapped in that quarter second did nothing: CI's
/// runner tapped it 0.12s after the board appeared, and the title never came
/// back. Hit testing is not animated, so it switches off as the title starts
/// to leave and on as it starts to arrive, while the opacity fades.
private struct TitleFade: ViewModifier {
    let shown: Bool

    func body(content: Content) -> some View {
        content.opacity(shown ? 1 : 0).allowsHitTesting(shown)
    }
}

/// Anchors the found list to its bottom when `-scrollBottom 1` is passed, so
/// the scrolled state can be screenshotted. Debug builds only, and a no-op
/// everywhere else.
private struct DebugScrollAnchor: ViewModifier {
    func body(content: Content) -> some View {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "scrollBottom") {
            content.defaultScrollAnchor(.bottom)
        } else {
            content
        }
        #else
        content
        #endif
    }
}

// MARK: - Compose well

/// The stick: the letters placed so far, in order, **and the feedback line**.
///
/// One fixed height for every state, so the rack never shifts when the first
/// letter lands. That is why the web pins it too.
///
/// **The message used to have a row of its own directly beneath this one, and
/// that row is what paid for the found list.** It cost 21pt of reserved height
/// plus a 6pt gap, 27pt at default text size on an iPhone 13 and 31pt at XXL,
/// for a slot that is empty most of the time. The list is the only flexible
/// element on this screen, so every point that row held was a point the list
/// did not get.
///
/// **The reserved-height discipline is not merely carried across, it gets
/// stronger.** `MessageLine` reserved an exact 21pt so a two-line rejection
/// could not push the rack down mid-play; `MessageLineShove` exists because
/// that shove was real and was measured. Here the container is a fixed 58pt
/// well that was already fixed for its own reasons, so no string can change any
/// height at all. Reserving was a promise a frame had to keep. This is a
/// promise the layout cannot break.
///
/// **Three states, one slot, and the composed word wins.** Letters if there are
/// letters, otherwise the message, otherwise the placeholder. The well is the
/// composing surface and a slot holds one thing, so the question is only which
/// thing, and the answer is whatever the player is doing right now rather than
/// what they did last.
///
/// That is why `GameModel.addTile` clears the feedback when a tile lands. The
/// alternative was to leave the model's value set and merely hide it, which
/// looks equivalent and is not: deleting back to an empty well would bring a
/// stale rejection back, an answer to a question nobody had asked. Clearing on
/// the first letter is the same event the player already experiences as
/// starting over.
///
/// **The web keeps its message visible while composing, and that parity is
/// deliberately not carried.** It can afford to because its message has a row
/// of its own, and it can afford the row because the web is a page where
/// nothing is pinned and the found list has no ceiling to run out of. That row
/// is exactly what is being reclaimed here, so the reason the web's behaviour
/// works is the reason it does not port. Same discipline as `RungSheet`: the
/// reasoning carries over, the constraint does not.
///
/// **Two lines rather than one, which the old row could not afford.**
/// `MessageLine` was `lineLimit(1)` with a 0.6 floor and recorded two strings
/// that still truncate at AX5. A fixed 58pt box fits two 15pt lines with room
/// to spare, so those strings get a second line instead of an ellipsis, and it
/// costs nothing because the box cannot grow either way.
///
/// The announcement still comes from `ContentView.body`, not from here, for the
/// same reason it never came from `MessageLine`: this view is instantiated
/// twice, once per arm of the `ViewThatFits`, and the root exactly once.
struct ComposingStick: View {
    /// Read so the slanted face is sized, and redrawn, with the text size
    /// (`CuteFont.bodyOblique`).
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let word: String
    var feedback: GameModel.Feedback = .none
    /// Bumped on every resolved guess, so a rejection can be told from the same
    /// rejection again.
    ///
    /// The tone alone is not enough: rejecting the same word twice produces an
    /// equal `feedback` value, which is not a change and so animates nothing.
    /// The web had exactly this bug and fixed it by making its tone attribute
    /// round-trip, so a rejection, a tile, then a second rejection replays the
    /// shake. This is the same fix in the shape this app already had lying
    /// around for the spoken announcement.
    var feedbackSeq: Int = 0
    /// A new Mythic find's glint, from the model. See `GameModel.glint`.
    var glint: GameModel.Glint? = nil
    /// What a tap on the line does: open its find's card, the one the find's
    /// chip opens. Nil while the line reports no find, so the placeholder, a
    /// rejection and the letters being picked are not buttons at all. See
    /// `GameModel.revealWellFind`.
    var onOpen: (() -> Void)? = nil
    /// What the refused word's flag does: ask to suggest it. Nil, and so no
    /// flag, for every other line. See `ContentView.wellSuggests`.
    var onSuggest: (() -> Void)? = nil
    /// Whether a refusal keeps the flag's space clear on both sides: on a
    /// board, where the flag can be offered, and so not in Peach rush, which
    /// has none. See `flagSpace`.
    var spacesRefusals = false
    #if DEBUG
    /// `-exposeWellLine 1`: the line, its words' frame and the flag's, for
    /// `RefusedWordFlag`. See `WellProbe`.
    @State private var probe = WellProbe()
    #endif
    /// Whether a slide cancels a tap on the line, which the fixed layout
    /// needs and the scrolling one must not have. See `LineTap`.
    var slideCancelsTap = true
    @ScaledMetric(relativeTo: .title) private var height: CGFloat = 58

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var shake: CGFloat = 0

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Cute.cardRadius, style: .continuous)
    }

    /// The glint's count when this line is the Mythic find that set it, so
    /// its mark glints with the found list's; nil for every other line.
    ///
    /// **The line's own find, not just a glint that is set.** The model keeps
    /// the glint a moment past its sweep, and a Rare find made inside that
    /// moment shows its own mark here, freshly drawn, which a glint keyed on
    /// the model alone would play over.
    private var glintSeq: Int? {
        guard case .accepted(let word, _, .mythic) = feedback,
              let glint, glint.word == word else { return nil }
        return glint.seq
    }

    /// The line a tap opens a card from: a find's, while it shows. Nil for
    /// the placeholder, a rejection and the letters being picked.
    private var opensCard: WellLine? {
        guard word.isEmpty, onOpen != nil else { return nil }
        return feedback.line
    }

    /// Inherited from `MessageLine` unchanged: a find is the accent, an
    /// off-page find the discovery purple, a rejection the faint ink that says
    /// "nothing happened" without shouting about it.
    private var tint: Color {
        switch feedback {
        case .none: Cute.inkFaint
        case .accepted(_, _, let rung): rung == .set ? Cute.accent : Cute.discovery
        case .sourceFound: Cute.accent
        case .rejected, .refused: Cute.inkFaint
        case .suggested: Cute.accent
        }
    }

    /// The line itself, the mark and the words.
    private func lineView(_ line: WellLine) -> some View {
        // An Uncommon, Rare or Mythic find leads with the found list's
        // mark for its rarity, in its colour: `❖ tel, 5 points`.
        //
        // **Beside the text, not inside it,** so the mark stays with
        // the word on every line count: when the line wraps, the text
        // wraps in its own column and the mark stays at the first
        // line's baseline. The text keeps the width first, so if
        // the line has to give way, the word and its points shrink to
        // fit before the mark could push them.
        //
        // **Leading when there is a mark.** Centred, a wrapped
        // "reseaus, / 15 points" set the shorter first line in from
        // its mark, a gap at AX5 on both phones. Leading, the word
        // starts at its mark on every line count.
        HStack(alignment: .firstTextBaseline, spacing: 5) {
            if let rung = line.mark {
                RarityMark(category: WordCategory(rung),
                           size: 13, relativeTo: .callout)
                    .glinting(glintSeq, in: "well")
            }
            Text(line.shown)
                .font(CuteFont.body(15, relativeTo: .callout))
                .foregroundStyle(tint)
                .multilineTextAlignment(line.mark == nil ? .center : .leading)
                // Two lines, and the same 0.6 floor the row used.
                // Dropping the floor further would put a 24pt glyph in
                // front of someone who asked for 43, which looks like
                // it worked.
                .lineLimit(2)
                .minimumScaleFactor(0.6)
                .layoutPriority(1)
                .probingWholeText("wellLine", line.shown, floor: 0.6) {
                    Text($0).font(CuteFont.body(15, relativeTo: .callout))
                }
                #if DEBUG
                .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("well")) } action: { probe.line = $0 }
                #endif
        }
        // The well is full content width, so this keeps nearly all of
        // the width the row had: 330pt of 354 on a 390pt phone against
        // the row's 354, bought back several times over by the second
        // line.
        //
        // **A board's refusal keeps the flag's space clear on both
        // sides** (Antoine, 14 December). It names its word, so it's
        // longer, and with the same space empty on the left as the flag
        // takes on the right, the words centre in the whole well, not in
        // the room left of the flag, and a long word never reaches it.
        // With the flag or without it, as for a word already suggested,
        // so the refusal never moves when the flag comes or goes
        // (Antoine, 21 November).
        .padding(.horizontal, keepsFlagSpace ? Self.flagSpace : 12)
    }

    /// The flag's space at the well's trailing edge: its 44-point target,
    /// the 4 points between that and the edge, and 8 more between the
    /// target and the words, so even a glyph at its 44-point cap has room
    /// on both sides.
    static let flagSpace: CGFloat = 44 + 4 + 8

    /// Whether the line is a refusal on a board, which keeps the flag's
    /// space clear on both sides. See `spacesRefusals`.
    private var keepsFlagSpace: Bool {
        guard spacesRefusals, case .refused = feedback else { return false }
        return true
    }

    /// The refused word's flag as it's drawn: the card flag's glyph, in the
    /// refusal's colour, which grows with the text and stops at 44, in its
    /// 44-point square. It shakes with the well. What's tapped is
    /// `suggestControl`, over it.
    private var suggestGlyph: some View {
        FlagIcon()
            .foregroundStyle(tint)
            #if DEBUG
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("well")) } action: { probe.glyph = $0 }
            #endif
            .frame(width: 44, height: 44)
            #if DEBUG
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .named("well")) } action: { probe.target = $0 }
            .onDisappear { probe.target = nil; probe.glyph = nil }
            #endif
            .padding(.trailing, 4)
    }

    /// The flag as a control: a clear 44-point target laid over the glyph,
    /// outside the well's one element, so VoiceOver meets it after the
    /// refusal and Voice Control can tap it by its name. As an action on the
    /// well, which it was until 1.6, Voice Control couldn't reach it. Its
    /// glyph stops at 44 points, so a long press shows its name large (fix 14).
    private func suggestControl(_ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Color.clear
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .padding(.trailing, 4)
        .accessibilityLabel(FlagCopy.suggestLabel)
        .accessibilityShowsLargeContentViewer { Text(FlagCopy.suggestLabel) }
        .accessibilityIdentifier("SuggestFlag")
    }

    var body: some View {
        ZStack {
            shape.fill(Cute.paperDeep)
            shape.stroke(Cute.tileEdge, lineWidth: 1)

            if word.isEmpty, let line = feedback.line {
                if let onOpen {
                    // A find's line opens its card, as its chip does. The
                    // whole well is the target, so it is far past 44pt at
                    // every size and the well has not grown to make it. A
                    // press dims the line as it dims a chip, and the well's
                    // paper stays put.
                    let button = Button(action: onOpen) {
                        lineView(line)
                            .frame(maxWidth: .infinity, maxHeight: .infinity)
                            .contentShape(shape)
                    }
                    if slideCancelsTap {
                        button.buttonStyle(LineTap())
                    } else {
                        button.buttonStyle(.plain)
                    }
                } else {
                    lineView(line)
                }
            } else if word.isEmpty {
                // Obliqued, not `.italic()`. The web sets `.stick__empty` in
                // italic and this line claimed to match it for months while
                // rendering upright, because Nunito ships no italic face for
                // `.italic()` to select. See `CuteFont.bodyOblique`.
                //
                // Two lines and the 0.6 floor, as the line after a find has.
                // With neither, the fixed well cut it to "Pick letters to m…"
                // at AX5, and "Pick letters to…" on the SE, since one line of
                // that size was all its height left room for.
                Text(Vocabulary.inputPlaceholder)
                    .font(CuteFont.bodyOblique(15, relativeTo: .subheadline, at: dynamicTypeSize))
                    .tracking(0.6)
                    .foregroundStyle(Cute.inkFaint)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)
                    .minimumScaleFactor(0.6)
                    .probingWholeText("well", Vocabulary.inputPlaceholder, floor: 0.6) {
                        Text($0).font(CuteFont.bodyOblique(15, relativeTo: .subheadline, at: dynamicTypeSize)).tracking(0.6)
                    }
                    .padding(.horizontal, 12)
            } else {
                HStack(spacing: 4) {
                    ForEach(Array(word.enumerated()), id: \.offset) { _, letter in
                        Text(String(letter))
                            .font(CuteFont.display(28, relativeTo: .title))
                            .foregroundStyle(Cute.ink)
                    }
                }
                .padding(.horizontal, 10)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
            }

            // The refused word's flag, over the well's trailing edge: a layer
            // of its own in the well, never a part of the line's layout, so
            // the refusal is drawn exactly as it is with no flag (Antoine, 21
            // November), centred between two equal spaces, the flag's and an
            // empty one as wide (14 December). See `flagSpace`.
            if onSuggest != nil {
                suggestGlyph
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .trailing)
                    .accessibilityHidden(true)
            }
        }
        // The well's own points, which `WellProbe` reports in: the shake
        // below moves the whole well, so a frame in here holds still through it.
        .coordinateSpace(.named("well"))
        .frame(height: height)
        #if DEBUG
        .onGeometryChange(for: CGRect.self) { CGRect(origin: .zero, size: $0.size) } action: { probe.bounds = $0 }
        #endif
        // The rejection nudge, ported from the web, where Bea called it
        // delightful and asked for it here.
        //
        // **Web values rather than this app's existing ones, on purpose.** The
        // tiles already shake, at travel 4 over three cycles in 0.22s, which is
        // a fast buzz and reads as a refusal: that tile cannot be picked. The
        // web's `nudge` is one out-and-back of 5px over 0.32s, which reads as a
        // headshake: that word is not a word. They are different events and
        // they are allowed to feel different, so this matches the thing being
        // ported rather than the nearest thing already here.
        //
        // **Keyed on the counter, not on the tone, and that is not what the
        // web's markup looks like.** There, `.stick[data-tone='error']` drives
        // the shake straight off the attribute, so reading the web today and
        // copying its shape gives you a version keyed on the tone.
        //
        // That version is broken and the web only recently stopped being it.
        // The same word rejected twice sets an equal value, which is not a
        // change and so animates nothing: the shake fires once and then goes
        // quiet exactly when someone is retrying. The web fixed it by making
        // the attribute round-trip, and this app already had a counter for the
        // spoken announcement, which is the same fix in the shape that was
        // already here.
        //
        // Written down because copying what the web does now, without knowing
        // it was wrong until recently, is the obvious way to reintroduce it.
        // See `feedbackSeq`.
        .modifier(ShakeEffect(travel: 5, cycles: 1, animatableData: shake))
        .onChange(of: feedbackSeq) {
            guard feedback.isRefusal, !reduceMotion else { return }
            shake = 0
            withAnimation(.easeOut(duration: 0.32)) { shake = 1 }
        }
        .cuteSlab(shape, color: Cute.rule, y: 6)
        // `children: .ignore`, so the message inside is not a second element to
        // swipe past. It is already spoken, as an announcement posted the
        // moment it lands, and this label deliberately does not repeat it:
        // hearing every rejection twice, once when it happens and again on the
        // next swipe, is what the old row's `accessibilityHidden(true)` was
        // avoiding. The label describes the composing state, which is what this
        // element is.
        //
        // **While the line reports a find, the well is that find's button,**
        // named by what the announcement said, without its closing period,
        // and hinted as a chip is. It is the same element throughout, changing
        // its label and its trait rather than a button appearing inside it,
        // and nothing moves VoiceOver's focus to it, so the find is still
        // heard once, as it lands. A player who swipes to the well now finds a
        // control there, and the explicit action is what a double tap runs,
        // since the button inside is one of the children ignored.
        //
        // **The action is always there, and the trait says whether it does
        // anything.** An action makes the element a button to VoiceOver, so
        // the trait is taken off again whenever there is no card to open.
        // Attaching the action only with a card was tried and was worse:
        // switching it on with a Mythic find rebuilt the well, and TEL's
        // mark glinted twice (`MythicGlint`).
        .accessibilityElement(children: .ignore)
        // With nothing picked it says the line it shows, a rejection or why
        // a run's letters are hidden, and only the bare placeholder is "No
        // letters picked yet" (vault, `reports/2026-11-25 Accessibility
        // Labels.md`, finding 1).
        // Voice Control knows a find's line by its word too (fix 6).
        .spokenName(opensCard.map(\.name) ?? (word.isEmpty
            ? feedback.line?.spoken ?? "No letters picked yet"
            : "Picked so far: \(word.map(String.init).joined(separator: " "))"),
            shown: opensCard?.word ?? "")
        .accessibilityHint(opensCard == nil ? "" : WordChip.hint)
        .accessibilityAction { if opensCard != nil { onOpen?() } }
        #if DEBUG
        .accessibilityValue(WellProbe.exposed ? probe.text(shown: word.isEmpty ? feedback.line?.shown : nil) : "")
        #endif
        .accessibilityAddTraits(opensCard == nil ? [] : .isButton)
        .accessibilityRemoveTraits(opensCard == nil ? .isButton : [])
        // So a test can find the well whatever it is showing.
        .accessibilityIdentifier("ComposingWell")
        // The refused word's flag, as a control of its own after the well.
        // It doesn't shake: only the glyph, drawn in the well, does.
        //
        // **After the well, by its sort priority, in a container of the two.**
        // Left to itself, VoiceOver met an overlay's control before the view
        // it's laid over, even with its frame starting lower, so the flag came
        // before the refusal it's for. A priority on its own would rank it
        // against the whole board, so the well and its flag are a container,
        // and inside it the flag comes last.
        .overlay(alignment: .trailing) {
            if let onSuggest {
                suggestControl(onSuggest)
                    .accessibilitySortPriority(-1)
            }
        }
        .accessibilityElement(children: .contain)
    }
}

#if DEBUG
/// `-exposeWellLine 1`: what the well shows, where the words of its line are,
/// and where the refused word's flag and its glyph are, in the well's own
/// points, with the well's own bounds, as the well's accessibility value.
/// Its own, since XCUITest rounds an element's frame out to whole points. In the well's points, not the
/// window's, because the refusal's shake moves the well, and a frame read
/// mid-shake would say the words had moved. The well ignores its children
/// for VoiceOver, so this is the only way a UI test can measure them.
struct WellProbe {
    static let exposed = UserDefaults.standard.bool(forKey: "exposeWellLine")
    var line: CGRect?
    var target: CGRect?
    var glyph: CGRect?
    var bounds: CGRect?

    func text(shown: String?) -> String {
        func r(_ f: CGRect) -> String {
            [f.minX, f.minY, f.width, f.height].map { String(format: "%.2f", $0) }.joined(separator: ",")
        }
        var parts: [String] = []
        if let shown { parts.append("shown=\(shown)") }
        if let line, shown != nil { parts.append("line=\(r(line))") }
        if let target { parts.append("target=\(r(target))") }
        if let glyph { parts.append("glyph=\(r(glyph))") }
        if let bounds { parts.append("well=\(r(bounds))") }
        return parts.joined(separator: "|")
    }
}
#endif

/// How far a pressed line dims: the found list's chips' own press, so the two
/// read as one idea. `.plain` draws a chip at 0.75 while it is held, measured
/// off a held chip on 26 October 2026, alike in all three channels.
private let linePressedOpacity = 0.75

/// The well's line as a button in the fixed layout: a chip's press, and a tap
/// that a slide cancels.
///
/// **A slide off the line opens nothing.** `Button` fires on a lift well
/// outside itself, the system's allowance for a thumb that drifts, and the
/// rack's first row sits 8pt under the well, inside that reach. So with a
/// plain button, a fast stroke from the line into the rack opened the find's
/// card mid-play, with the finger on a tile. Here a touch that strays more
/// than a tap's allowance, 10pt, is not a tap, wherever it lifts.
///
/// **The fixed layout only.** In the scrolling layout the well is inside the
/// page's scroll view, which already cancels a plain button on a drag, and a
/// gesture of this kind there would stop the page scrolling from the well,
/// as `RackScrollTests` measured for the rack. See `TypeCase`.
private struct LineTap: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Press(configuration: configuration)
    }

    private struct Press: View {
        let configuration: Configuration
        /// Where this stroke began, so a new stroke clears `strayed`, even
        /// after one the system cancelled before it could end.
        @State private var start: CGPoint?
        @State private var strayed = false
        @State private var pressed = false
        private static let allowance: CGFloat = 10

        private static func travel(_ stroke: DragGesture.Value) -> CGFloat {
            hypot(stroke.translation.width, stroke.translation.height)
        }

        var body: some View {
            configuration.label
                .opacity(pressed ? linePressedOpacity : 1)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { stroke in
                            if stroke.startLocation != start {
                                start = stroke.startLocation
                                strayed = false
                            }
                            if Self.travel(stroke) > Self.allowance { strayed = true }
                            pressed = !strayed
                        }
                        .onEnded { stroke in
                            let tap = !strayed && Self.travel(stroke) <= Self.allowance
                            pressed = false
                            start = nil
                            if tap { configuration.trigger() }
                        }
                )
        }
    }
}

// MARK: - Rack

/// The rack. Each tile is a real button; a placed tile is disabled.
///
/// **Fixed columns, not adaptive.** The rack is always exactly eight tiles, and
/// `.adaptive` means "fit as many as fit", which is for collections of unknown
/// size. It negotiated, and it negotiated wrong: `@ScaledMetric` inflates the
/// minimum width, so on a 390pt phone at anything above the default text size a
/// fourth column stopped fitting and the rack split 3, 3, 2.
///
/// A fixed count makes that unrepresentable. Four columns, 4+4, at every text
/// size, which is the only shape this can produce. The web does the same thing
/// deliberately: four columns on phone, eight on desktop, never negotiated.
///
/// Adaptive is still right for the found-word chips, where the count genuinely
/// varies.
struct TypeCase: View {
    let model: GameModel
    /// Whether this rack sits in a fixed layout, and can therefore commit on
    /// touch down. See `effectiveCommitOnTouchDown`.
    let commitOnTouchDown: Bool
    /// A run's letters, hidden until its clock runs and while it's paused, so
    /// the board can't be studied for free.
    var hidden = false

    /// **Four at every text size. This used to drop to three at the
    /// accessibility sizes, and the drop was the defect rather than a response
    /// to it.**
    ///
    /// Three columns was written as "an explicit response to Dynamic Type", on
    /// the reasoning that bigger text wants bigger tiles. What it actually did
    /// was widen the column from 78pt to 107 on a 375pt phone, and the 3:4
    /// ratio turned that into a 143pt tile, three rows of them. At the first
    /// accessibility size an iPhone SE put every control below the fold; a
    /// tester at a larger default text size reported CLEAR and the delete
    /// glyph cut off at the bottom edge. The tiles grew, and nobody had asked
    /// for bigger tiles. They had asked for bigger words.
    ///
    /// Once the tile stops following the text setting (see `TileButton`), the
    /// three-column shape buys nothing at all: the height cap stops a 107pt
    /// column drawing anything taller than it draws in a 78pt one, so the
    /// extra width would become gap and the third row would cost 114pt for no
    /// tile of any different size. The only thing that could force three
    /// columns is a column narrower than the 44pt tap target, which needs a
    /// rack under 203pt wide, and the narrowest window this app gets is 375.
    private let columnCount = 4

    /// Whether tiles commit on touch down.
    ///
    /// **Tied to the layout, not to the text size.** A tile that commits on
    /// touch down does so before the system can know whether the finger is
    /// tapping or starting a scroll, so it is only safe when the rack is not
    /// inside a scroll view. `RackScrollTests` measured what happens otherwise,
    /// with the zero-distance drag the tiles used until November 2026: the view
    /// stops scrolling entirely and a letter is inserted.
    ///
    /// It used to be keyed off `isAccessibilitySize`, which was a proxy for
    /// "is the rack in a scroll view". The proxy was wrong in both directions,
    /// so the caller now says which layout it is, and every player whose rack is
    /// fixed gets the responsiveness fix regardless of their text size.
    private var effectiveCommitOnTouchDown: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "forceTouchDown") { return true }
        #endif
        return commitOnTouchDown
    }

    private var columns: [GridItem] {
        Array(repeating: GridItem(.flexible(), spacing: 9), count: columnCount)
    }

    /// A run's hidden letters are no tiles at all to VoiceOver: blank faces,
    /// with no button and no "Letter" element, and no rack around them. A
    /// rack hidden from accessibility, or a tile, still left all eight blank
    /// buttons reachable.
    var body: some View {
        if hidden {
            grid.accessibilityHidden(true)
        } else {
            // Full width, matching the compose well above: that is the
            // column the eye reads down.
            grid
                .accessibilityElement(children: .contain)
                .accessibilityLabel("Letter tiles")
        }
    }

    private var grid: some View {
        LazyVGrid(columns: columns, spacing: 10) {
            ForEach(model.rackOrder, id: \.self) { id in
                if let tile = model.tiles.first(where: { $0.id == id }) {
                    TileButton(
                        letter: hidden ? "" : tile.letter,
                        hidden: hidden,
                        placed: model.isPlaced(id),
                        action: { if !hidden { model.addTile(id) } },
                        // A refusal is animated from a token, so two refusals
                        // of the same tile are two shakes rather than one.
                        refusalToken: model.refusal?.tile == id
                            ? (model.refusal?.token ?? 0) : 0,
                        // A commit on touch down would fight the scroll view
                        // that wraps the whole screen at accessibility sizes,
                        // so that path keeps the Button. See
                        // `effectiveCommitOnTouchDown`.
                        commitOnTouchDown: effectiveCommitOnTouchDown,
                        tileID: id
                    )

                }
            }
        }
    }
}

private struct TileButton: View {
    let letter: String
    /// A run's tile while its letters are hidden: drawn at rest, and no
    /// button. See `blankTile`.
    var hidden = false
    let placed: Bool
    let action: () -> Void
    var refusalToken: Int = 0
    var commitOnTouchDown: Bool = true
    /// Only read by the tap recorder, and only present in that build.
    var tileID: Int = -1

    /// Pressed state, owned here rather than by a `ButtonStyle`, because the
    /// commit now happens on touch down and the visual has to follow the same
    /// event. A `Button` fires on touch **up**, which measured at 58ms after
    /// the tile had already visibly depressed: the letter could not appear
    /// until the finger lifted. Nothing was ever dropped, but the gap between
    /// seeing the tile move and seeing the letter arrive is real.
    ///
    /// The look only. It used to be the latch that kept the commit to once a
    /// touch as well, and that is what lost letters (see `touchDownTile`).
    @State private var pressing = false
    @State private var shake: CGFloat = 0
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var shape: RoundedRectangle {
        RoundedRectangle(cornerRadius: Cute.tileRadius, style: .continuous)
    }

    /// The letter, as a fraction of the tile's height: 46pt in a 104pt tile.
    ///
    /// **Sized from the tile, not from the text setting, and that is a
    /// decision, not an accessibility oversight.** It is the move the calendar
    /// already made: `ArchiveSheet.cellSize` takes the width and the day number
    /// follows it at a fixed fraction, and the number does not scale with
    /// type. The reasoning there carries over unchanged. Once a container stops
    /// growing, a glyph that keeps growing inside it does not get bigger, it
    /// gets squeezed: this letter used to be a 46pt `@ScaledMetric` set in a
    /// face that also scaled with `.body`, so it was scaled twice and held
    /// inside the tile only by `minimumScaleFactor`.
    ///
    /// Dynamic Type still governs what a player reads: the control labels,
    /// the found list, the meter and the message line all scale. The letter on
    /// a tile is the tile's face, at 32pt of cap height, and it was never the
    /// text anyone turned the setting up to read.
    ///
    /// The web sizes it from the viewport (`clamp(1.75rem, 16vw, 5rem)`), which
    /// lands near the same fraction at phone width.
    private static let glyphFraction: CGFloat = 46.0 / 104.0

    /// An upper bound on the tile's height, and **fixed rather than scaled**.
    ///
    /// **Width is the driver and height follows it**, via the 3:4 ratio, from
    /// whatever the fixed grid column gives. An earlier version inverted that:
    /// the height was a fixed constant and the width was derived, which meant
    /// each tile demanded a width the container could not supply four of, and
    /// the rack broke to 3+3+2. That inversion is the thing not to reintroduce.
    ///
    /// On a 375pt phone the column is 78pt, so the ratio gives exactly 104 and
    /// the cap is not what binds. From 390pt up the column gives more and the
    /// cap holds the tile at 104. So the tile is 104pt tall on every phone this
    /// app runs on, and 78pt wide on the narrowest, which is the smallest tile
    /// the layout can produce.
    ///
    /// **This used to be a `@ScaledMetric`, and it was the reason large text
    /// had nowhere to go.** Dynamic Type grew the cap with the text, so at the
    /// accessibility sizes it stopped clamping anything and a 107pt column drew
    /// a 148pt tile. Pinning it is the "drop `relativeTo:`" option an earlier
    /// note here described as its own argument; the argument is that the tester
    /// who turned the text up needed SHUFFLE and CLEAR readable, and got
    /// hundred-point letters that pushed both off the screen. See `TypeCase`.
    ///
    /// **92 was tried, measured, and reverted. Do not reach for it again
    /// without reading this.** The cap constrains HEIGHT, and the column stays
    /// as wide as it is whatever the tile does, so a 92pt cap draws a 69 x 92
    /// tile in an 81.75pt column on a 390pt phone and **the leftover 13pt per
    /// column becomes gap**. The rack stops reading as a grid of tiles and
    /// starts reading as tiles floating in space. The 44pt tap floor was never
    /// the constraint; the leftover width having nowhere to go is.
    ///
    /// The 3:4 ratio is untouched, which matters beyond the silhouette: `.sort`
    /// in the web's `index.css` is `aspect-ratio: 3 / 4` and that is a number
    /// the two versions share.
    private static let maxTileHeight: CGFloat = 104

    private var face: some View {
        ZStack {
            shape.fill(Cute.tileFace)
            shape.stroke(Cute.tileEdge, lineWidth: 1)
        }
        // A placed tile's face and edge dim to 0.32, the web's value: dimmed
        // but still there, the difference between reading as used and reading
        // as gone. The letter on it doesn't dim with it. It changes colour, to
        // `Cute.placedLetter`, at 3:1 or more on this face.
        .opacity(placed ? 0.32 : 1)
        // Taller than wide. This is most of why they read as tiles rather
        // than as buttons.
        .aspectRatio(3.0 / 4.0, contentMode: .fit)
        .frame(maxHeight: Self.maxTileHeight)
        .frame(minHeight: Cute.minTapTarget)
        // The letter reads the tile's settled size and takes a fixed fraction
        // of it.
        //
        // A GeometryReader was tried for this once and rightly removed, but it
        // was the tile's CONTENT then: it consumed all the space it was offered
        // instead of reporting a size, so the font was chosen for a box the
        // tile never got. In an overlay it has no say in the layout at all. It
        // is handed the tile's finished frame and can only read it, which is
        // exactly the question being asked.
        .overlay {
            GeometryReader { tile in
                Text(letter)
                    .font(.custom("Fredoka-SemiBold",
                                  fixedSize: tile.size.height * Self.glyphFraction))
                    .foregroundStyle(placed ? Cute.placedLetter : Cute.ink)
                    .lineLimit(1)
                    .frame(width: tile.size.width, height: tile.size.height)
            }
        }
    }

    /// Commit on touch down, once for each touch, animation following.
    ///
    /// **UIKit's `touchesBegan`, not a SwiftUI gesture** (`TileTouches`).
    /// This was a `DragGesture(minimumDistance: 0)` with `pressing` as a latch,
    /// so it fired once a touch rather than on every movement update. On
    /// iOS 27 the latch lost letters, measured on Antoine's iPhone 13 in
    /// November 2026. Typing with two thumbs, a touch that landed in the same
    /// event as the other thumb's lift, and lifted in the same event as the
    /// next landing, never got `onEnded`. Its latch stayed set, and the tile's
    /// next touch was refused: 5 letters in about 760 tile touches, over two
    /// sittings, with an instrument on the window and without one. iOS 27 also
    /// held a lone touch's `onChanged` about 90 ms, so a second thumb's letter
    /// went in ahead of the first's, and the tick came late with it.
    ///
    /// UIKit begins and ends every touch it delivers, one by one, so a commit
    /// in `touchesBegan` needs no latch and has none to leave set. Hit testing
    /// is the tile's shape on the unmoved geometry, so the target does not
    /// travel with the press animation.
    private var touchDownTile: some View {
        face
            .offset(y: pressing && !reduceMotion ? 3 : 0)
            .background(
                shape.fill(placed ? .clear : Cute.surfaceShadow)
                    .offset(y: pressing && !reduceMotion ? 1 : 5)
            )
            .animation(reduceMotion ? nil : Feel.bounce, value: pressing)
            .overlay {
                TileTouches(cornerRadius: Cute.tileRadius, pressing: $pressing) {
                    #if TAP_RECORDER
                    TapRecorder.shared.record(.press, tile: tileID, letter: letter)
                    #endif
                    action()
                }
            }
            .accessibilityElement()
            .accessibilityAddTraits(.isButton)
            .accessibilityAction(.default, action)
    }

    /// A hidden letter's tile: the face and its slab as they rest, with no
    /// letter, no touch and nothing for VoiceOver. Drawn as `touchDownTile`
    /// and `TilePressStyle` draw a tile at rest, so Start changes no pixel
    /// but the letters.
    private var blankTile: some View {
        face
            .background(shape.fill(Cute.surfaceShadow).offset(y: 5))
            .accessibilityHidden(true)
    }

    var body: some View {
        if hidden { blankTile } else { liveTile }
    }

    private var liveTile: some View {
        Group {
            if commitOnTouchDown {
                touchDownTile
            } else {
                Button(action: action) { face }
                    .buttonStyle(TilePressStyle(
                        slabColour: placed ? .clear : Cute.surfaceShadow, shape: shape))
            }
        }
        // The slab now lives in the press style, so it can shorten as the tile
        // descends onto it rather than staying put while the tile moves.
        // No longer `.disabled`. A used tile stays interactive so it can refuse
        // audibly rather than swallowing the tap, which is the whole point of
        // the change: silence was indistinguishable from a dropped tap.
        .modifier(ShakeEffect(animatableData: shake))
        .onChange(of: refusalToken) { _, token in
            guard token != 0, !reduceMotion else { return }
            shake = 0
            withAnimation(.easeOut(duration: 0.22)) { shake = 1 }
        }
        // A placed tile loses its slab, so it sits down into the rack, and its
        // face dims (`face`). It used to dim whole, letter and all, to 1.6:1.
        .motion(Feel.bounce, value: placed)
        .spokenName("Letter \(letter)\(placed ? ", already in the word" : "")", shown: String(letter))
    }
}

/// A tile's touches, from UIKit: `began` once for each touch that lands on the
/// tile, and `pressing` while one is down.
///
/// **The commit reads no state.** Whatever becomes of a touch afterwards,
/// lifted, cancelled by the system or never reported ended, the next touch's
/// `touchesBegan` commits on its own. `pressing` can only be wrong about the
/// look.
///
/// **One finger at a time**, as UIKit's default has it: a second finger landing
/// on a tile already held is not delivered, as the latch used to refuse it.
///
/// **Hidden from accessibility.** The tile's own SwiftUI element, with its
/// default action, is what VoiceOver, Switch Control and Full Keyboard Access
/// activate. This view only takes touches.
private struct TileTouches: UIViewRepresentable {
    let cornerRadius: CGFloat
    @Binding var pressing: Bool
    let began: () -> Void

    func makeUIView(context: Context) -> Surface { Surface() }

    func updateUIView(_ surface: Surface, context: Context) {
        surface.cornerRadius = cornerRadius
        surface.began = began
        surface.pressing = { pressing = $0 }
    }

    final class Surface: UIView {
        var cornerRadius: CGFloat = 0
        var began: () -> Void = {}
        var pressing: (Bool) -> Void = { _ in }
        private var down = 0

        override init(frame: CGRect) {
            super.init(frame: frame)
            isAccessibilityElement = false
            accessibilityElementsHidden = true
        }

        required init?(coder: NSCoder) { fatalError("not from a storyboard") }

        /// The tile's rounded shape, not its square frame.
        override func point(inside point: CGPoint, with event: UIEvent?) -> Bool {
            UIBezierPath(roundedRect: bounds, cornerRadius: cornerRadius).contains(point)
        }

        override func touchesBegan(_ touches: Set<UITouch>, with event: UIEvent?) {
            down += touches.count
            pressing(true)
            for _ in touches { began() }
        }

        override func touchesEnded(_ touches: Set<UITouch>, with event: UIEvent?) {
            lift(touches)
        }

        override func touchesCancelled(_ touches: Set<UITouch>, with event: UIEvent?) {
            lift(touches)
        }

        private func lift(_ touches: Set<UITouch>) {
            down = max(0, down - touches.count)
            if down == 0 { pressing(false) }
        }
    }
}

// MARK: - Controls

/// Two rows, grouped by what each action does.
///
///   Shuffle   Pick word
///   Clear     Delete
///
/// **This replaced an ordering by frequency, and both orderings are Bea's.**
/// The rows used to be the primary pair (Delete, then Pick word) on top and the
/// utility pair (Shuffle, Clear) beneath, so the eye met the most-used actions
/// first. Delete sat before Submit because she told Antoine that delete is one
/// of the most-used buttons and was in the wrong place, and the comment here
/// used to end "do not reorder it".
///
/// She then asked for this arrangement, on 2026-08-27, with a reason that is
/// not a preference: **Delete and Clear are both undo, so they belong in the
/// same row.** Delete goes on the right because it is used more of the two, and
/// the undo row sits below the row with Pick word in it because Pick word is
/// the most obvious action on the screen.
///
/// So the axis changed rather than the taste: the old rows grouped by how often
/// you press a thing, these group by what pressing it does. That is why the
/// earlier instruction not to reorder is gone rather than overruled. It was
/// protecting a decision of hers, and this is a later decision of hers.
///
/// Shuffle keeps the width cap that Delete used to have, for the same reason:
/// the web gives Submit `flex: 2` against its neighbour's `flex: 1`, and
/// capping the neighbour is the simple approximation of that ratio. Whatever
/// shares a row with Pick word stays the smaller of the two.
struct Controls: View {
    let model: GameModel

    private var empty: Bool { model.composing.isEmpty }

    var body: some View {
        // 7 rather than 9, between the primary row and the utility row. The
        // same two points the block gave up above it, and the same reasoning:
        // the space between the rows is spare, the height of the rows is not.
        VStack(spacing: 7) {
            HStack(spacing: 10) {
                // At least 116pt wide, and as wide as its label needs.
                //
                // This was a 116pt ceiling, the approximation of the web's
                // `flex: 2` for Submit against `flex: 1` for its neighbour, and
                // it was only right while the label was small enough to sit
                // inside it. At AX1 on a 390pt phone SHUFFLE already filled the
                // pill edge to edge, and at AX2 on an iPhone SE it broke across
                // two lines as "SHUFFL" and "E". A floor keeps the default
                // ratio exactly, since the label is well under 116 there, and
                // lets the pill grow with its word instead of cutting it.
                PillButton("Shuffle", kind: .utility, hugsLabel: true) {
                    model.shuffleRack()
                }
                PillButton(Vocabulary.submitWord, kind: .primary,
                           disabled: model.composedWord.count < minWordLength) {
                    model.submit()
                }
            }
            // The undo row. Delete on the right, being the more used of the two.
            HStack(spacing: 10) {
                PillButton("Clear", kind: .utility, disabled: empty) { model.clear() }
                PillButton(kind: .delete, disabled: empty,
                           label: "Delete last letter") { model.removeLast() }
            }
        }
        // **The labels grow with Dynamic Type up to AX1, and stop there.**
        //
        // The same defect as the tiles, one layer over. These scaled without a
        // bound: the labels, the pill heights and the delete glyph are all
        // relative to a text style, so at AX5 the block was 324pt tall on an
        // iPhone SE, and pinned to the bottom of the scrolling layout it was
        // half the screen and covered the whole rack at rest.
        //
        // They stay words. A reader who turned the text up needs to read
        // SHUFFLE and CLEAR, and an icon would serve VoiceOver while failing
        // the sighted low-vision reader, who is exactly who this is for. What
        // stops is the growth past the size where the words are already large.
        //
        // AX1 because it is the tester's own size, the one the report came
        // from, so they see exactly what they chose; and because it is the
        // largest size at which the fixed layout held on the 390pt phones.
        // The cap covers the pill heights too, since `@ScaledMetric` reads the
        // same environment value.
        .dynamicTypeSize(...DynamicTypeSize.accessibility1)
    }
}

private struct PillButton: View {
    enum Kind { case utility, delete, primary }

    let title: String
    let kind: Kind
    var disabled: Bool = false
    var label: String? = nil
    /// Sized to the label, with a floor, rather than sharing the row equally.
    /// See Shuffle in `Controls`.
    var hugsLabel: Bool = false
    let action: () -> Void

    init(_ title: String = "", kind: Kind, disabled: Bool = false,
         label: String? = nil, hugsLabel: Bool = false,
         action: @escaping () -> Void) {
        self.title = title
        self.kind = kind
        self.disabled = disabled
        self.label = label
        self.hugsLabel = hugsLabel
        self.action = action
    }

    /// The narrowest a label-sized pill gets: the width the web's ratio came
    /// to at phone widths, when this was a ceiling.
    private static let hugFloor: CGFloat = 116

    /// The delete control carries an icon rather than a glyph in a text font.
    /// It is the only icon-only control on the screen and was the least legible
    /// thing on it: a backspace character set in a body face renders far smaller
    /// than the words beside it. The web makes `.btn--delete` a size larger than
    /// its siblings for exactly this reason; an SF Symbol is sized as an icon,
    /// which is the same intent expressed the native way.
    @ScaledMetric(relativeTo: .title3) private var deleteGlyph: CGFloat = 26

    /// The most-used controls on the screen, so they are the biggest. The
    /// primary pair runs taller than the utility pair beneath it.
    @ScaledMetric(relativeTo: .body) private var primaryHeight: CGFloat = 56
    @ScaledMetric(relativeTo: .body) private var utilityHeight: CGFloat = 46

    private var height: CGFloat {
        kind == .utility ? utilityHeight : primaryHeight
    }

    // Disabled controls are muted by colour rather than a dim veil, so the label
    // stays perceivable. The primary's disabled state is a white pill with a
    // rule border, NOT a pale fill, which reads as not-yet-active rather than
    // broken.
    private var fill: Color {
        if disabled { return Cute.paperDeep }
        return kind == .primary ? Cute.button : Cute.paperDeep
    }

    private var border: Color {
        if disabled { return Cute.rule }
        switch kind {
        case .primary: return Cute.button
        case .utility: return Cute.rule
        case .delete: return Cute.ink
        }
    }

    private var foreground: Color {
        if disabled { return Cute.inkFaint }
        switch kind {
        case .primary: return Cute.paper
        case .utility: return Cute.inkSoft
        case .delete: return Cute.ink
        }
    }

    var body: some View {
        Button(action: action) {
            Group {
                if kind == .delete {
                    Image(systemName: "delete.left")
                        .font(.system(size: deleteGlyph, weight: .medium))
                } else {
                    // 0.875rem uppercase with 0.14em tracking, as the web has it.
                    Text(title)
                        .font(CuteFont.body(15,
                                            weight: kind == .primary ? "SemiBold" : "Regular",
                                            relativeTo: .subheadline))
                        .tracking(2.1)
                        .textCase(.uppercase)
                        // A word is never broken across lines. The cap on the
                        // controls' text size is what keeps each one fitting;
                        // this is the backstop if a label ever outgrows it.
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .foregroundStyle(foreground)
            .padding(.horizontal, hugsLabel ? 16 : 0)
            .frame(minWidth: hugsLabel ? Self.hugFloor : nil,
                   maxWidth: hugsLabel ? nil : .infinity)
            .frame(minHeight: height)
            .background(Capsule().fill(fill))
            .overlay(Capsule().stroke(border, lineWidth: 1))
            .fixedSize(horizontal: hugsLabel, vertical: false)
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .accessibilityLabel(label ?? title)
        // Its words stop growing at AX1 (`Controls`), so at the larger sizes
        // a long press shows them large (vault, `reports/2026-11-25
        // Accessibility Labels.md`, fix 14). `LargeContentOnCappedControls`.
        .accessibilityShowsLargeContentViewer {
            if kind == .delete {
                Label(label ?? title, systemImage: "delete.left")
            } else {
                Text(title)
            }
        }
    }
}

#Preview("Empty board") {
    ContentView(storage: GameStorage(store: InMemoryStore()))
}

#Preview("Played board, near completion") {
    // The state the tier meter and the found list are most worth judging
    // against. In-memory storage so the canvas never touches real saved
    // progress.
    ContentView(debugSeed: "almost", storage: GameStorage(store: InMemoryStore()))
}

#Preview("Played board, mid game") {
    ContentView(debugSeed: "24", storage: GameStorage(store: InMemoryStore()))
}


/// Where the app's progress lives.
///
/// One place, so the instrumented build cannot accidentally be pointed at the
/// real one. See `UserDefaultsStore.diagnostic` for why the diagnostic build
/// gets its own suite.
extension GameStorage {
    static var appDefault: GameStorage {
        #if TAP_RECORDER
        GameStorage(store: UserDefaultsStore.diagnostic)
        #else
        GameStorage(store: UserDefaultsStore())
        #endif
    }
}

#if DEBUG
extension ContentView {
    /// Whether the completion card is up, for `BoardMoveProbe`.
    var completionCardOpen: Bool {
        if case .completion? = model.moment { return true }
        return false
    }
}

/// Every move of the board, counted by whether the completion card was open
/// when it happened, behind `-exposeBoardMoves 1`.
///
/// For `RankChangeHoldsTheBoard`'s one exception. The crown's name is the one
/// the top row holds no room for, because it comes with the find that fills
/// the basket, and that find opens the completion card over the board. So the
/// board may move then, and only then: the test reads this after closing the
/// card, and fails if any move came without it.
@MainActor @Observable final class BoardMoveLog {
    static let shared = BoardMoveLog()
    static var isOn: Bool { UserDefaults.standard.bool(forKey: "exposeBoardMoves") }

    @ObservationIgnored private var last: CGRect?
    private(set) var underCard = 0
    private(set) var underCardBy: CGFloat = 0
    private(set) var withoutCard = 0

    /// The well's frame. Its top moves with anything above it, and its
    /// bottom with its own height too, and the rack and the controls move
    /// with that.
    func record(_ well: CGRect, cardOpen: Bool) {
        defer { last = well }
        guard let last, abs(well.minY - last.minY) > 0.5 || abs(well.maxY - last.maxY) > 0.5 else { return }
        if cardOpen {
            underCard += 1
            underCardBy += well.minY - last.minY
        } else {
            withoutCard += 1
        }
    }

    var summary: String {
        String(format: "underCard=%d by=%.1f withoutCard=%d", underCard, underCardBy, withoutCard)
    }
}

/// Reports the well's frame to `BoardMoveLog`. The well sits where the meter
/// ends, so it moves whenever anything above it changes height, and the rest
/// of the board moves with it.
struct BoardMoveProbe: ViewModifier {
    let cardOpen: Bool

    func body(content: Content) -> some View {
        if BoardMoveLog.isOn {
            content.onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: {
                BoardMoveLog.shared.record($0, cardOpen: cardOpen)
            }
        } else {
            content
        }
    }
}
#endif
