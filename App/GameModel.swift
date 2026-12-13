import Foundation
import Observation
import PeachEngine
import UIKit
import os

/// All the state the minimal app has.
///
/// Written the way SwiftUI wants it rather than as a port of the web version's
/// reducer, deliberately: porting the reducer would only prove the reducer
/// works. See docs/REPORT.md question 1 for the contrast.
///
/// `@Observable` is the macro that makes SwiftUI re-render when a property
/// changes. It replaced `ObservableObject` + `@Published`, and unlike that
/// older pair it tracks reads at the property level, so a view only re-renders
/// for the properties it actually touched. There is no React analogue: the
/// dependency tracking is automatic rather than declared in a hook.
///
/// `@MainActor` pins every member to the main thread. Swift 6 checks this at
/// compile time, so it is impossible to mutate this from a background task by
/// accident. The dictionary load below has to opt out explicitly.
@MainActor
@Observable
final class GameModel {
    enum Phase {
        case loading
        case ready
        case failed(String)
    }

    /// The board has loaded and the app said so: `phase` is `.ready`.
    var isReady: Bool {
        if case .ready = phase { true } else { false }
    }

    /// What just happened to a submitted guess. Drives the one-line feedback.
    enum Feedback: Equatable {
        case none
        case accepted(word: String, points: Int, rung: Rung)
        case sourceFound
        case rejected(String)
        /// "Not in the word list.", for the letters refused, so the well can
        /// offer them as a suggestion. Shown and said as the refusal always was.
        case refused(word: String)
        /// The refusal's place once its word is suggested: sent, or saved to
        /// send later.
        case suggested(sent: Bool)

        /// What the well's line shows and says, in one place.
        ///
        /// The visible line and the VoiceOver announcement both read this one
        /// value, so they cannot drift into saying different things. A find's
        /// line shows its rarity's mark and says the rarity in words; the
        /// source word and a rejection show and say the same text. See
        /// `WellLine`, in the engine so a test can hold both forms.
        var line: WellLine? {
            switch self {
            case .none: nil
            case .accepted(let word, let points, let rung):
                WellLine(find: word, points: points, rung: rung)
            case .sourceFound: WellLine(plain: Vocabulary.sourceFound)
            case .rejected(let text): WellLine(plain: text)
            case .refused: WellLine(plain: Self.notInList)
            case .suggested(let sent):
                WellLine(shown: FlagCopy.suggestedLine(sent: sent),
                         spoken: FlagCopy.suggestedSpoken(sent: sent))
            }
        }

        /// The refusal of a word the list doesn't have. The web's words,
        /// without its "Try another.", which the well has no room for. It's
        /// narrower than "Not from these letters.", which this said until
        /// November 2026: 127pt against 145 in the well's face at 15pt, so it
        /// fits the reserved height wherever that did.
        static let notInList = "Not in the word list."

        /// A refusal of either kind, which the well nudges.
        var isRefusal: Bool {
            switch self {
            case .rejected, .refused: true
            case .none, .accepted, .sourceFound, .suggested: false
            }
        }
    }

    private(set) var phase: Phase = .loading

    /// Where a failed start's reason goes. The screen says only what to do,
    /// "Close Peach of a Word and open it again.", since no player can act on
    /// "the daily calendar is empty".
    private static let loadLog = Logger(subsystem: "com.anthonyliddle.peachofaword",
                                        category: "load")

    /// Stop the start, with the reason in the log.
    private func failToStart(_ reason: String) {
        Self.loadLog.error("The game didn't start: \(reason, privacy: .public)")
        phase = .failed(reason)
    }

    /// Whether the load failed, which the title must not cover.
    var failedToStart: Bool {
        if case .failed = phase { return true }
        return false
    }
    private(set) var puzzle: Puzzle?

    /// The most points this board can show: its score with every word on it
    /// found, in all four bands. The meter's top row is chosen by it, so the
    /// row can't change as the points grow mid-game. Set with the board, in
    /// `adopt`, rather than worked out on every render of the meter.
    private(set) var widestScore: Int?
    /// Newest first, so the list reads as a history of what you just found.
    private(set) var found: [String] = []
    private(set) var feedback: Feedback = .none

    /// How many submits have been resolved. Bumped on every one, including a
    /// submit whose outcome repeats the last.
    ///
    /// It exists so the message can be announced to VoiceOver, and it has to
    /// exist because `Feedback` is `Equatable`: rejecting the same word twice
    /// produces an equal value, which is not a change, so nothing downstream
    /// fires and the second rejection is silent. That is exactly the case a
    /// player who cannot see the line is most likely to hit, since they have no
    /// way to notice they retyped the same word.
    ///
    /// The web hit this and answered it the same way, with `seq` on its
    /// announcement (`useGame.ts`, `bump(prev, body)`). A counter rather than a
    /// timestamp, so it stays deterministic and testable.
    private(set) var feedbackSeq = 0
    private(set) var loadMilliseconds: Double = 0

    /// What the reveal card shows for each crown, keyed by word.
    ///
    /// Populated from `Data/etymology.tsv`, which IS committed. This said it
    /// was empty "until the corpus ships, which is the state this repository is
    /// in today"; that stopped being true on 2026-08-14, when the licensing act
    /// was taken and the etymology row was added to `tools/update-lexicon.sh`.
    /// The comment outlived the state it described by twelve days.
    ///
    /// 810 entries, covering all 626 calendar crowns from orchard v1.11.0:
    /// eleven of them through rows written by hand, because their own
    /// Wiktionary pages carry no usable English etymology. Until then those
    /// eleven had no entry, and on 4 November 2026 `favorite`'s card showed
    /// the word alone. `ShippedSourceEntriesTests` now fails on a crown
    /// without both fields. `readSourceEntries` still treats a missing file as
    /// empty rather than as an error, which covers a build without the data.
    private(set) var sourceEntries: [String: SourceEntry] = [:]

    /// The gloss behind every tappable found-word chip, keyed by word.
    ///
    /// Populated from `Data/definitions.tsv`, 24,573 rows. **A whole-file read
    /// into one dictionary, where the web fetches one of 793 per-rack shards.**
    /// The shards are an HTTP optimisation: a browser downloads 4 KB rather
    /// than 1.5 MB and does it after the board is already playable. An app has
    /// shipped the entire binary before it opens, so the shards would buy
    /// nothing and cost 793 files in the bundle.
    ///
    /// **Coverage is a presence check and nothing more.** Measured over all 626
    /// calendar racks: every one of 21,988 set-word slots has a row, on all 626
    /// racks, with no distinct set word missing. That is exact and it means
    /// every set word has a ROW. Whether every row says something useful is
    /// unmeasured. 80 glosses of 3,444 were read by hand and three classes of
    /// defect turned up, one of them found only because `one` and `ten` happened
    /// to be in the sample, so there is no basis for believing a fourth class
    /// does not exist. See `DefinitionCard` for the three that are known.
    ///
    /// Rack-weighted coverage off the page: uncommon 99.54 percent, mythic
    /// 98.91 percent over the 614 racks that have any, rare 72.61 percent. The
    /// rare gap is the visible one and it is mostly not-words rather than a
    /// sourcing failure, which is the queue's problem rather than this table's.
    private(set) var definitions: [String: String] = [:]

    /// Which of those glosses this project wrote rather than derived from
    /// Wiktionary, from `Data/gloss-provenance.tsv`.
    ///
    /// **Empty is the safe answer and it is also a wrong one.** A build without
    /// the sidecar credits Wiktionary for all 24,573 rows, including the 38 it
    /// did not write. That under-claims this project's own words and
    /// over-credits nobody, which is the direction an attribution failure
    /// should fall, but it is still a false line on 38 cards. The shipped
    /// corpus is guarded by `ShippedGlossProvenanceTests` so the file's absence
    /// fails a test rather than quietly changing what the cards say.
    private(set) var glossProvenance = GlossProvenance(projectWords: [])

    /// The celebration currently on screen, if any.
    ///
    /// Two beats share this slot, and the hierarchy decides which wins when both
    /// land on the same submit (finding the source word last, which also
    /// completes the set): **completion is the peak, so it takes priority** and
    /// the peach card is dropped rather than queued behind it. Two sheets in a
    /// row would turn the biggest moment in the game into paperwork.
    ///
    /// Neither ends the game. Off-page words remain, the board stays live, and
    /// dismissing returns to it.
    var moment: Moment?

    enum Moment: Identifiable {
        case sourceWord(word: String)
        case completion(setTotal: Int, score: Int)
        /// A found word's definition, opened by tapping its chip.
        ///
        /// **Not a celebration, and it shares this slot anyway.** The other two
        /// arrive from a submit and compete with each other for one screen;
        /// this one arrives from a tap, when no submit is resolving and no
        /// other moment can be on screen, so it never enters that contest and
        /// the completion-wins rule above is untouched by it.
        ///
        /// The category rides along rather than being looked up again, because
        /// the card tints its rule by it and the chip that was tapped already
        /// knows. Re-deriving it would be a second classification pass, which
        /// is the exact shape `classifyFound` exists to prevent.
        /// Where it was opened from names its way out: the basket's, or a
        /// run's result's.
        case definition(word: String, category: WordCategory, origin: DefinitionOrigin = .foundList)
        /// The peach of a word's card from a run: at its result, which it
        /// closes onto, or on the first screen after a run that ended with no
        /// result to show it. Its way out says Close, and it has no Share,
        /// since the basket's share isn't the run's (Antoine, 24 and 25
        /// November).
        case runPeach(word: String)
        /// The peach of a word on a board ended without it: its card with
        /// Close, no Share, and no line saying it was found.
        case missedPeach(word: String)

        var id: String {
            switch self {
            case .sourceWord(let word): "source-\(word)"
            case .completion: "completion"
            case .definition(let word, _, _): "definition-\(word)"
            case .runPeach(let word): "run-peach-\(word)"
            case .missedPeach(let word): "missed-peach-\(word)"
            }
        }
    }

    /// Open the right card for a tapped found word.
    ///
    /// **The crown keeps the crown card.** `classifyFound` marks a word
    /// `.source` if and only if it equals `puzzle.sourceWord`, so this reads the
    /// same fact the chip is already drawn from rather than a second one that
    /// could disagree. The peach, the celebration line, the etymology and the
    /// kicker are that word's, and a definition-only card for it would be a
    /// downgrade of the biggest beat in the game.
    ///
    /// Everything else gets the quiet card, including a set word, which the web
    /// also routes to its quiet register.
    func revealFound(_ found: FoundWord) {
        moment = found.category == .source
            ? .sourceWord(word: found.word)
            : .definition(word: found.word, category: found.category)
    }

    /// Open the card for a word in a run's result, closed onto the result:
    /// the peach of a word's run card, as the result's peach opens, and any
    /// other word's definition, whose way out says Close.
    func revealRunFind(_ found: FoundWord) {
        moment = found.category == .source
            ? .runPeach(word: found.word)
            : .definition(word: found.word, category: found.category, origin: .runResult)
    }

    /// The find the well's line reports, whose card a tap on the line opens:
    /// the word of an ordinary find, or the board's source word. Nil for the
    /// placeholder and a rejection, which report no find.
    var wellFind: String? {
        switch feedback {
        case .accepted(let word, _, _): word
        case .sourceFound: puzzle?.sourceWord
        case .none, .rejected, .refused, .suggested: nil
        }
    }

    /// Open the card for the find the well's line reports, as its chip would.
    ///
    /// **Through `revealFound`, from the chip's own classification.** The line
    /// carries a rung, and a card built from that would be a second way of
    /// deciding which card a word gets, free to disagree with the chip's.
    /// `classifyFound` is what the chip is drawn from, so the line opens the
    /// card the chip opens: the quiet one, or the crown's for the source word.
    func revealWellFind() {
        guard let puzzle, let word = wellFind,
              let find = classifyFound([word], in: puzzle).first else { return }
        revealFound(find)
    }

    /// True once completion has been celebrated, so it fires on the transition
    /// and never again.
    ///
    /// Seeded at load from the restored board: reopening an already-complete
    /// day must not replay the peak.
    private var completionSeen = false

    // MARK: Peach rush

    /// The run on screen, or nil for the board and the title. See `RunState`.
    ///
    /// **Apart from the basket while it runs, and carried into it when it
    /// ends** (Antoine, 25 November 2026). A run's finds go into `run.found`,
    /// never `found`, while the clock runs, so nothing of the basket changes
    /// mid-run: no rank, no streak, no card. When the run ends they go in as
    /// finds (`carry`). Its record and the run in flight have keys of their
    /// own (`GameStorage.runsKey`). The rack (`tiles`, `rackOrder`,
    /// `composing`) is shared: it's the same board.
    var run: RunState?

    /// What the title's button offers today. See `runOffer(today:...)`.
    private(set) var runOffer: RunOffer = .none

    /// Peach rush's streak, from the runs kept (`GameStorage.runStreak`): to
    /// yesterday while today's run is to come, and with it once kept. Read
    /// with the offer, so it's current wherever the offer is.
    private(set) var rushStreak = 0

    /// The start is up: today's board, with today's run offered or waiting
    /// and its letters not yet shown (Antoine, 28 November 2026). Blank tiles,
    /// with Play and Peach rush where the controls go.
    ///
    /// **Worked out here, once,** so every way onto today's board gets the
    /// start or the letters from it: Past days, Back to today, the week, a
    /// relaunch onto the board, and a new day arriving under an open one. A
    /// board that isn't today's never is: a past day's letters are others.
    var startUp: Bool {
        guard run == nil, puzzle != nil, !isArchiveBoard,
              storageDayIndex == Self.todayStorageIndex else { return false }
        switch runOffer {
        case .fresh, .paused: return true
        case .none, .played: return false
        }
    }

    /// Ticks the clock while a run is running.
    @ObservationIgnored private var runTicker: Task<Void, Never>?

    /// Waits to open the peach of a word's card at the run's end.
    @ObservationIgnored private var runPeachCard: Task<Void, Never>?

    /// Everything the game says to VoiceOver goes through here, one line at a
    /// time and none of it cut off. See `say(_:urgent:)`.
    @ObservationIgnored private let voice = Announcer()

    #if DEBUG
    /// Every find beat played since launch, oldest first, so `-exposeFeel 1`
    /// can show a test how many patterns one submit started.
    private(set) var feltBeats: [FindBeat] = []

    /// Every cue handed to the player since launch, oldest first, so
    /// `-exposeSound 1` can show a test which moments asked for one. Asked, not
    /// heard: a cue asked for before the cues load is listed and plays nothing,
    /// and a simulator with no audio output lists the same as a phone. With
    /// sound off nothing is handed over, so nothing is listed.
    private(set) var askedCues: [Cue] = []

    /// The audio session's category and options as the last cue left them,
    /// so `-exposeSession 1` can show a test that the game plays with the
    /// ringer off and mixes with other apps' audio. "none" before any cue.
    private(set) var sessionSeen = "none"

    /// Every Mythic find that glinted since launch, oldest first, so
    /// `-exposeGlint 1` can show a test which finds did, or that none did.
    private(set) var glinted: [String] = []

    /// Every glint's sweep as it started, oldest first, as "list 1" or
    /// "well 1": where it played, and its count. What was drawn, where
    /// `glinted` is what was asked for. Written by `GlintSweep`.
    var glintsDrawn: [String] = []

    /// Every line handed to `say` since launch, oldest first, so
    /// `-exposeAnnounced 1` can show a test that a find is said once. Asked
    /// for, not heard: the tree cannot hear VoiceOver, and `SpeechLog` shows
    /// when each line was posted and at what priority.
    var announced: [String] = []

    /// Every change of the title's peach while the title was up, oldest
    /// first, as "from>to animated" or "from>to cut", so
    /// `-exposeGrowingPeach 1` can show a test how each was drawn.
    var growthChanges: [String] = []
    #endif

    /// A new Mythic find's glint: the GDD's "Mythic earning a touch more
    /// sparkle in cute". Its chips' gems get one sweep of light, drawn by
    /// `WordChip`.
    ///
    /// **Set by a find made by play, never by a board opening,** so a Mythic
    /// already in the list has none (`resolve`, and `adopt` clears it). Cleared
    /// once the sweep is over, so nothing that redraws the chip can replay it.
    /// Never set under Reduce Motion. Kept here as data rather than in the
    /// chip, because the found list is built twice, once for each layout
    /// `ViewThatFits` weighs.
    private(set) var glint: Glint?
    private var glintCount = 0

    struct Glint: Equatable {
        let word: String
        /// Counts glints, so a second find of the same word is a new one.
        let seq: Int
    }

    /// How long a glint stays set: its sweep, and a little after.
    static let glintSeconds = 1.2

    /// `glintSeconds`, or in Debug, `-holdGlint <seconds>`: a glint held set
    /// long enough for a test to make a second find inside it.
    private static var glintHold: Double {
        #if DEBUG
        let held = UserDefaults.standard.double(forKey: "holdGlint")
        if held > 0 { return held }
        #endif
        return glintSeconds
    }

    /// Reduce Motion, as the system has it, or `-reduceMotion 1` in Debug, so a
    /// test can ask for it.
    static var reduceMotion: Bool {
        #if DEBUG
        if UserDefaults.standard.bool(forKey: "reduceMotion") { return true }
        #endif
        return UIAccessibility.isReduceMotionEnabled
    }

    private func startGlint(_ word: String) {
        guard !Self.reduceMotion else { return }
        glintCount += 1
        let mine = Glint(word: word, seq: glintCount)
        glint = mine
        #if DEBUG
        glinted.append(word)
        #endif
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(Self.glintHold))
            if self?.glint == mine { self?.glint = nil }
        }
    }

    /// The game's sounds. Loaded at launch, beside the word lists; see `load`.
    private let sounds = Sounds()

    /// The persisted streak, as of the day this session loaded.
    private(set) var streak: Int = 0

    /// Local persistence. Injected so previews and tests can hand in an
    /// in-memory store instead of touching real UserDefaults.
    private let storage: GameStorage

    /// The day this board belongs to, in `storageEpoch` days.
    ///
    /// Captured once at load and then used for every save. It is deliberately
    /// NOT recomputed at write time: if midnight passes while the app is open,
    /// the board on screen is still yesterday's, and its words must be saved
    /// under yesterday's key rather than leaking into today.
    private(set) var storageDayIndex: Int?

    /// The board's calendar day, as a flag names it. Nil before a board is up.
    var boardDay: String? { storageDayIndex.map { flagDay(storageDay: $0) } }

    /// The moment this board was built for. Captured with the day index, for the
    /// same reason: if midnight passes while the app is open the board on screen
    /// is still yesterday's, and a share of it must say yesterday's date.
    private(set) var boardDate = Date()

    /// Whether the board on screen came from the archive rather than being
    /// today's daily.
    ///
    /// Read by the rollover, which must leave a past board alone, and by the
    /// screen, which says which day is being played.
    private(set) var isArchiveBoard = false

    /// The board was ended and its missing basket words show. It takes no more
    /// finds, by any way in. Read from the store as each board opens, so a
    /// relaunch, a pruned list and a day brought from the web all keep it. See
    /// `GameStorage.endDay`.
    private(set) var boardEnded = false

    /// What the peach wears on this board, by the board's own day, never
    /// today's: a past board opened from the calendar wears its own day's, and
    /// today's board kept open past midnight keeps yesterday's. See
    /// `costumeDays`, and `-costumeDate` below.
    var costume: Costume? {
        boardCostume(storageDay: storageDayIndex, preview: Self.costumePreview)
    }

    /// `-costumeDate YYYY-MM-DD` stands in for the board's date, to preview any
    /// day's costume. Debug only, like every launch hook.
    nonisolated static var costumePreview: String? {
        #if DEBUG
        UserDefaults.standard.string(forKey: "costumeDate")
        #else
        nil
        #endif
    }

    /// The word lists, held for the life of the app. See `Lexicon`.
    private var lexicon: Lexicon?

    /// Whether past boards can be opened.
    ///
    /// **The seam, and the only thing a paywall would have to replace.** Every
    /// entry point goes through `openArchiveDay`, which asks this once, so
    /// gating the archive later is one implementation swapped in at `init`
    /// rather than an audit of every call site. Today's board is never gated:
    /// this governs the past only, and the live daily is the free game.
    private let access: ArchiveAccess

    var canPlayArchive: Bool { access.canPlayArchive }

    /// The first day that has a board, in storage days.
    ///
    /// The two epochs differ by a fixed number of days, so the offset falls out
    /// of the two indices for today and needs no date arithmetic and no time
    /// zone. It moves only if `dailyEpoch` is re-anchored, which is exactly when
    /// it should.
    nonisolated static var firstPlayableStorageIndex: Int {
        todayStorageIndex - todayDailyIndex
    }

    /// How many times progress has been written this session.
    ///
    /// Exists to prove a property rather than to implement one: taps, delete,
    /// clear and shuffle must not write. The plist modification time cannot show
    /// this, because cfprefsd batches UserDefaults writes to disk, so the count
    /// is taken at the point of the call instead.
    private(set) var saveCount = 0

    /// The streak is recorded at most once per session, matching the web's ref
    /// guard, so reaching the rank and then finding more words does not
    /// repeatedly rewrite it.
    private var streakRecordedThisSession = false

    init(
        storage: GameStorage = GameStorage(store: UserDefaultsStore()),
        access: ArchiveAccess = FreeArchive()
    ) {
        self.storage = storage
        self.access = access
        // The title draws from the store before the board loads, so Peach
        // rush's button is known from the first frame and never arrives late.
        //
        // **From the store alone, reading none of the model's own state.**
        // This runs inside the root's `body`, where `ContentView`'s init makes
        // the model, so a read of `puzzle` or `found` here made the root
        // depend on them: the board's arrival rebuilt `ContentView`, whose
        // init then cleared the title's place again under `-resetProgress`,
        // and a relaunch opened on the board (`SoundSwitch`, `VibrationSwitch`).
        let today = Self.todayStorageIndex
        runOffer = PeachEngine.runOffer(
            today: today, record: storage.runRecord(dayIndex: today),
            inFlight: storage.runInFlight(),
            basketFinds: storage.outcome(dayIndex: today) != nil ? 1 : 0,
            lettersShown: storage.lettersShown(dayIndex: today))
        rushStreak = storage.runStreak(todayIndex: today)
    }

    /// "Now", shiftable in debug builds by `-dayOffset N`.
    ///
    /// The daily rollover is the core loop of a daily game and had never run in
    /// life: every session so far has been the same puzzle on the same day.
    /// Shifting the date here drives the whole chain the way a real midnight
    /// would: a new day index, a new source word from the calendar, a new
    /// storage key, the streak comparison, and the fourteen-day prune.
    ///
    /// What this does NOT exercise is the one call to `Date()` itself, which is
    /// Foundation rather than our code. A real clock change is still worth doing
    /// once on a device; see docs/REPORT.md.
    nonisolated static var now: Date {
        #if DEBUG
        var offset = launchDayOffset
        // `-dayOffsetOnResume 1` moves the clock forward the first time the app
        // is foregrounded, and not before.
        //
        // The rollover only happens when the day changes while the app is away,
        // which no launch argument can reproduce: a fixed `-dayOffset` is the
        // same on both sides of a backgrounding, so the day never changes and
        // the path never runs. This is the smallest thing that makes the real
        // sequence reachable, which is the same argument as `-revealCard` and
        // `-holdLoading`.
        if hasResumed { offset += launchDayOffsetOnResume }
        // `PEACH_DAY_OFFSET`, set inside the simulator with `launchctl setenv`,
        // moves every launch in a test run at once, and the test runner reads
        // the same variable (UITests/TestClock.swift). That is how the UI suite
        // is run a year ahead without each test passing `-dayOffset`.
        offset += Int(ProcessInfo.processInfo.environment["PEACH_DAY_OFFSET"] ?? "") ?? 0
        if offset != 0 {
            return Foundation.Calendar.current.date(byAdding: .day, value: offset, to: Date()) ?? Date()
        }
        #endif
        return Date()
    }

    #if DEBUG
    /// `-dayOffset N` and `-dayOffsetOnResume N`, negatives included.
    ///
    /// **Read from the launch arguments, not from `UserDefaults`.** Its argument
    /// domain drops a pair whose value begins with "-", so `-dayOffset -26` set
    /// nothing and `now` stayed on today: a past day asked for, today's board
    /// shown, and no sign of the difference. `launchInteger` reads the arguments
    /// themselves. `UserDefaults` stays as the fallback for any other way a
    /// value was set. `TodayIsTheLocalDate` holds the negative.
    nonisolated private static let launchDayOffset =
        launchInteger("dayOffset", in: ProcessInfo.processInfo.arguments)
        ?? UserDefaults.standard.integer(forKey: "dayOffset")

    nonisolated private static let launchDayOffsetOnResume =
        launchInteger("dayOffsetOnResume", in: ProcessInfo.processInfo.arguments)
        ?? UserDefaults.standard.integer(forKey: "dayOffsetOnResume")

    /// Set the first time the app is foregrounded after launch. See `now`.
    ///
    /// `nonisolated(unsafe)` for the same reason `UserDefaultsStore.diagnostic`
    /// is: it is written once from the main actor and read from `now`, which is
    /// nonisolated so that the day can be computed without hopping actors.
    nonisolated(unsafe) static var hasResumed = false
    #endif

    /// Bound directly to the debug text field, so this one is `var`. Tapping is
    /// the primary path; this stays only because it makes headless testing of
    /// arbitrary strings possible.
    var guess: String = ""

    // MARK: Composition
    //
    // Ported from the web version's `useGame.ts`, and the shape is the whole
    // point: composition is a list of tile IDs, never letters.
    //
    //   tiles      id -> letter, built once from the sorted rack
    //   rackOrder  the ids in display order, which is all Shuffle touches
    //   composing  the ids placed so far, in the order they were placed
    //
    // This is what makes duplicate letters work. `motorway` has two separate
    // `o` tiles; tapping one must consume that specific tile and leave the other
    // available. A letter-keyed model would either consume both or lose track of
    // which remained.
    //
    // It also makes Shuffle correct for free: reordering `rackOrder` cannot
    // disturb `composing`, because they refer to each other only by id.

    struct Tile: Identifiable, Sendable {
        let id: Int
        let letter: String
    }

    private(set) var tiles: [Tile] = []
    private(set) var rackOrder: [Int] = []
    private(set) var composing: [Int] = []

    /// The word currently on the stick.
    var composedWord: String {
        composing.compactMap { id in tiles.first { $0.id == id }?.letter }.joined()
    }

    /// True if this specific tile is already placed. The web version derives the
    /// same thing with `state.composing.includes(id)` on every render.
    func isPlaced(_ id: Int) -> Bool {
        composing.contains(id)
    }

    /// The current standing, recomputed from scratch on every access.
    ///
    /// Wasteful in principle and free in practice: `computeTier` is a loop over
    /// the found words, which is at most a few dozen. Recomputing beats caching
    /// a second copy of a fact the engine already owns, which is exactly the
    /// bug class the engine port found in the web version twice.
    var standing: TierStanding? {
        guard let puzzle else { return nil }
        return computeTier(found: Set(found), puzzle: puzzle)
    }

    /// The rack, as individual letters for display.
    var rackLetters: [String] {
        guard let puzzle else { return [] }
        return puzzle.sourceWord.sorted().map(String.init)
    }

    /// Load the word lists and open on a board: today's, or the past day that
    /// was in play earlier today when `resumesPastDay` says to.
    ///
    /// **The board she was on, the same day.** Switching away and back always
    /// kept it, since the view was still there. A launch, after she swiped the
    /// app away or iOS ended it in the background, built today's: nothing
    /// remembered which board was open. Bea opened a past day, closed the app,
    /// and came back to today's (5 November 2026). `adopt` now remembers each
    /// board as it opens, and this opens the remembered past day, through
    /// `openArchiveDay`, the archive's one gate.
    ///
    /// **Asked at the moment of opening, not at launch,** because the answer is
    /// whether the title is up, and a reminder tapped from cold raises the title
    /// after `ContentView` first decides. The title is for today: under it the
    /// board is today's, so Play opens at once, and the line under Play has
    /// today's count. A reminder answered later than this finds the past day
    /// under the title, as a reminder tapped with the game open always has, and
    /// Play still goes to today.
    func load(resumesPastDay: () -> Bool = { false }) async {
        // The cues load beside the word lists rather than inside the clock
        // below, and the board never waits for them. A find before they are
        // ready is silent, not late; see `Sounds.play`.
        if SoundSetting.isOn { Task { await sounds.load() } }
        let clock = ContinuousClock()
        var loaded: Result<Lexicon, Error>?
        // The corpus read is inside the measurement deliberately: it is part of
        // what launch costs, and a load timer that excludes half the load is
        // worse than one that grows. Note that it does grow. Today the file is
        // absent and this is one failed stat; the day it ships,
        // loadMilliseconds gains the parse, and the numbers in
        // docs/MEASUREMENTS.md were taken before it existed.
        let elapsed = await clock.measure {
            loaded = await Self.loadLexicon()
            sourceEntries = await Self.loadSourceEntries()
            definitions = await Self.loadDefinitions()
            glossProvenance = await Self.loadGlossProvenance()
        }

        // 1 millisecond is 1e15 attoseconds. An earlier version of this scaled
        // the two components inconsistently and silently underreported any
        // duration of a second or more, which is exactly the range that turned
        // out to matter. Kept explicit rather than clever.
        let (wholeSeconds, attoseconds) = elapsed.components
        let milliseconds = Double(wholeSeconds) * 1000 + Double(attoseconds) * 1e-15
        loadMilliseconds = (milliseconds * 1000).rounded() / 1000
        // Also written to a file in the app container, so a script can read the
        // number with `simctl get_app_container` instead of screenshotting the
        // debug row. `print` was tried first and does not reach
        // `simctl launch --console-pty` reliably.
        if let docs = try? FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask,
            appropriateFor: nil, create: true
        ) {
            try? "\(loadMilliseconds)".write(
                to: docs.appendingPathComponent("load_ms.txt"),
                atomically: true, encoding: .utf8
            )
        }

        #if DEBUG
        // `-failStart 1` fails the start, so `AStartThatFails` can read what
        // a player is shown then. No launch can break the word lists.
        if UserDefaults.standard.bool(forKey: "failStart") {
            failToStart("-failStart asked for it")
            return
        }

        // Hold the splash open, so the loading line can actually be looked at.
        //
        // The dictionary loads in about 200ms on a Mac, which is far too quick
        // to screenshot by racing it: the attempt caught the launch animation
        // instead. A string nobody can see is a string nobody can check, and
        // this one had been missing entirely without anyone noticing.
        //
        // Debug only, like every other launch hook here, so it cannot reach a
        // shipping build.
        let holdSeconds = UserDefaults.standard.double(forKey: "holdLoading")
        if holdSeconds > 0 {
            try? await Task.sleep(for: .seconds(holdSeconds))
        }
        #endif

        switch loaded {
        case .success(let lex):
            lexicon = lex
            guard let p = await Self.buildPuzzle(
                dailyIndex: Self.todayDailyIndex, lexicon: lex
            ) else {
                failToStart("the daily calendar is empty")
                return
            }
            // A seed or `-resetProgress` has already erased the store, in the
            // app's init, before the title first read it. Each used to clear
            // only what it wrote: `-resetProgress` today's words, `showcase`
            // the outcome map, and `bea` nothing at all (#73). A `bea` run left
            // an 87-day streak on every later launch and 26 words on the board
            // LayoutBudget's archive probe opens.
            //
            // Before the board is adopted, so a day left in the daily blob by
            // a session that ended yesterday is already where it belongs when
            // the back-fill goes looking for it.
            storage.retirePastDays(todayIndex: Self.todayStorageIndex)
            // A run left waiting on an earlier day ends with what it had, and
            // its words go into its own day's basket.
            await endRunLeftWaiting(before: Self.todayStorageIndex)
            // Read before today's board is adopted, which remembers itself as
            // the board in play. A seed or `-resetProgress` erased it with the
            // rest of the store, so a test never opens on the last test's day.
            let pastDay = storage.pastBoardToResume(todayIndex: Self.todayStorageIndex)
            adopt(p, storageDay: Self.todayStorageIndex, isArchive: false)
            // Once, and only until it has run. See `backFillArchive`.
            await backFillArchive()
            #if DEBUG
            // Awaited here rather than in `runLaunchArguments`, which runs after
            // the app says it is ready. This seed writes the archive's input and
            // then expands it, and the sheet sizes itself to the result.
            if UserDefaults.standard.string(forKey: "seedArchive") == "bea" {
                await seedBea()
            }
            #endif
            // Before the app says it is ready, so the splash covers the step
            // and today's board is never drawn on the way. A day the gate
            // refuses leaves today's.
            if let pastDay, resumesPastDay() {
                await openArchiveDay(storageDay: pastDay)
            }
            phase = .ready
            writeDebugState()
            runLaunchArguments()
        case .failure(let error):
            failToStart(String(describing: error))
        case nil:
            failToStart("load produced no result")
        }
    }

    /// Make a puzzle the board, for whatever day it is now.
    ///
    /// Shared by the first load and by a rollover, so the two cannot set the
    /// board up differently. They did not, when the rollover was written as its
    /// own copy of this, and they would have the first time either changed.
    private func adopt(_ p: Puzzle, storageDay: Int, isArchive: Bool) {
        puzzle = p
        widestScore = computeTier(found: p.validationWords, puzzle: p).score
        // A board opening has no glint to give: a Mythic already in its list
        // was found before, and the last board's glint is not this one's.
        glint = nil
        // Tile ids are indices into the sorted rack, matching the web
        // version's `tilesFor`.
        tiles = p.letters.enumerated().map { Tile(id: $0.offset, letter: String($0.element)) }
        // Seeded from the source word, not drawn at random, so every player
        // opens the same rack on a given day AND the rack never leads with the
        // crown. An unseeded draw did both wrong: it re-dealt on every launch,
        // and one launch in 20,160 spelled the answer outright.
        rackOrder = dailyRackOrder(letters: p.letters, word: p.sourceWord)

        // Progress and the streak are keyed off storageEpoch, which never
        // moves, NOT off dailyEpoch, which a calendar regeneration can
        // re-anchor. Keying on the daily epoch would renumber every stored day
        // and cost a streak. See StorageEpochTests.
        storageDayIndex = storageDay
        isArchiveBoard = isArchive
        boardEnded = storage.dayEnded(dayIndex: storageDay, sourceWord: p.sourceWord)
        boardDate = Self.date(forStorageDay: storageDay)
        // Every board that opens, by every route, so a launch later today
        // opens on it. See `load`.
        storage.rememberBoardInPlay(dayIndex: storageDay, todayIndex: Self.todayStorageIndex)
        // Only the saved words the lists still accept: a denied word goes, with
        // its points, rather than grading Mythic. See `restoredFinds`.
        found = restoredFinds(
            storage.loadDayProgress(dayIndex: storageDay, sourceWord: p.sourceWord),
            on: p
        )

        // **Today's index, not the board's.** This read `currentStreak(todayIndex:
        // day)`, which was correct only because `day` was always today. Handed a
        // past board it would report the streak as of that past day, which is a
        // display bug rather than a data one and would therefore survive review:
        // the number is plausible, just answering a different question.
        streak = storage.currentStreak(todayIndex: Self.todayStorageIndex)

        // **The day's outcome is brought up to the board before anything reads
        // it.** The board was just recomputed from the word lists and the
        // outcome was written by the last find, so a change to the lists can
        // leave the board a full basket over a day the calendar draws finished.
        // Raised, never lowered, on the day it already carries, and with no card:
        // the line below then reads it as seen. See `raiseOutcomeOnOpening`.
        storage.raiseOutcomeOnOpening(dayIndex: storageDay, found: found, puzzle: p)

        // A day already complete has had its moment. Only the transition
        // celebrates.
        //
        // **Seeded from the stored outcome, not from the restored found list**,
        // and the substitution is the point. The found list is pruned and the
        // outcome is not, so a board completed once and reopened after its words
        // have aged out restores an empty list, seeds false, and fires the whole
        // peak a second time while the calendar is already drawing that day
        // filled. The outcome remembers what the found list is allowed to
        // forget; see `completionAlreadySeen`.
        completionSeen = completionAlreadySeen(outcome: storage.outcome(dayIndex: storageDay))
            && !storage.owesCompletion(dayIndex: storageDay)

        // A day started before the stage was remembered has none until its
        // board is read, which is now.
        rememberTodaysStage()
        refreshRunOffer()
    }

    /// The date a storage day index falls on.
    ///
    /// Derived by offsetting from today rather than by counting from the epoch,
    /// so `Calendar` handles the daylight-saving arithmetic and `-dayOffset`
    /// keeps working. Only the share block reads it, and only to print a date.
    nonisolated static func date(forStorageDay day: Int) -> Date {
        Foundation.Calendar.current.date(
            byAdding: .day, value: day - todayStorageIndex, to: now
        ) ?? now
    }

    /// Bring the board to today, if today is no longer the day it was built for.
    ///
    /// **The rule that the day does not roll over mid-session still holds, and
    /// this is not that.** Swapping the rack under someone's fingers at
    /// midnight is worse than letting them finish on yesterday's board, and the
    /// day index is still captured once per board and never recomputed while
    /// one is in play, so a rollover cannot leak yesterday's words into today's
    /// key.
    ///
    /// What that reasoning missed is that backgrounding is not the middle of a
    /// session. It is one session ending and another beginning, and iOS does
    /// not announce the difference: the app is simply resumed, with whatever
    /// was on screen still on screen. Bea opened the app the next morning to
    /// yesterday's puzzle, and force-quitting fixed it, which is the shape of a
    /// state that is only ever rebuilt at launch.
    ///
    /// **No transitional screen.** Every puzzle is in the bundle, so a message
    /// about fetching a fresh basket would describe work that is not happening
    /// and invent a delay to explain. The phase stays `.ready` and the board
    /// changes under a foregrounding app, which is what she is expecting to
    /// see: today's board when she opens it.
    ///
    /// **Composed letters are thrown away.** If it is a new day, it is a new
    /// day, and she was not mid-word a day later.
    ///
    /// Yesterday's words need no saving here: progress is written on every
    /// find, under the day index the board was built for, so they were on disk
    /// long before this ran. They do need moving, out of the blob that holds the
    /// board in play and into the one that keeps every past day, and that is
    /// `retirePastDays` below.
    func rollOverIfNewDay() async {
        guard let board = storageDayIndex, let lexicon else { return }  // nothing loaded yet
        let today = Self.todayStorageIndex

        // **An archive board is exempt, and this is the single most likely bug
        // in the archive.** The rule below is "rebuild when the board's day is
        // not today", which is right for every board that existed before the
        // archive and wrong for every board the archive opens: a past board
        // differs from today by definition, so without this the first
        // foregrounding would swap her July board for today's while she was
        // still playing it. Nothing about that would look wrong in review.
        guard shouldRollOver(boardDayIndex: board, todayIndex: today,
                             isArchive: isArchiveBoard) else { return }

        guard let p = await Self.buildPuzzle(
            dailyIndex: Self.todayDailyIndex, lexicon: lexicon
        ) else {
            // Keep yesterday's board rather than emptying the screen. A failure
            // here is a bundle that could not be read, which a relaunch will
            // report properly; showing nothing would be a worse answer than
            // showing a board she can still play.
            return
        }
        // A run open across midnight, paused when the app went away, ends
        // with what it had, as its own day's, before today's letters replace
        // its board, and its words go into that day's basket. One left waiting
        // off screen ends the same way. Before the words are retired, so the
        // carried ones go with the rest.
        if let open = run, open.day < today { endRunForNewDay() }
        await endRunLeftWaiting(before: today)
        // The board she was playing is about to leave the screen. Its words go
        // with it, into the key that keeps them.
        storage.retirePastDays(todayIndex: today)
        adopt(p, storageDay: today, isArchive: false)
        // The new day has not recorded a streak yet, and this flag is what
        // stops one session recording twice. Left set, the first clear of the
        // new day would be dropped.
        streakRecordedThisSession = false
        clear()
        moment = nil
        feedback = .none
        writeDebugState()
    }

    /// Test affordance: `-guesses motorway,tram,zzz` submits those words at
    /// launch, so the whole loop can be driven from the terminal.
    ///
    /// This exists because there is no supported way to type into a SwiftUI
    /// text field from the command line. `simctl` has no keyboard input, and
    /// driving the Simulator with AppleScript needs the field focused first and
    /// accessibility permissions granted. A launch argument was faster than
    /// either. `UserDefaults` reads `-key value` launch arguments for free,
    /// which is the standard trick for this.
    private func runLaunchArguments() {
        #if DEBUG
        // `-seedArchive showcase` fills the calendar so it can be looked at.
        //
        // Runs before the guesses, and the order is load-bearing: the seed
        // replaces the whole outcome map, so a find recorded before it is
        // wiped by it. Seeding the world and then playing in it is also the
        // only order that means anything.
        //
        // Seeding the outcome map directly rather than playing boards, because
        // the alternative is seventy-nine loads of the word lists and seventy-
        // nine completed racks to produce a picture. The outcome map IS the
        // archive's whole state, so writing it is not a shortcut around the
        // feature, it is the feature's input.
        // `-seedArchive bea` is handled in the load path instead, because it
        // has to finish before the app reports itself ready.
        if let spec = UserDefaults.standard.string(forKey: "seedArchive") {
            seedArchive(spec)
        }
        // `-archiveDay 7` opens the board from seven days ago at launch.
        //
        // The board itself cannot be reached without a tap, and the meter grows
        // a row on an archive board, so without this the layout budget for that
        // row could only be reasoned about. Same argument as `-revealCard`.
        let back = UserDefaults.standard.integer(forKey: "archiveDay")
        if back > 0 {
            Task {
                await self.openArchiveDay(storageDay: Self.todayStorageIndex - back)
                // Opening a day closes any card, so `-revealCard` opens again
                // over the past board, which is the board it is asked about.
                if let word = UserDefaults.standard.string(forKey: "revealCard") {
                    self.moment = .sourceWord(word: word)
                }
            }
        }
        // `-guesses a,b,c` goes through the typed path, so arbitrary strings
        // (including ones the rack cannot spell) can still be tested.
        if let raw = UserDefaults.standard.string(forKey: "guesses") {
            for word in raw.split(separator: ",") {
                guess = String(word)
                submitTyped()
            }
        }
        // `-tapWords motorway,tram` goes through the TILE path: each letter is
        // resolved to a specific unused tile id and placed, exactly as tapping
        // would. This is what verifies duplicate-letter handling headlessly,
        // since `motorway` needs two distinct `o` tiles.
        if let raw = UserDefaults.standard.string(forKey: "tapWords") {
            for word in raw.split(separator: ",") {
                clear()
                for letter in word { addLetter(String(letter)) }
                submit()
            }
        }
        // `-resetProgress 1` starts from a phone that has never been played:
        // the app's init erases the whole store before anything reads it, so
        // the board is empty and the source word can be found for real. By
        // the time this runs the board is already empty; clearing it here is
        // what the flag did before that erase existed, and costs one save.
        if UserDefaults.standard.bool(forKey: "resetProgress") {
            found.removeAll()
            // Otherwise a day that was already complete keeps `completionSeen`
            // from load, and finishing the fresh board would celebrate nothing.
            completionSeen = false
            foundDidChange()
        }
        // `-replaySource 1` clears the day and then plays the source word
        // through the ordinary path: compose it tile by tile and submit. That
        // means the haptic, the feedback line, the card and the save all happen
        // exactly as they would in play, rather than the card being poked
        // directly into view.
        if UserDefaults.standard.bool(forKey: "replaySource"), let puzzle {
            found.removeAll()
            completionSeen = false
            clear()
            for letter in puzzle.sourceWord { addLetter(String(letter)) }
            submit()
        }
        // `-revealCard withdraw` opens the source reveal for a named word,
        // whatever today's crown is.
        //
        // `-replaySource 1` above is the honest path and stays the way to check
        // the moment itself. It can only ever show today's card, though, and
        // the question the reveal's detent asks is about content length: the
        // shortest entry in the corpus is 34 characters and the longest is
        // 1,787, and reaching both through real play would mean waiting for two
        // particular days to come round. This pokes the card into view for a
        // chosen word so that both ends can be looked at in one sitting.
        //
        // Every entry is loaded into `sourceEntries`, so a named word gets its
        // real definition and etymology rather than a stand-in. An unknown word
        // opens the no-entry fallback, which is a case worth being able to see
        // on demand too.
        if let word = UserDefaults.standard.string(forKey: "revealCard") {
            moment = .sourceWord(word: word)
        }
        // `-definitionCard tulpa` opens the found-word definition card for a
        // named word, the same favour `-revealCard` does for the crown.
        //
        // It exists for the credit line rather than for the layout. Whether a
        // card says "Written for this game." or credits Wiktionary depends on
        // the word, and the 38 words where the answer is the interesting one
        // are scattered across the year: reaching `tulpa` through play means
        // waiting for a rack that forms it and then finding it. This opens any
        // word's card with its real gloss and its real provenance.
        //
        // Always `.rare`, because the category only picks the card's colour and
        // the credit line does not read it. Rare is also the rung most of the
        // odd words actually sit on.
        if let word = UserDefaults.standard.string(forKey: "definitionCard") {
            moment = .definition(word: word, category: .rare)
        }
        // `-hapticLadder 1` plays all four rungs in order, spaced far enough
        // apart to be told apart: tile tap, find, source word, completion.
        //
        // Judging a find on its own says nothing. The question the change was
        // made to answer is whether it sits clearly above a tap and clearly
        // below the crown, and that is a question about three gaps rather than
        // one strength, so all four have to arrive in one sitting.
        //
        // The spacing is set by the patterns rather than by taste: the source
        // word runs 0.5s and the completion 1.1s, so 1.8s leaves a clear rest
        // between the end of one and the start of the next. None of it is felt
        // on a simulator, which has no haptics hardware at all.
        if UserDefaults.standard.bool(forKey: "hapticLadder") {
            Task { @MainActor in
                Feel.tilePress()
                try? await Task.sleep(for: .seconds(1.8))
                Feel.find()
                try? await Task.sleep(for: .seconds(1.8))
                Feel.sourceWord()
                try? await Task.sleep(for: .seconds(1.8))
                Feel.completion()
            }
        }
        // `-seedRuns 3` keeps a run on each of the three days before today,
        // for Peach rush's streak. Before `-timedRun`, so today's run joins it.
        let seededRuns = UserDefaults.standard.integer(forKey: "seedRuns")
        if seededRuns > 0 {
            for back in 1...seededRuns {
                storage.recordRun(RunRecord(day: Self.todayStorageIndex - back, words: [], points: 0,
                                            peachFound: false, endedEarly: false, secondsLeft: 0,
                                            length: 90))
            }
            refreshRunOffer()
        }
        // `-timedRun` lands a run in a chosen state. Before `-seedBoard`, so a
        // run can be played and then the basket seeded after it, the order
        // the rule allows. See `runTimedRunHook`.
        runTimedRunHook()
        // `-seedBoard almost`, `-seedBoard full` or `-seedBoard 24`.
        if let spec = UserDefaults.standard.string(forKey: "seedBoard") {
            seedBoard(spec)
        }
        // `-endBoard 1` ends the board after any seed, for the pictures.
        if UserDefaults.standard.bool(forKey: "endBoard") { endBoard() }
        // `-seedOutcome cleared` writes the board's day as reached only that
        // far, on the day itself, and leaves its words alone: a record below
        // its board, which a word demoted out of the basket leaves behind and
        // no find can write. After `-seedBoard`, so the seed's own record is
        // the one replaced. `played`, `cleared` or `basket`.
        if let name = UserDefaults.standard.string(forKey: "seedOutcome"),
           let reached = ["played": DayOutcome.played, "cleared": DayOutcome.cleared,
                          "basket": DayOutcome.basket][name],
           let day = storageDayIndex {
            storage.recordOutcome(dayIndex: day, DayOutcome(reached: reached, on: day, fromStreak: false))
        }
        // `-findSource 1` finds the board's source word through the tile path,
        // after any seed, so a test can watch the submit that finds it without
        // knowing the day's word. `-tapWords` runs before the seed and needs
        // the word spelled out.
        if UserDefaults.standard.bool(forKey: "findSource"), let source = puzzle?.sourceWord {
            clear()
            for letter in source { addLetter(String(letter)) }
            submit()
        }
        // `-findMythic 1` finds the board's first Mythic word, alphabetically,
        // through the same path, so a test can watch a Mythic found by play.
        if UserDefaults.standard.bool(forKey: "findMythic"),
           let mythic = puzzle?.mythicWords.sorted().first {
            clear()
            for letter in mythic { addLetter(String(letter)) }
            submit()
        }
        // `-tapTiles 4,1,6` places those rack POSITIONS, exercising `addTile`
        // itself rather than the letter lookup, and leaves the result on the
        // stick without submitting. Positions, not ids, so a caller does not
        // need to know the internal numbering.
        if let raw = UserDefaults.standard.string(forKey: "tapTiles") {
            clear()
            for token in raw.split(separator: ",") {
                if let position = Int(token), rackOrder.indices.contains(position) {
                    addTile(rackOrder[position])
                }
            }
        }
        // **A seeded launch acts as Play** (28 November 2026). It skips the
        // title onto today's board, as every UI test written before the start
        // expects, so it shows the letters and today's run goes. `-coldStart
        // 1` asks for the start instead. A run's own seed (`-timedRun`) and
        // the title (`-showTitle 1`) leave the mark alone, so the run is
        // offered as on a phone.
        if TitleSchedule.skipsThisProcess, !UserDefaults.standard.bool(forKey: "coldStart"),
           UserDefaults.standard.string(forKey: "timedRun") == nil {
            showTodaysLetters()
        }
        #endif
    }

    #if DEBUG
    /// Fill the board with a realistic set of finds, for judging the visual
    /// work without playing a game by hand first.
    ///
    /// The next work is the found list, the rarity colours and the tier meter,
    /// and none of that can be judged against a board holding three words. The
    /// preview loop is about three seconds; replaying a board by hand is
    /// minutes, and that asymmetry is the reason this exists.
    ///
    /// Two specs, because they answer different questions:
    ///
    ///   `almost`  every set word but one, plus a third of each off-page rung.
    ///             The most interesting state for the tier meter: high, with the
    ///             completion crown still out of reach.
    ///   `<count>` roughly that many words, spread across the four bands in
    ///             proportion to their sizes, so the rarity mix looks like real
    ///             play rather than one colour repeated.
    ///   `outside` one find outside the basket and none in it, the first of
    ///             the off-page bands that has a word: the first find that
    ///             offers the board's end without a basket word.
    ///   `mixed`   every third basket word left out, shortest first, as the
    ///             web's pictures of the missed words pick them, and the peach
    ///             of a word found; `mixed-peach` leaves it out too.
    ///
    /// Deliberately deterministic (bands are sorted, picks are strided) so two
    /// screenshots of the same spec are comparable. Random picks would make
    /// every visual diff noisy.
    ///
    /// It writes through `foundDidChange`, the same path a real find takes, so
    /// seeding exercises persistence rather than bypassing it. That makes this
    /// a live check of the thing it sits next to, and means it cannot drift into
    /// a second way of writing saved state.
    ///
    /// `#if DEBUG` compiles it out of Release, so it is unreachable in any build
    /// that ships. It is also therefore unavailable on the device builds, which
    /// are Release.
    func seedBoard(_ spec: String) {
        guard let puzzle else { return }

        /// Every nth word of a sorted band, so the choice is stable.
        func stride(_ band: Set<String>, keeping fraction: Int) -> [String] {
            let sorted = band.sorted()
            guard fraction > 1 else { return sorted }
            return sorted.enumerated().compactMap { $0.offset % fraction == 0 ? $0.element : nil }
        }

        var picks: [String]
        if spec == "hierarchy" {
            // Everything except the source word and one other set word, so a
            // single session can reach both remaining beats: find the source
            // word for level three, then the last set word for level four.
            // Tile taps and an ordinary find come free on the way.
            picks = puzzle.commonWords.sorted()
                .filter { $0 != puzzle.sourceWord }
                .dropLast()
                .map { $0 }
            picks += stride(puzzle.uncommonWords, keeping: 4)
        } else if spec == "source-last" {
            // Every set word but the source word, so finding it completes the
            // basket: the one submit that is both beats at once.
            picks = puzzle.commonWords.sorted().filter { $0 != puzzle.sourceWord }
        } else if spec == "full" {
            // Every set word: the basket really is full. It lands complete, so
            // the celebration is marked seen below rather than played.
            picks = puzzle.commonWords.sorted()
        } else if spec == "almost" {
            // All but one set word: the meter sits just under the crown.
            picks = puzzle.commonWords.sorted().dropLast().map { $0 }
            picks += stride(puzzle.uncommonWords, keeping: 3)
            picks += stride(puzzle.rareWords, keeping: 3)
            picks += stride(puzzle.mythicWords, keeping: 3)
        } else if spec == "mixed" || spec == "mixed-peach" {
            let others = puzzle.commonWords.filter { $0 != puzzle.sourceWord }
                .sorted { $0.count != $1.count ? $0.count < $1.count : $0 < $1 }
            picks = others.enumerated().compactMap { $0.offset % 3 == 0 ? nil : $0.element }
            if spec == "mixed" { picks.append(puzzle.sourceWord) }
        } else if spec == "outside" {
            picks = [puzzle.uncommonWords, puzzle.rareWords, puzzle.mythicWords]
                .lazy.compactMap { $0.sorted().first }.prefix(1).map { $0 }
        } else if let target = Int(spec), target > 0 {
            // Weighted toward the set, because that is what real play looks
            // like: common words come first and off-page finds are the
            // occasional bonus. An earlier version spread proportionally to
            // BAND SIZE, which is dominated by the rare band, and produced
            // boards with four set words against twenty off-page. That is a
            // board no player would ever have.
            let setShare = Int((Double(target) * 0.62).rounded())
            picks = Array(puzzle.commonWords.sorted().prefix(setShare))

            // The remainder favours the rungs in the order they are actually
            // stumbled into: mostly uncommon, some rare, the odd mythic.
            let remainder = max(0, target - picks.count)
            let weights: [(Set<String>, Double)] = [
                (puzzle.uncommonWords, 0.55),
                (puzzle.rareWords, 0.33),
                (puzzle.mythicWords, 0.12),
            ]
            for (band, weight) in weights {
                let share = Int((Double(remainder) * weight).rounded())
                picks += Array(band.sorted().prefix(share))
            }
        } else {
            return
        }

        // **The day is cleared first.** Seeding means "the board is exactly
        // this", so it overwrites rather than merges.
        //
        // The bug this fixes: seeding used to add to whatever was restored from
        // storage, so on a day already saved as complete every seeded word was
        // already present and the flag silently did nothing. The board looked
        // untouched and the flag looked broken. A seed that no-ops when a save
        // exists is worse than no seed, because it looks like it worked.
        //
        // Clearing here rather than requiring `-resetProgress` alongside it,
        // because the correct behaviour should not depend on remembering to
        // pass a second flag. `-resetProgress` still exists for an empty board.
        found.removeAll()
        for word in picks {
            found.insert(word, at: 0)
        }
        // Recomputed from the SEEDED board, not carried over from the saved one.
        // A seed that lands short of completion must still be able to celebrate
        // when it is finished, and a seed that lands complete must not
        // celebrate a peak that was not played.
        completionSeen = isComplete(computeTier(found: Set(found), puzzle: puzzle))
        foundDidChange()
    }

    /// Finds the next word not yet found, through the tile path, as a tap
    /// would: `-exposeFindNext 1` puts a button for it on the board, so a
    /// test can move the rank up in front of it without knowing a word.
    ///
    /// Set words first, then the uncommon and the rare, each band sorted. The
    /// source word and the Mythic band are left out: the source's find has
    /// its own moment and a Mythic its glint, and either would be a second
    /// thing happening at the rank's change. While the source word is still
    /// to find, it never fills the basket.
    ///
    /// `offPage` skips the set words, so a find can't fill the basket at all:
    /// the crown's check makes an ordinary find with one set word left.
    func findNextWord(offPage: Bool = false) {
        guard let puzzle else { return }
        let set = offPage ? [] : puzzle.commonWords.subtracting([puzzle.sourceWord]).sorted()
        let order = set + puzzle.uncommonWords.sorted() + puzzle.rareWords.sorted()
        guard let word = order.first(where: { !found.contains($0) }) else { return }
        clear()
        for letter in word { addLetter(String(letter)) }
        submit()
    }

    /// Finds the next words, one at a time and as above, until the rank
    /// changes, so a test reaches each rank in one tap rather than one tap a
    /// word. The last find is the one that takes the rank up.
    func findToNextRank() {
        let rank = standing?.index
        while standing?.index == rank {
            let before = found.count
            findNextWord()
            guard found.count > before else { return }
        }
    }

    /// Finds every set word still missing, the peach of a word last, so the
    /// last find is the one that fills the basket and opens the completion
    /// card. With `-seedBoard almost` or `source-last`, that's one find.
    func fillTheBasket() {
        guard let puzzle else { return }
        let source = puzzle.sourceWord
        for word in puzzle.commonWords.filter({ !found.contains($0) })
            .sorted(by: { ($0 == source ? 1 : 0, $0) < ($1 == source ? 1 : 0, $1) }) {
            clear()
            for letter in word { addLetter(String(letter)) }
            submit()
        }
    }
    #endif

    // MARK: Tile actions

    /// Place a specific tile. A tile already on the stick is ignored, matching
    /// the web reducer's `ADD_TILE` guard.
    /// A tile refused because it is already on the stick.
    ///
    /// The token exists so two refusals of the same tile in a row are two
    /// events rather than one unchanged value, which a view can animate from.
    struct Refusal: Equatable {
        let tile: Int
        let token: Int
    }

    private(set) var refusal: Refusal?
    private var refusalCount = 0

    func addTile(_ id: Int) {
        guard takesFinds else { return }
        guard !composing.contains(id) else {
            // Previously a silent return. A used tile now answers, because
            // "nothing happened" is indistinguishable from a dropped tap, and
            // on a rack with two of a letter this is an ordinary thing to do.
            refusalCount += 1
            refusal = Refusal(tile: id, token: refusalCount)
            #if TAP_RECORDER
            TapRecorder.shared.record(
                .refused, tile: id, letter: tiles.first { $0.id == id }?.letter ?? "?"
            )
            #endif
            Feel.refuse()
            return
        }
        composing.append(id)
        // Starting a word ends the last one's message.
        //
        // The feedback and the composed word now share one slot: the message
        // renders inside the compose well, where it replaces the placeholder.
        // See `ComposingStick`. Merely hiding it while letters are on the stick
        // would look equivalent and is not, because deleting back to an empty
        // well would bring a stale rejection back.
        //
        // `feedbackSeq` is deliberately NOT bumped. That counter drives the
        // VoiceOver announcement, and clearing a message is not an event worth
        // speaking; bumping it here would announce the empty string every time
        // a tile landed.
        feedback = .none
        #if TAP_RECORDER
        TapRecorder.shared.record(
            .commit, tile: id, letter: tiles.first { $0.id == id }?.letter ?? "?"
        )
        #endif
        Feel.tilePress()
        // Here and not in the refusal above: a used tile is refused with a
        // haptic and a shake, and no sound, as the web disables used tiles.
        sound(.tick)
    }

    /// Place the first unused tile bearing this letter, in rack order.
    ///
    /// The keyboard path in the web version, kept here for the tap-driven test
    /// hook. "First unused in rack order" is what makes typing `oo` consume two
    /// different tiles rather than failing on the second.
    ///
    /// No haptic and no `tick`, where the web's keyboard path ticks: nothing a
    /// player touches reaches this, only launch hooks, and a hook that finds a
    /// word letter by letter should not play eight ticks before its find.
    func addLetter(_ letter: String) {
        guard takesFinds else { return }
        guard let id = rackOrder.first(where: { id in
            tiles.first { $0.id == id }?.letter == letter && !composing.contains(id)
        }) else { return }
        composing.append(id)
        // The same clearing `addTile` does, for the same reason. See there.
        feedback = .none
    }

    /// Remove the last placed tile, returning it to the rack.
    func removeLast() {
        guard !composing.isEmpty else { return }
        composing.removeLast()
    }

    /// Empty the stick.
    func clear() {
        composing.removeAll()
    }

    /// Reorder the rack for display.
    ///
    /// Note what this deliberately does not touch: `composing`. Because both
    /// lists hold ids, shuffling the display order cannot disturb a composition
    /// in progress. That correctness falls out of the id-based model rather than
    /// needing to be arranged.
    /// The button must stay unpredictable, so it cannot walk the daily's seed
    /// stream: it redraws at random and rejects, where the daily takes the next
    /// seeded permutation. Different recovery, same predicate, which is the half
    /// that has to agree. The rejection is silent by design; a "reshuffled you"
    /// tell would confirm the answer the rack just leaked.
    ///
    /// Every press asks for `shuffle`, the web's cue for it, a redraw included,
    /// so a redraw sounds like any other shuffle and gives nothing away. No
    /// haptic, as before.
    func shuffleRack() {
        guard let puzzle, takesFinds else { return }
        var draw = rackOrder
        rackOrder = guardedRackOrder(
            letters: puzzle.letters,
            word: puzzle.sourceWord
        ) { _ in
            draw.shuffle()
            return draw
        }
        sound(.shuffle)
    }

    /// Submit whatever is on the stick.
    func submit() {
        resolve(attempt(composedWord), word: composedWord)
        // The web version clears the stick on every outcome, valid or not, so a
        // rejected word does not have to be picked apart by hand.
        clear()
    }

    /// The word the well's flag can suggest: the letters "Not in the word
    /// list." refused, while that refusal is the line and nothing is picked.
    var refusedWord: String? {
        guard composing.isEmpty, case .refused(let word) = feedback else { return nil }
        return word
    }

    /// The confirmation, once the suggestion has been answered: only while
    /// that refusal is still the line, so an answer that comes after the
    /// player has typed on leaves nothing behind. Announced like any line.
    func suggested(_ word: String, sent: Bool) {
        guard refusedWord == word else { return }
        feedback = .suggested(sent: sent)
        feedbackSeq += 1
    }

    /// Submit the debug text field. Tapping is the primary path; this is kept
    /// only for headless testing of strings the rack cannot spell.
    func submitTyped() {
        resolve(attempt(guess), word: guess)
        guess = ""
    }

    private func attempt(_ word: String) -> GuessResult? {
        guard let puzzle, takesFinds else { return nil }
        // A running run checks "already found" against its own finds only.
        if let run, run.phase == .running {
            return validateGuess(word, puzzle: puzzle, found: Set(run.found))
        }
        return validateGuess(word, puzzle: puzzle, found: Set(found))
    }

    /// Everything that runs after `found` changes.
    ///
    /// This is the ONLY place progress is written, and it is reached only from a
    /// successful find. Tile taps, delete, clear and shuffle all mutate
    /// `composing`, never `found`, so none of them touches the disk. That is the
    /// same split the web version arrived at after a per-tap synchronous write
    /// caused input lag: key persistence on durable state, never on the
    /// keystroke path.
    ///
    /// `known` is the standing a find already computed to choose its beat, so
    /// the peak is judged once per find; seeding and resetting pass none.
    /// `holdingThePeak`: a run's words carried in, which never play the full
    /// basket's card where they land. See `carryOnBoard`.
    private func foundDidChange(known: TierStanding? = nil, holdingThePeak: Bool = false) {
        guard let puzzle, let day = storageDayIndex else { return }
        saveCount += 1
        // The same fact `recordDailyCleared` needs, and for a related reason:
        // it decides which store the words belong in, not only whether the
        // streak may move. See `saveDayProgress`.
        storage.saveDayProgress(dayIndex: day, sourceWord: puzzle.sourceWord,
                                found: found, fromArchive: isArchiveBoard)

        let standing = known ?? computeTier(found: Set(found), puzzle: puzzle)
        let today = Self.todayStorageIndex

        // The peak. Checked here rather than in `resolve` so it sees the board
        // after the find has landed, and so seeding reaches it too.
        //
        // No haptic here. A find chose its one beat in `resolve`, already
        // knowing whether it reached the peak; playing completion's here as
        // well is what started two patterns on the same submit.
        if reachesPeak(standing), !holdingThePeak {
            completionSeen = true
            moment = .completion(setTotal: standing.setTotal, score: standing.score)
        }

        // The archive's whole substance: what this board reached, kept.
        recordOutcome(standing: standing, day: day, today: today)
        rememberTodaysStage()

        // The basket's first find closes today's run offer.
        refreshRunOffer()

        if standing.index >= streakTierIndex && !streakRecordedThisSession {
            streakRecordedThisSession = true
            // Three facts, because the two indices are not enough. Yesterday
            // crossed at midnight and yesterday tapped in the calendar are the
            // same pair of numbers, and only this side knows which happened.
            // The engine decides what to do with that; see `recordDailyCleared`.
            storage.recordDailyCleared(dayIndex: day, todayIndex: today, fromArchive: isArchiveBoard)
            streak = storage.currentStreak(todayIndex: today)
        }
        writeDebugState()
    }

    /// Write how far this board got, under the archive's own key.
    ///
    /// **Never downgrades.** A completed day reopened after its words have been
    /// pruned starts from an empty list and climbs back up, and the first find on
    /// it must not overwrite the full basket it already earned with "played". The
    /// stored rung is the high-water mark, not the current one.
    ///
    /// `on` is today rather than the board's day, so a board caught up later says
    /// so and the calendar can tell "completed on the day" from "completed after
    /// the day". For the live daily the two are the same number.
    private func recordOutcome(standing: TierStanding, day: Int, today: Int) {
        // `played` means "found at least one word", which is the narrowed
        // definition of Incomplete. The `-resetProgress` hook calls
        // `foundDidChange` with an emptied board, and an empty board must not
        // claim to have been played: that is the difference between "no record"
        // and "you did not finish", which the calendar draws differently and
        // which is the whole reason the zero-find case was conceded.
        guard !found.isEmpty else { return }

        // Raise only, by the engine's rule, which the import from the web
        // shares, so the two can't drift.
        storage.raiseOutcome(dayIndex: day, reached: rungReached(standing), on: today)
    }

    /// Take a streak handed over by the web build, if the accept rule allows it.
    ///
    /// The rule itself lives in `GameStorage.adoptStreak`, where the other
    /// streak rules live and where the dead-streak rejection can be tested. All
    /// this adds is the two things only the model knows: what day it is, and
    /// that the displayed number needs refreshing.
    ///
    /// Today is computed here rather than read from `storageDayIndex`, which is
    /// nil until `load()` has run. A link can arrive before that on a cold
    /// launch, which would otherwise drop the transfer silently. `Self.now` so
    /// `-dayOffset` drives this path too, the same as every other day-sensitive
    /// call.
    ///
    /// See `StreakTransfer` for why this exists and when it should be removed.
    @discardableResult
    func adoptTransferredStreak(_ transfer: StreakTransfer) -> Bool {
        let today = dayIndex(Self.now, epoch: storageEpoch, timeZone: .current)
        let took = storage.adoptStreak(
            count: transfer.count,
            lastClearedDayIndex: transfer.lastClearedDayIndex,
            todayIndex: today
        )
        // `streak` is a snapshot taken at load, so a warm app that accepts a
        // transfer would write storage and go on showing the old number.
        if took { streak = storage.currentStreak(todayIndex: today) }
        return took
    }

    // MARK: Days from the web

    /// What a pasted text would bring, or nil when it isn't days copied from
    /// the web's transfer page. Writes nothing: the question reads this.
    ///
    /// **Waits for the word lists and the one-time back-fill first** (rule 10):
    /// the calendar gives each day's crown, and the back-fill writes the
    /// floors an import must not get ahead of. `.ready` comes after both.
    func planDaysImport(_ text: String) async -> DaysImportPlan? {
        while case .loading = phase {
            try? await Task.sleep(for: .milliseconds(100))
        }
        guard case .ready = phase, let lexicon, let transfer = DaysTransfer(text: text) else {
            return nil
        }
        let first = Self.firstPlayableStorageIndex
        return storage.planImport(
            transfer, todayIndex: Self.todayStorageIndex, firstPlayableDayIndex: first
        ) { day in
            PeachEngine.sourceWord(calendar: lexicon.calendar, dailyIndex: day - first)
        }
    }

    /// Bring the planned days in, then read the board on screen again.
    ///
    /// **The board is reloaded before anything can save over it** (rule 1). The
    /// model holds the day's words in memory and the next find saves that list,
    /// so a merge into the stored words while the board still held the old
    /// list would be erased by one more word. Settings is a sheet over the
    /// board, so no find can land while this runs, and the reload happens
    /// before the sheet can close.
    func importDays(_ plan: DaysImportPlan) async -> DaysImportResult? {
        guard case .ready = phase, let lexicon else { return nil }
        let puzzles = await Self.buildPuzzles(storageDays: plan.days.keys.sorted(), lexicon: lexicon)
        let result = storage.applyImport(
            plan, todayIndex: Self.todayStorageIndex,
            firstPlayableDayIndex: Self.firstPlayableStorageIndex, puzzles: puzzles
        )
        if let puzzle, let day = storageDayIndex {
            adopt(puzzle, storageDay: day, isArchive: isArchiveBoard)
        }
        return result
    }

    #if DEBUG
    /// A days payload made from this app's own calendar, for the UI test
    /// `-pasteDays sample`: today and the two days before, each with its crown
    /// found, and a streak of three ending today. It goes through the same
    /// parse, question and import as a paste.
    func sampleDaysPayload() -> String? {
        guard let lexicon else { return nil }
        let today = Self.todayStorageIndex
        let first = Self.firstPlayableStorageIndex
        var days: [String: Any] = [:]
        for day in (today - 2)...today {
            guard let crown = PeachEngine.sourceWord(calendar: lexicon.calendar, dailyIndex: day - first)
            else { return nil }
            days[String(day)] = ["sourceWord": crown, "found": [crown]]
        }
        let body: [String: Any] = [
            "v": 1, "streak": ["count": 3, "lastClearedDayIndex": today], "days": days,
        ]
        guard let data = try? JSONSerialization.data(withJSONObject: body) else { return nil }
        let base64url = data.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return "Peach of a Word days: " + base64url
    }
    #endif

    // MARK: The archive

    /// Expand a transferred streak run into per-day outcomes. Once.
    ///
    /// Called at every launch and does nothing after the first, because the run
    /// it reads is destroyed by the first clear after a missed day: a streak is a
    /// run-length encoding of cleared days, and `recordDailyCleared` sets the
    /// count back to 1 rather than remembering what it was. Adopting a transfer
    /// re-arms it, since the link can land after the app has already launched.
    ///
    /// The clamp matters more than it looks: Bea's seventy days start nine days
    /// after the daily epoch, so today nothing is trimmed, and a longer run or a
    /// re-anchored `dailyEpoch` would otherwise write outcomes for dates that
    /// have no board at all.
    /// Build the archive's history once, on the first launch that has one.
    ///
    /// **The days that still hold words are classified before the run fills the
    /// rest, and that ordering is the whole point.** The streak establishes only
    /// that a day reached the rank; a day whose words survive can say whether the
    /// basket filled. Those words are pruned to a fortnight and this write is
    /// never revised, so a recent basket day either keeps its heart here or
    /// loses it permanently.
    ///
    /// The puzzles are built first, off the main actor, because classifying
    /// needs one per day and the engine's hook is synchronous. At most fourteen,
    /// bounded by the prune rather than by the length of the run.
    @discardableResult
    private func backFillArchive() async -> BackFillCounts {
        guard let lexicon else { return BackFillCounts(fromPlay: 0, fromStreak: 0) }
        // Asked before the puzzles are built, not after. The engine would refuse
        // a second expansion anyway, but only once this has already rebuilt a
        // fortnight of boards to hand it a classifier it will not call.
        guard !storage.hasBackFilledOutcomes() else {
            return BackFillCounts(fromPlay: 0, fromStreak: 0)
        }

        // Four at a time. `createPuzzle` is 93.5ms in Release and 887ms in
        // Debug on this Mac, measured by `peach-bench`, so a fortnight of them
        // in a row is about 1.3 seconds added to the one launch that does this.
        // Built concurrently it is a quarter of that, and the expansion still
        // finishes before anything can see a half filled calendar.
        // **Capped, where the prune used to cap it.** `daysWithProgress` was
        // bounded at fourteen by the prune, and the back-fill relied on that
        // without saying so. With every past day keeping its words the walk is
        // unbounded, and each day it walks costs a puzzle build. Held to the
        // most recent days, so the launch that does this costs what it was
        // measured at; the streak accounts for every day beyond, which is what
        // it was always going to do for days with no words at all. Days after
        // today are left out; see `backFillWalkDays`.
        let days = storage.backFillWalkDays(todayIndex: Self.todayStorageIndex)
        let puzzles = await Self.buildPuzzles(storageDays: days, lexicon: lexicon)

        return storage.backFillOutcomes(
            firstPlayableDayIndex: Self.firstPlayableStorageIndex
        ) { day, storedSourceWord, found in
            // The same mismatch rule `loadDayProgress` applies: a different
            // source word means the calendar moved and these words belong to
            // another puzzle.
            guard let puzzle = puzzles[day], puzzle.sourceWord == storedSourceWord else {
                return nil
            }
            return rungReached(computeTier(found: Set(found), puzzle: puzzle))
        }
    }

    /// Every day the calendar can draw, oldest first.
    ///
    /// Read once per sheet presentation rather than per cell: `allOutcomes`
    /// decodes the whole map, and doing that inside a `ForEach` over ninety rows
    /// is the kind of thing that is free at seventy-nine days and is not at four
    /// hundred.
    /// The title screen's week: the seven days ending today, marked as the
    /// calendar marks them.
    ///
    /// **Seven outcome reads, not `archiveDays()`.** That walks every day in
    /// history and is kept off the launch path on purpose, and the title is the
    /// launch path. Read fresh each time the title is drawn, so coming back from
    /// the board shows today as it now stands.
    func titleWeek() -> [ArchiveDay] {
        let today = Self.todayStorageIndex
        let first = max(Self.firstPlayableStorageIndex, today - 6)
        let peaches = peachDays(first...today)
        return (first...today).map { day in
            ArchiveDay(day: day, date: Self.date(forStorageDay: day),
                       mark: dayMark(for: day, outcome: storage.outcome(dayIndex: day),
                                     todayIndex: today),
                       isToday: day == today,
                       foundItsWord: peaches.contains(day))
        }
    }

    /// Whether today's board has words, from the board once it is today's and
    /// from the store before then, so the title can say so while the lists load.
    ///
    /// **The stored outcome, not the stored day.** An outcome is recorded only
    /// once a day has a word, where a day's entry can be saved empty: the Debug
    /// reset writes one, and "any stored day" then read as started.
    var todayStarted: Bool {
        if puzzle != nil, !isArchiveBoard { return !found.isEmpty }
        return storage.outcome(dayIndex: Self.todayStorageIndex) != nil
    }

    /// Whether today's board was ended, so the title's button says where it
    /// goes rather than "Continue". From the board once it's today's, and from
    /// the store before then, under the word today has once the lists are in.
    var todayEnded: Bool {
        if puzzle != nil, !isArchiveBoard { return boardEnded }
        return endedDays().contains(Self.todayStorageIndex)
    }

    // MARK: Seeing what you missed

    /// Whether the board takes a find: a run always takes its own, and the
    /// basket's board takes none once it has ended.
    private var takesFinds: Bool { run != nil || !boardEnded }

    /// Whether the board offers its end: the basket's board, not ended, after
    /// a first find of any kind, while a basket word or the peach of a word is
    /// still missing, and never on the start, where today's run is offered.
    var offersEnd: Bool {
        guard run == nil, !startUp, !boardEnded, !found.isEmpty, let standing else { return false }
        return standing.setFound < standing.setTotal
    }

    /// The basket words not found, the peach of a word among them: every
    /// common word, never an uncommon, rare or mythic one. Longest first.
    var missedWords: [String] {
        guard boardEnded, run == nil, let puzzle else { return [] }
        let have = Set(found)
        return puzzle.commonWords.filter { !have.contains($0) }
            .sorted { $0.count != $1.count ? $0.count > $1.count : $0 < $1 }
    }

    /// The rank the meter shows, for the question. Never the crown: the board
    /// is offered its end only while a basket word is missing.
    var rankName: String {
        let index = standing?.index ?? 0
        return Vocabulary.tierNames[min(index, Vocabulary.tierNames.count - 1)]
    }

    /// End the board on show, under its day and word. The store refuses a day
    /// with no finds, and then nothing changes here either. The rank, the
    /// streak and the outcome stay as they were.
    func endBoard() {
        guard let puzzle, let day = storageDayIndex, run == nil, !boardEnded,
              storage.endDay(dayIndex: day, sourceWord: puzzle.sourceWord) else { return }
        clear()
        boardEnded = true
        feedback = .none
        writeDebugState()
    }

    /// A missing word's card. The peach of a word's opens its own card with
    /// Close, no Share and no "You found": nothing was found to share, and the
    /// found peach's path (its reveal, the crown) never runs.
    func revealMissed(_ word: String) {
        guard let puzzle else { return }
        moment = word == puzzle.sourceWord
            ? .missedPeach(word: word)
            : .definition(word: word, category: .set)
    }

    /// Whether this phone has played at all: words on the board, any day's
    /// outcome, or a streak. Asked at the tap on Play, after any seed, so How
    /// to play is shown unasked only to a phone that has never played. Every
    /// day played since the archive shipped has an outcome, and the back-fill
    /// gave the days before it theirs.
    var hasAnyProgress: Bool {
        !found.isEmpty || !storage.allOutcomes().isEmpty || storedStreak > 0
    }

    /// The streak, from the store, so the title has it before the board does.
    var storedStreak: Int {
        storage.currentStreak(todayIndex: Self.todayStorageIndex)
    }

    /// Where today's peach has grown to, for the title: from today's board
    /// while it is the board in play, and from the store when it is not, which
    /// is mostly back on the title from a past day, and otherwise a launch
    /// that shows the title while the word lists load.
    ///
    /// - **A day with no words is First Sprout,** whatever is remembered: the
    ///   ladder's first rank starts at nothing.
    /// - **A started day draws the stage it last reached,** remembered at each
    ///   change, so a launch opens on it with no jump when the board arrives.
    /// - **Nil, the plain peach,** only for a day started before this build
    ///   remembered stages, and only until its board is read.
    ///
    /// **Today's board by its day, not by `isArchiveBoard`,** so a board left
    /// open past midnight never speaks for the new day, and today opened from
    /// the calendar still does.
    var todaysStage: GrowthStage? {
        let today = Self.todayStorageIndex
        if storageDayIndex == today, let standing {
            return GrowthStage(standing: standing)
        }
        guard storage.outcome(dayIndex: today) != nil else { return .firstSprout }
        return storage.rememberedStage(dayIndex: today)
    }

    /// Remember the stage of the board in play, when it is today's, for the
    /// title's next launch. Writes only a change; see `rememberStage`.
    private func rememberTodaysStage() {
        guard let day = storageDayIndex, day == Self.todayStorageIndex, let standing else { return }
        storage.rememberStage(GrowthStage(standing: standing), dayIndex: day)
    }

    func archiveDays() -> [ArchiveDay] {
        #if DEBUG
        // **A walk of the whole archive, counted so it can be kept off the
        // launch path.** It decodes every stored outcome and computes a mark
        // for every day in history to draw one month, so where it is called
        // from is worth knowing. A launch that never opens the archive must
        // report zero. See `ArchiveDaysCount`.
        #endif
        let outcomes = storage.allOutcomes()
        let today = Self.todayStorageIndex
        var indices = archiveDayIndices(
            firstPlayableDayIndex: Self.firstPlayableStorageIndex, todayIndex: today
        )

        // Draw the rest of the current month, so a month page is a whole month.
        //
        // **This used to stop at the end of today's week, and that cap was a
        // landing requirement rather than a calendar one.** The sheet scrolled
        // every month at once and had to put today's row at the end of the
        // content, so anything drawn below today pushed it off the bottom. The
        // sheet now shows one month at a time and has nothing to land on, so the
        // cap bought nothing and cost the shape of a calendar: a month page that
        // stops mid-month is not a page of a calendar.
        //
        // Days after today are `.notYet`, which is the state that needed
        // somewhere to appear in the first place.
        let calendar = Foundation.Calendar.current
        let todayDate = Self.date(forStorageDay: today)
        let daysLeft = calendar.range(of: .day, in: .month, for: todayDate).flatMap { month in
            calendar.dateComponents([.day], from: todayDate).day.map { month.count - $0 }
        } ?? 0
        if daysLeft > 0 { indices += (1...daysLeft).map { today + $0 } }

        let peaches = peachDays(indices.filter { $0 <= today })
        return indices.map { day in
            ArchiveDay(
                day: day,
                date: Self.date(forStorageDay: day),
                mark: dayMark(for: day, outcome: outcomes[day], todayIndex: today),
                isToday: day == today,
                foundItsWord: peaches.contains(day)
            )
        }
    }

    /// The days among `days` you found the peach of a word on: the calendar's
    /// peach. Each day's word from the calendar once the word lists are in, and
    /// the stored word before then. See `daysWithTheirWordFound`, whose rule is
    /// the restore's, so a peach says what opening the day would show.
    private func peachDays(_ days: some Sequence<Int>) -> Set<Int> {
        let calendar = lexicon?.calendar
        return storage.daysWithTheirWordFound(days) { day in
            calendar.flatMap {
                PeachEngine.sourceWord(calendar: $0, dailyIndex: day - Self.firstPlayableStorageIndex)
            }
        }
    }

    /// Open a past board.
    ///
    /// **The one gate.** Every route to a past board comes through here, so the
    /// StoreKit version of `ArchiveAccess` is a swap rather than an audit.
    ///
    /// A future day is refused outright rather than trusted to the grid: the
    /// calendar is computable arbitrarily far ahead, and handing out tomorrow's
    /// board is the one mistake this cannot take back.
    @discardableResult
    func openArchiveDay(storageDay: Int) async -> Bool {
        guard access.canPlayArchive, let lexicon else { return false }
        let today = Self.todayStorageIndex
        guard storageDay >= Self.firstPlayableStorageIndex, storageDay <= today else {
            return false
        }

        let daily = storageDay - Self.firstPlayableStorageIndex
        guard let p = await Self.buildPuzzle(dailyIndex: daily, lexicon: lexicon) else {
            return false
        }
        adopt(p, storageDay: storageDay, isArchive: storageDay != today)
        // A past board has its own streak state to record, or rather has none:
        // this flag guards one write per session and the session is now on a
        // different board.
        streakRecordedThisSession = false
        clear()
        moment = nil
        feedback = .none
        writeDebugState()
        return true
    }

    /// "A day at random": a past board, one not finished if any is left.
    ///
    /// Drawn by `randomPastDay`, which never gives today or a day to come, and
    /// opened through `openArchiveDay`, the archive's one gate. A walk of every
    /// stored outcome, which is fine on a tap and is why it is not on the
    /// title's launch path.
    @discardableResult
    func openRandomPastDay() async -> Bool {
        var generator = SystemRandomNumberGenerator()
        guard let day = randomPastDay(
            firstPlayableDayIndex: Self.firstPlayableStorageIndex,
            todayIndex: Self.todayStorageIndex,
            outcomes: storage.allOutcomes(),
            ended: endedDays(),
            using: &generator
        ) else { return false }
        return await openArchiveDay(storageDay: day)
    }

    /// The days whose board was ended under the word each has now: the
    /// calendar's word once the word lists are in, and before then the word it
    /// was ended under. The same rule as `peachDays`.
    private func endedDays() -> Set<Int> {
        let calendar = lexicon?.calendar
        return storage.endedDays { day in
            calendar.flatMap {
                PeachEngine.sourceWord(calendar: $0, dailyIndex: day - Self.firstPlayableStorageIndex)
            }
        }
    }

    /// Go back to the live daily.
    func returnToToday() async {
        await openArchiveDay(storageDay: Self.todayStorageIndex)
    }

    #if DEBUG
    /// Fill the calendar with a history worth looking at.
    ///
    /// **`showcase` is shaped like Bea's, not like a swatch sheet.** Seventy
    /// consecutive transferred days and then a short tail of days played here,
    /// because a long stretch of one state is what her calendar actually is and
    /// the question worth asking of it is whether that reads as achievement or
    /// as a wall. A grid with one of each state evenly spaced would answer a
    /// question nobody has.
    ///
    /// Everything is written straight into the outcome map. That is not a
    /// shortcut past the feature: the map is the feature's entire persisted
    /// state, and the alternative is completing seventy-nine racks to produce a
    /// picture.
    func seedArchive(_ spec: String) {
        guard spec == "showcase" else { return }
        let first = Self.firstPlayableStorageIndex
        let today = Self.todayStorageIndex
        guard today - first >= 9 else { return }

        // Built whole and written once, so the seed is authoritative. Adding to
        // whatever is already on the device produced a calendar with two cells
        // that were meant to be empty showing an earlier seed's values, which is
        // a picture that lies about the thing it exists to let you look at.
        var seeded: [Int: DayOutcome] = [:]

        // The transferred run: cleared, never a basket, because the web never
        // recorded basket completion and the back-fill cannot invent it.
        let runEnd = today - 9
        for day in max(first, runEnd - 69)...runEnd {
            seeded[day] = DayOutcome(reached: DayOutcome.cleared, on: day, fromStreak: true)
        }

        // The tail, played here. One of each remaining state, adjacent, so they
        // are judged against each other rather than one at a time.
        let tail: [(offset: Int, reached: Int, caughtUpLater: Bool)] = [
            (8, DayOutcome.played, false),    // started, below the rank
            (6, DayOutcome.cleared, false),   // finished on the day
            (5, DayOutcome.basket, false),    // basket on the day
            (4, DayOutcome.cleared, true),    // finished after the day
            (3, DayOutcome.basket, true),     // basket after the day
            (1, DayOutcome.cleared, false),   // finished on the day
        ]
        for entry in tail {
            let day = today - entry.offset
            seeded[day] = DayOutcome(
                reached: entry.reached,
                on: entry.caughtUpLater ? today : day,
                fromStreak: false
            )
        }
        storage.seeding.replaceOutcomes(seeded)
        // Offsets 7, 2 and 0 are deliberately left unwritten: two gaps and
        // today itself, so "no record" and the today ring are both on screen.
    }

    /// Bea's phone as it will be on merge day, before its first open.
    ///
    /// **The showcase seed plants the answer; this one plants the question.** It
    /// writes the inputs the back-fill reads, a live streak pair and the found
    /// words the prune is still holding, then runs the back-fill exactly as the
    /// first launch after a merge will. What appears on the calendar is the
    /// feature's own output rather than a picture of what it is supposed to
    /// produce, which is the only way to see the one write that is never
    /// revised before it happens on her phone.
    ///
    /// The run is anchored on the snapshot: 70 days ending at storage day 251,
    /// which is 2026-09-09, extended to yesterday because the run is still
    /// alive. Nothing here is hard-coded to today's date.
    func seedBea() async {
        guard let lexicon else { return }
        let first = Self.firstPlayableStorageIndex
        let today = Self.todayStorageIndex
        // Alive through yesterday, which is what keeps the pair live without
        // claiming today's board has been cleared.
        let last = today - 1
        guard last >= Self.snapshotLastCleared else { return }
        let count = 70 + (last - Self.snapshotLastCleared)
        guard last - count + 1 >= first else { return }

        // The store is already empty: the app's init erases it for any
        // `-seedArchive` before this runs (#73).

        // No outcomes, and the expansion not yet run. Armed explicitly rather
        // than through `adoptStreak`, which re-arms only when it takes: run
        // twice, it refuses a count that does not beat the live one, and the
        // seed would clear the days without arming anything.
        storage.seeding.rearmBackFill()
        _ = storage.adoptStreak(count: count, lastClearedDayIndex: last, todayIndex: today)

        // The days the prune would still be holding words for. Fourteen is the
        // cap; today is left alone because the live board owns it.
        for back in 1...(Self.seededDayCount) {
            let day = today - back
            guard day >= first else { continue }
            guard let puzzle = await Self.buildPuzzle(
                dailyIndex: day - first, lexicon: lexicon
            ) else { continue }

            // The basket days are every set word the rack can spell, taken from
            // the puzzle rather than invented, because a plausible looking list
            // that is one word short reconstructs as `cleared` and the heart
            // never appears.
            let setWords = puzzle.commonWords.sorted()
            let found: [String]
            switch back {
            case 1, 4, 9: found = setWords
            case 13: found = Array(setWords.prefix(1))
            default: found = Self.wordsReachingTheRank(in: puzzle, from: setWords)
            }
            storage.saveDayProgress(
                dayIndex: day, sourceWord: puzzle.sourceWord, found: found,
                fromArchive: true
            )
        }

        await backFillArchive()
    }

    /// Days of found words the seed writes behind today.
    ///
    /// Its own number rather than the back-fill's cap, which it used to borrow.
    /// The two were the same while the prune bounded both; they answer different
    /// questions and only coincidentally agreed.
    static let seededDayCount = 13

    /// The storage day index of 2026-09-09, the day the streak snapshot was
    /// taken, when the stored pair read `count: 70, lastClearedDayIndex: 251`.
    static let snapshotLastCleared = 251

    /// The shortest prefix of the set words that reaches the streak rank.
    ///
    /// Built by asking the real rule rather than by guessing a count: the rank
    /// is a fraction of par, so how many words it takes differs per board.
    static func wordsReachingTheRank(in puzzle: Puzzle, from words: [String]) -> [String] {
        var found: [String] = []
        for word in words {
            found.append(word)
            if rungReached(computeTier(found: Set(found), puzzle: puzzle)) >= DayOutcome.cleared {
                return found
            }
        }
        return found
    }
    #endif

    /// A small JSON dump beside load_ms.txt, so relaunch and rollover checks can
    /// be scripted with `simctl get_app_container` rather than read off a
    /// screenshot. Debug builds only.
    private func writeDebugState() {
        #if DEBUG
        guard let docs = try? FileManager.default.url(
            for: .documentDirectory, in: .userDomainMask, appropriateFor: nil, create: true
        ) else { return }
        let payload = """
        {"storageDay":\(storageDayIndex ?? -1),"found":\(found.count),"streak":\(streak),"saves":\(saveCount)}
        """
        try? payload.write(to: docs.appendingPathComponent("state.json"),
                           atomically: true, encoding: .utf8)
        #endif
    }

    private func resolve(_ result: GuessResult?, word letters: String) {
        guard let result else { return }
        feedbackSeq += 1

        // An exhaustive switch over the engine's enum. Adding a case to
        // GuessResult would fail to compile here rather than silently falling
        // through, which is the whole point of it being an enum with associated
        // values rather than an object with a `kind` string.
        switch result {
        case .valid(let word, let score, let rung, let isSourceWord):
            // A run's find stays in the run until it ends. See `resolveRunFind`.
            if let run, run.phase == .running {
                resolveRunFind(word: word, score: score, rung: rung, isSourceWord: isSourceWord)
                return
            }
            found.insert(word, at: 0)
            if rung == .mythic { startGlint(word) }
            // One beat per find, chosen once it is known whether this find
            // reaches the peak: completion over the source word over an
            // ordinary find, the precedence the cards and the web's sounds
            // already have. Played before the save, where the find's haptic
            // always was, and its cue beside it, in `feel`.
            let standing = puzzle.map { computeTier(found: Set(found), puzzle: $0) }
            feel(result, completesBasket: standing.map(reachesPeak) ?? false)
            if isSourceWord {
                feedback = .sourceFound
                moment = .sourceWord(word: word)
            } else {
                feedback = .accepted(word: word, points: score, rung: rung)
            }
            // May replace the peach moment with the completion one, which is
            // the intended precedence.
            foundDidChange(known: standing)
        case .tooShort:
            // The rule without the scolding. "Too short." said nothing the
            // rest of the sentence did not, and cost 204pt of width at AX5 to
            // say it, which is the whole difference between a line that fits
            // the reserved height and one that truncates: 0.81 against 0.55,
            // measured against a 0.6 floor.
            //
            // The full stop stays, because the other two rejections have one
            // and all three land in the same slot. It costs 9.8pt at AX5,
            // which is 0.83 to 0.81, and buys the slot one voice.
            feedback = .rejected("Three letters or more.")
            Feel.reject()
            sound(cue(for: result, completesBasket: false))
        case .notAWord:
            // With its letters, which the well's flag can suggest. Shown and
            // said as before: see `Feedback.notInList`.
            feedback = .refused(word: letters.lowercased())
            Feel.reject()
            sound(cue(for: result, completesBasket: false))
        case .alreadyFound:
            feedback = .rejected("Already found.")
            Feel.reject()
            sound(cue(for: result, completesBasket: false))
        }
    }

    /// Whether a find that leaves the board standing like this is the one that
    /// reaches the peak: complete, and not celebrated yet.
    private func reachesPeak(_ standing: TierStanding) -> Bool {
        isComplete(standing) && !completionSeen
    }

    /// Play one accepted find: its haptic beat, and its cue beside it. Every
    /// accepted find goes through here.
    ///
    /// The beat and the cue are chosen from the same two facts by the same
    /// rule, `findBeat`, which `cue(for:completesBasket:)` is built on, so a
    /// find cannot feel like one moment and sound like another.
    private func feel(_ result: GuessResult, completesBasket: Bool) {
        guard case .valid(_, _, _, let isSourceWord) = result else { return }
        let beat = findBeat(isSourceWord: isSourceWord, completesBasket: completesBasket)
        #if DEBUG
        feltBeats.append(beat)
        #endif
        switch beat {
        case .find: Feel.find()
        case .sourceWord: Feel.sourceWord()
        case .completion: Feel.completion()
        }
        sound(cue(for: result, completesBasket: completesBasket))
    }

    /// Ask for a cue. Every sound the game makes goes through here.
    private func sound(_ cue: Cue) {
        // Off means no cue reaches the player at all, not a muted one: the
        // engine stays stopped, and `askedCues` records only what was handed
        // over, so `SoundSwitch` can hold the switch to nothing.
        guard SoundSetting.isOn else { return }
        #if DEBUG
        askedCues.append(cue)
        #endif
        sounds.play(cue)
        #if DEBUG
        sessionSeen = Sounds.sessionDescription
        #endif
    }

    /// The sound switch, turned in settings.
    func soundSwitched(on: Bool) {
        sounds.setOn(on)
    }
}

extension GameModel {
    /// Build today's puzzle off the main thread.
    ///
    /// `nonisolated` opts this one function out of the `@MainActor` isolation
    /// above, so the ~200 ms of file reading does not block the first frame.
    /// It can only return a `Puzzle` across that boundary because `Puzzle` is
    /// `Sendable`, which the engine declared long before there was a UI to
    /// consume it. That is the protocol-boundary design paying off.
    /// The word lists, the rarity pools and the calendar, held together.
    ///
    /// **Retained for the life of the app, and the cost was measured rather than
    /// assumed.** These used to be locals inside the build: every one of them was
    /// read, used once, and dropped, so opening any board paid the whole cold
    /// path. That was invisible while the only board was today's, because the
    /// cost was already inside launch. The archive makes it visible, once per
    /// tap.
    ///
    /// Measured on 2026-09-09, release, `phys_footprint` because that is what
    /// iOS jetsam measures: holding all four costs **54 MB**, and takes a board
    /// build from the 362 ms `docs/MEASUREMENTS.md` records on an iPhone 13 to
    /// roughly 86 ms. 54 MB on the oldest device the iOS 17 floor admits, a 3 GB
    /// iPhone XR, is a small fraction of the budget before jetsam, and the app
    /// already retains the definitions table and the etymology corpus.
    ///
    /// Verify the app's total on device with Xcode's memory gauge: that
    /// measurement covered these structures, not the app around them.
    struct Lexicon: Sendable {
        let dictionary: ListDictionary
        let common: ListWordSource
        let beyond70: ListWordSource
        let beyond95: ListWordSource
        let calendar: [String]
    }

    /// Read every list once. The expensive half of what used to be
    /// `loadLexicon`.
    nonisolated static func loadLexicon() async -> Result<Lexicon, Error> {
        await Task.detached(priority: .userInitiated) {
            do {
                let data = try bundledDataDirectory()

                let enable = try readWordList("enable.txt", in: data)
                let additions = try readWordList("scowl95-additions.txt", in: data)
                let common = try readWordList("common-pool.txt", in: data)
                let beyond70 = try readWordList("beyond-size-70.txt", in: data)
                let beyond95 = try readWordList("beyond-size-95.txt", in: data)

                let calendarURL = data.appendingPathComponent("daily-calendar.json")
                let calendar = try JSONDecoder()
                    .decode(CalendarFile.self, from: Data(contentsOf: calendarURL))
                    .words

                return .success(Lexicon(
                    dictionary: ListDictionary(enable + additions),
                    common: ListWordSource(common),
                    beyond70: ListWordSource(beyond70),
                    beyond95: ListWordSource(beyond95),
                    calendar: calendar
                ))
            } catch {
                return .failure(error)
            }
        }.value
    }

    /// Build the boards for some storage days, four at a time, off the main
    /// actor. A day before the first board, or one the calendar can't give,
    /// has none. The back-fill's builder and the import's.
    nonisolated static func buildPuzzles(storageDays days: [Int], lexicon: Lexicon) async -> [Int: Puzzle] {
        var puzzles: [Int: Puzzle] = [:]
        await withTaskGroup(of: (Int, Puzzle?).self) { group in
            var next = 0
            func submit() {
                guard next < days.count else { return }
                let day = days[next]
                next += 1
                let daily = day - firstPlayableStorageIndex
                guard daily >= 0 else { return submit() }
                group.addTask {
                    (day, await buildPuzzle(dailyIndex: daily, lexicon: lexicon))
                }
            }
            for _ in 0..<min(4, days.count) { submit() }
            while let (day, puzzle) = await group.next() {
                if let puzzle { puzzles[day] = puzzle }
                submit()
            }
        }
        return puzzles
    }

    /// Build the board for a position in the daily sequence.
    ///
    /// Takes an index rather than a date. The archive holds a day as a number,
    /// and turning it into a `Date` so that `dayIndex` could turn it back would
    /// put the time-zone question back into a path that does not have one. The
    /// live board still resolves its index from `TimeZone.current`, which is the
    /// app's call to make and is why the engine takes the zone as a parameter
    /// rather than reaching for `Calendar.current`.
    nonisolated static func buildPuzzle(dailyIndex: Int, lexicon: Lexicon) async -> Puzzle? {
        await Task.detached(priority: .userInitiated) {
            guard let word = sourceWord(calendar: lexicon.calendar, dailyIndex: dailyIndex) else {
                return nil
            }
            return createPuzzle(
                sourceWord: word,
                dictionary: lexicon.dictionary,
                commonPool: lexicon.common,
                beyond70Pool: lexicon.beyond70,
                beyond95Pool: lexicon.beyond95
            )
        }.value
    }

    /// The daily index for right now, in the player's own zone.
    nonisolated static var todayDailyIndex: Int {
        dayIndex(now, epoch: dailyEpoch, timeZone: .current)
    }

    /// The storage index for right now. Keyed off `storageEpoch`, which never
    /// moves, so a calendar regeneration cannot renumber a stored day.
    nonisolated static var todayStorageIndex: Int {
        dayIndex(now, epoch: storageEpoch, timeZone: .current)
    }

    /// Read the reveal corpus off the main thread, from the app bundle.
    ///
    /// Its own detached task rather than a return value bolted onto
    /// `loadLexicon`, because the two answer different questions: that one
    /// builds the game and must fail loudly if the word lists are missing, and
    /// this one fetches something the card can do without. Folding them together
    /// would put a `Result` around a load that cannot fail.
    ///
    /// The bundle path is `bundledDataDirectory()` for the same reason the word
    /// lists use it: the engine's default `dataDirectory` is derived from
    /// `#filePath` and resolves only on the machine that compiled the package,
    /// which the iOS Simulator makes look correct and a device does not.
    nonisolated static func loadSourceEntries() async -> [String: SourceEntry] {
        await Task.detached(priority: .userInitiated) {
            guard let data = try? bundledDataDirectory() else { return [:] }
            return readSourceEntries(in: data)
        }.value
    }

    /// Read the definition corpus off the main thread, from the app bundle.
    ///
    /// The same shape as `loadSourceEntries` and for the same reasons: its own
    /// detached task, because this fetches something the game can do without
    /// and folding it into `loadLexicon` would put a `Result` around a
    /// load that cannot fail; and `bundledDataDirectory()` rather than the
    /// engine's `#filePath`-derived default, which resolves only on the machine
    /// that compiled the package and which the Simulator makes look correct.
    ///
    /// **Inside `load`'s clock, deliberately.** It is part of what launch costs.
    /// A load timer that excludes half the load is worse than one that grows,
    /// which is the argument already made for the corpus read beside it, and
    /// this file is thirty times that one's size.
    nonisolated static func loadDefinitions() async -> [String: String] {
        await Task.detached(priority: .userInitiated) {
            guard let data = try? bundledDataDirectory() else { return [:] }
            return readDefinitions(in: data)
        }.value
    }

    /// Read the provenance sidecar off the main thread, from the app bundle.
    ///
    /// The same shape as `loadDefinitions`, and inside the same clock, though
    /// it is 500 bytes against that file's 1.5 MB. It is read separately rather
    /// than folded into the definitions load because the two answer different
    /// questions: one is what a word means, the other is who wrote that. A
    /// single load returning both would be the one-parser shape
    /// `Definitions.swift` argues against, one level up.
    nonisolated static func loadGlossProvenance() async -> GlossProvenance {
        await Task.detached(priority: .userInitiated) {
            guard let data = try? bundledDataDirectory() else {
                return GlossProvenance(projectWords: [])
            }
            return GlossProvenance(projectWords: readGlossProvenance(in: data))
        }.value
    }

    private struct CalendarFile: Codable {
        let words: [String]
    }

    enum LoadError: Error, CustomStringConvertible {
        case noResourceDirectory

        var description: String {
            switch self {
            case .noResourceDirectory:
                "Bundle.main.resourceURL was nil, so the word lists could not be found."
            }
        }
    }

    /// Where the word lists live inside the app bundle.
    ///
    /// The engine's own `dataDirectory` is derived from `#filePath` and points
    /// at the repo on the machine that compiled it. That path happens to
    /// resolve in the iOS Simulator, because the simulator shares the Mac
    /// filesystem, so using the default would look fine here and break on a
    /// real device. This is the version that is actually correct.
    nonisolated static func bundledDataDirectory() throws -> URL {
        guard let resources = Bundle.main.resourceURL else {
            throw LoadError.noResourceDirectory
        }
        return resources.appendingPathComponent("Data")
    }
}

// MARK: - Peach rush

/// Where the run on screen is.
enum RunPhase: Equatable {
    /// The clock full and the letters hidden, waiting for Start.
    case ready
    case running
    /// Away from the app, or VoiceOver's scrub: the clock stopped and the
    /// letters hidden again.
    case paused
    /// The result on show. `endedEarly` when the player chose End.
    case over(endedEarly: Bool)
}

/// The run on screen: today's, or its result.
struct RunState: Equatable {
    var day: Int
    var phase: RunPhase
    var clock: RunClock
    var length: Double
    /// Newest first.
    var found: [String] = []
    var points = 0
    var peachFound = false
    /// The time left as last read: the clock's, refreshed by each tick.
    var remaining: Double
    /// Debug only: the clock held where a picture asked for it.
    var frozen = false

    var inFlight: RunInFlight {
        RunInFlight(day: day, words: found, points: points, peachFound: peachFound,
                    remaining: remaining, length: length)
    }

    init(day: Int, length: Double) {
        self.day = day
        self.length = length
        phase = .ready
        clock = RunClock(remaining: length)
        remaining = length
    }

    /// A run in flight, back on screen, paused.
    init(resuming waiting: RunInFlight) {
        day = waiting.day
        length = waiting.length
        phase = .paused
        clock = RunClock(remaining: waiting.remaining)
        remaining = waiting.remaining
        found = waiting.words
        points = waiting.points
        peachFound = waiting.peachFound
    }

    /// A played run's result, shown again.
    init(result: RunRecord) {
        day = result.day
        length = result.length
        phase = .over(endedEarly: result.endedEarly)
        clock = RunClock(remaining: Double(result.secondsLeft))
        remaining = Double(result.secondsLeft)
        found = result.words
        points = result.points
        peachFound = result.peachFound
    }
}

/// Longer clock, in Settings: a run lasts 3:00 instead of 1:30. Off by
/// default, kept as Sound is, and read when a run starts, so a run in
/// progress keeps the length it began with.
enum LongerClockSetting {
    static let key = "longerClockOn"

    static var isOn: Bool { UserDefaults.standard.bool(forKey: key) }
}

extension GameModel {
    /// The monotonic time the run's clock reads: the system's uptime, which a
    /// change to the phone's clock doesn't move.
    nonisolated static var uptime: Double { ProcessInfo.processInfo.systemUptime }

    /// A run's length: Longer clock's, or in Debug, `-runClock <seconds>`, so
    /// a test can reach Time's up in seconds.
    static var runLength: Double { runLength(longerClock: LongerClockSetting.isOn) }

    /// The same, for a view that observes the switch itself.
    static func runLength(longerClock: Bool) -> Double {
        #if DEBUG
        let asked = UserDefaults.standard.double(forKey: "runClock")
        if asked > 0 { return asked }
        #endif
        return RunLength.seconds(longerClock: longerClock)
    }

    /// Ask the store what the title's button offers today.
    func refreshRunOffer() {
        let today = Self.todayStorageIndex
        runOffer = PeachEngine.runOffer(
            today: today, record: storage.runRecord(dayIndex: today),
            inFlight: storage.runInFlight(), basketFinds: todayStarted ? 1 : 0,
            lettersShown: storage.lettersShown(dayIndex: today))
        rushStreak = storage.runStreak(todayIndex: today)
    }

    /// Play shows today's letters, and today's run goes (Antoine, 28 November
    /// 2026): the mark is saved the moment they show, so no way back to the
    /// title, and no relaunch, offers the run again that day.
    func showTodaysLetters() {
        storage.markLettersShown(dayIndex: Self.todayStorageIndex)
        refreshRunOffer()
    }

    /// From the title's button: a run to start, the run waiting, paused, or
    /// today's result again. Today's board must be the board in play.
    func openRun() {
        guard puzzle != nil, !isArchiveBoard else { return }
        refreshRunOffer()
        clear()
        feedback = .none
        switch runOffer {
        case .none: return
        case .fresh: run = RunState(day: Self.todayStorageIndex, length: Self.runLength)
        case .paused:
            guard let waiting = storage.runInFlight() else { return }
            run = RunState(resuming: waiting)
        case .played(let record): run = RunState(result: record)
        }
    }

    /// Start, or Resume: the letters show and the clock runs.
    func startRun() {
        guard var current = run, current.phase == .ready || current.phase == .paused else { return }
        let resuming = current.phase == .paused
        current.clock.start(at: Self.uptime)
        current.phase = .running
        run = current
        feedback = .none
        storage.saveRunInFlight(current.inFlight)
        refreshRunOffer()
        let time = runSpokenTime(current.remaining)
        say(resuming ? Vocabulary.runResumedSpoken(time) : Vocabulary.runStartedSpoken(time))
        tickRun()
    }

    /// Stop the clock and hide the letters: the app going away, a call, or
    /// VoiceOver's scrub, which alone says so (`spoken`).
    func pauseRun(spoken: Bool = false) {
        guard var current = run, current.phase == .running, !current.frozen else { return }
        runTicker?.cancel()
        current.clock.stop(at: Self.uptime)
        current.remaining = current.clock.remaining(at: Self.uptime)
        current.phase = .paused
        run = current
        clear()
        storage.saveRunInFlight(current.inFlight)
        if spoken { say(Vocabulary.runPaused) }
    }

    /// The clock ran out, or End was confirmed.
    func endRun(early: Bool) {
        guard var current = run else { return }
        switch current.phase {
        case .running, .paused: break
        case .ready, .over: return
        }
        runTicker?.cancel()
        current.clock.stop(at: Self.uptime)
        current.remaining = early ? current.clock.remaining(at: Self.uptime) : 0
        current.phase = .over(endedEarly: early)
        run = current
        clear()
        feedback = .none
        let record = current.inFlight.ended(early: early)
        storage.recordRun(record)
        storage.saveRunInFlight(nil)
        // Its board is the one in play: a run opens only on today's.
        if !carryOnBoard(record) { Task { await carry(record) } }
        refreshRunOffer()
        guard !early else {
            openRunPeachCard(after: nil)
            return
        }
        // Time's up: its beat and its cue, `rush-end`, and what VoiceOver hears.
        Feel.runEnd()
        sound(.rushEnd)
        let timesUp = Vocabulary.runTimesUpSpoken(words: current.found.count, points: current.points)
        say(timesUp)
        openRunPeachCard(after: timesUp)
    }

    /// The run screen goes: to the board or the title. A run not started
    /// stays offered; a run paused stays waiting, saved.
    func closeRun() {
        runTicker?.cancel()
        runPeachCard?.cancel()
        run = nil
        clear()
        feedback = .none
        refreshRunOffer()
    }

    /// The basket opened from the title while a run waits, paused: the run
    /// ends with what it had, since the basket shows the same letters, and
    /// its words go into the basket. Today's board comes first when a past
    /// day's is in play, so they go in through the board's own find path;
    /// each way in goes on to today's basket after this.
    func endWaitingRunForBasket() async {
        let today = Self.todayStorageIndex
        guard run == nil, let waiting = storage.runInFlight(), waiting.day == today else { return }
        if storageDayIndex != today || isArchiveBoard { await returnToToday() }
        let record = waiting.ended(early: true)
        storage.recordRun(record)
        storage.saveRunInFlight(nil)
        await carry(record)
        refreshRunOffer()
    }

    /// A new day under a run on screen: it ends as its own day's, and its
    /// words go into that day's basket, still the board in play.
    fileprivate func endRunForNewDay() {
        guard let current = run else { return }
        runTicker?.cancel()
        runPeachCard?.cancel()
        if case .over = current.phase {} else {
            let record = current.inFlight.ended(early: false)
            storage.recordRun(record)
            storage.saveRunInFlight(nil)
            carryOnBoard(record)
        }
        run = nil
        clear()
    }

    /// A run left waiting on an earlier day ends with what it had, as that
    /// day's, and its words go into that day's basket. At launch and at a new
    /// day.
    fileprivate func endRunLeftWaiting(before today: Int) async {
        guard let day = storage.endRunLeftBefore(todayIndex: today),
              let record = storage.runRecord(dayIndex: day) else { return }
        await carry(record)
    }

    // MARK: Into the basket

    /// A run's words into its day's basket as it ends (Antoine, 25 November
    /// 2026): each counts as found on the board, with its points and the peach
    /// of a word, and the rank, the streak and the calendar follow from the
    /// basket. Through the board's own find path when the run's board is in
    /// play, and otherwise through the store, with the run's day's board built
    /// for it (`GameStorage.carryRun`).
    fileprivate func carry(_ record: RunRecord) async {
        if carryOnBoard(record) { return }
        guard let lexicon, let board = await Self.buildPuzzle(
            dailyIndex: record.day - Self.firstPlayableStorageIndex, lexicon: lexicon
        ) else { return }
        if record.peachFound { storage.owePeachCard(board.sourceWord, dayIndex: record.day) }
        storage.carryRun(record, puzzle: board, todayIndex: Self.todayStorageIndex)
        streak = storage.currentStreak(todayIndex: Self.todayStorageIndex)
    }

    /// The run's words into `found`, after the basket's own, and through
    /// `foundDidChange`, which saves them and records what they reach, as a
    /// find does. False when the run's board isn't the one in play.
    ///
    /// **A run that found the peach of a word owes its card** in both paths,
    /// until it's seen: at the result, or on the first screen after
    /// (`screenShown`).
    ///
    /// **The full basket's card is held, never played here,** over the run's
    /// result or the title. Run words that fill the basket owe it, on the
    /// run's record, and it plays when the basket next opens
    /// (`basketOpened`), after a relaunch too.
    @discardableResult
    fileprivate func carryOnBoard(_ record: RunRecord) -> Bool {
        guard let puzzle, storageDayIndex == record.day, !isArchiveBoard else { return false }
        if record.peachFound { storage.owePeachCard(puzzle.sourceWord, dayIndex: record.day) }
        let known = Set(found)
        let new = record.words.filter { puzzle.validationWords.contains($0) && !known.contains($0) }
        guard !new.isEmpty else { return true }
        found += new
        let standing = computeTier(found: Set(found), puzzle: puzzle)
        if reachesPeak(standing) { storage.oweCompletion(dayIndex: record.day) }
        foundDidChange(known: standing, holdingThePeak: true)
        return true
    }

    /// A screen up after a run has ended: the title or the basket, at launch,
    /// at a new day, and whenever one shows or a card closes. What a run left
    /// owed opens here, once each, and never over another card or the run:
    ///
    /// - **The peach of a word's card first** (Antoine, 25 November: "the
    ///   first time I see anything after the run ends"). On the basket that
    ///   now holds it, it's the basket's own card, with Share and its way back
    ///   to the basket; anywhere else, the run's, with Close and no Share.
    /// - **Then, on the basket, the full basket's card** (`basketOpened`).
    func screenShown(basket: Bool) {
        guard case .ready = phase, run == nil, moment == nil else { return }
        if let owed = storage.owedPeachCard() {
            storage.settlePeachCard(dayIndex: owed.day)
            let onItsBasket = basket && owed.day == storageDayIndex && !isArchiveBoard
            moment = onItsBasket ? .sourceWord(word: owed.word) : .runPeach(word: owed.word)
            return
        }
        if basket { basketOpened() }
    }

    /// The basket on screen: the full basket's card a run's words left owed
    /// plays now, with its beat and its sound, as a find that fills the basket
    /// plays them (Antoine, 25 November). Once, and never over another card.
    private func basketOpened() {
        guard run == nil, moment == nil, let puzzle, let day = storageDayIndex else { return }
        let standing = computeTier(found: Set(found), puzzle: puzzle)
        guard reachesPeak(standing) else { return }
        completionSeen = true
        storage.settleCompletion(dayIndex: day)
        Feel.completion()
        sound(.edition)
        moment = .completion(setTotal: standing.setTotal, score: standing.score)
    }

    /// The peach of a word's card, opened by itself as a run that found it
    /// ends (Antoine, 25 November): once "Time's up" has been heard whole, or
    /// a moment after End, with Close and no Share. Only from the run's end:
    /// the result opened again from the title waits for its row. Left before
    /// it opens, the card stays owed, for the next screen (`screenShown`).
    private func openRunPeachCard(after spoken: String?) {
        guard let current = run, current.peachFound, let word = puzzle?.sourceWord else { return }
        let day = current.day
        runPeachCard?.cancel()
        runPeachCard = Task { [weak self] in
            if let spoken, UIAccessibility.isVoiceOverRunning {
                await Self.heard(spoken, within: 8)
            } else {
                try? await Task.sleep(for: .milliseconds(900))
            }
            guard let self, !Task.isCancelled, let shown = self.run, shown.day == day,
                  case .over = shown.phase, self.moment == nil else { return }
            self.moment = .runPeach(word: word)
            self.storage.settlePeachCard(dayIndex: day)
        }
    }

    /// Wait until VoiceOver has finished saying `text`, or `seconds` have
    /// passed, so a card opening doesn't cut it off.
    private static func heard(_ text: String, within seconds: Double) async {
        let watch = SpokenWatch()
        let token = NotificationCenter.default.addObserver(
            forName: UIAccessibility.announcementDidFinishNotification, object: nil, queue: .main
        ) { note in
            if note.userInfo?[UIAccessibility.announcementStringValueUserInfoKey] as? String == text {
                watch.finished = true
            }
        }
        defer { NotificationCenter.default.removeObserver(token) }
        let deadline = ContinuousClock.now + .seconds(seconds)
        while !watch.finished, ContinuousClock.now < deadline, !Task.isCancelled {
            try? await Task.sleep(for: .milliseconds(100))
        }
    }

    /// The clock, every fifth of a second, read from the uptime rather than
    /// counted, so a late tick never stretches the run. Each tick asks whether
    /// a time mark fell due.
    private func tickRun() {
        runTicker?.cancel()
        runTicker = Task { [weak self] in
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(200))
                guard let self, var current = self.run, current.phase == .running,
                      !current.frozen else { return }
                let before = current.remaining
                current.remaining = current.clock.remaining(at: Self.uptime)
                self.run = current
                if let mark = runMarkDue(before: before, after: current.remaining) {
                    // 10 seconds left: its beat and its sound, `rush-ten`.
                    if mark == 10 {
                        Feel.runTen()
                        self.sound(.rushTen)
                    }
                    self.say(Vocabulary.runMarkSpoken(runSpokenTime(Double(mark))), urgent: true)
                }
                if current.remaining <= 0 {
                    self.endRun(early: false)
                    return
                }
            }
        }
    }

    /// Tell VoiceOver: the well's line after Pick word, and a run's start,
    /// pause, time calls and end. Each is said whole, one after another, so
    /// Pick word turning dimmed can't cut a find's line off, and a time call
    /// (`urgent`) landing beside a find is heard too, next. See `Announcer`.
    func say(_ text: String, urgent: Bool = false) {
        voice.say(text, urgent: urgent)
        #if DEBUG
        announced.append(text)
        #endif
    }

    /// A find in a run: its line, its sound and its feel, as in the basket,
    /// and nothing of the basket's written until the run ends (`carry`). The
    /// peach of a word plays its sound and line; its card opens at the end.
    /// The run in flight is saved.
    fileprivate func resolveRunFind(word: String, score: Int, rung: Rung, isSourceWord: Bool) {
        guard var current = run else { return }
        current.found.insert(word, at: 0)
        current.points += score
        if isSourceWord { current.peachFound = true }
        current.remaining = current.clock.remaining(at: Self.uptime)
        run = current
        storage.saveRunInFlight(current.inFlight)
        if rung == .mythic { startGlint(word) }
        if isSourceWord {
            feedback = .sourceFound
            Feel.sourceWord()
            sound(.source)
        } else {
            feedback = .accepted(word: word, points: score, rung: rung)
            Feel.find()
            sound(.found(length: word.count, rung: rung))
        }
    }

    #if DEBUG
    /// `-timedRun ready|running|paused|over|overEarly|played|waiting`, with
    /// `-timedRunWords a,b,c` found through the tile path, and
    /// `-timedRunFreeze 52` holding the clock at 0:52 for a picture.
    /// `played` ends the run and closes it, so the title shows its result;
    /// `waiting` pauses it and closes it, so the title shows it paused.
    func runTimedRunHook() {
        let defaults = UserDefaults.standard
        guard let spec = defaults.string(forKey: "timedRun") else { return }
        openRun()
        guard spec != "ready", run != nil else { return }
        startRun()
        for word in (defaults.string(forKey: "timedRunWords") ?? "").split(separator: ",") {
            clear()
            for letter in word { addLetter(String(letter)) }
            submit()
        }
        // `-timedRunFindSource 1` finds the peach of a word inside the run,
        // so a test can follow it into the basket without knowing the day's
        // word.
        if defaults.bool(forKey: "timedRunFindSource"), let source = puzzle?.sourceWord {
            clear()
            for letter in source { addLetter(String(letter)) }
            submit()
        }
        // `-timedRunFillBasket 1` finds every set word inside the run, so a
        // test can watch a run fill the basket without knowing the board.
        if defaults.bool(forKey: "timedRunFillBasket"), let puzzle {
            for word in puzzle.commonWords.sorted() where run?.found.contains(word) == false {
                clear()
                for letter in word { addLetter(String(letter)) }
                submit()
            }
        }
        guard var current = run else { return }
        let held = defaults.double(forKey: "timedRunFreeze")
        if held > 0 {
            runTicker?.cancel()
            current.clock = RunClock(remaining: held)
            current.clock.start(at: Self.uptime)
            current.remaining = held
            current.frozen = true
            run = current
        }
        switch spec {
        case "paused", "waiting":
            current.frozen = false
            run = current
            pauseRun()
            if spec == "waiting" { closeRun() }
        case "over":
            endRun(early: false)
            // `-timedRunCardClosed 1`: the result as it is once the peach of
            // a word's card, which opens by itself, has been closed.
            if defaults.bool(forKey: "timedRunCardClosed") { runPeachCard?.cancel() }
            // `-timedRunOpenPeach 1`: the peach of a word's card, from the result.
            if defaults.bool(forKey: "timedRunOpenPeach"), let current = run, current.peachFound,
               let word = puzzle?.sourceWord {
                moment = .runPeach(word: word)
            }
        case "overEarly": endRun(early: true)
        case "played":
            endRun(early: false)
            closeRun()
            // Played and its result seen, its card among it.
            storage.settlePeachCard(dayIndex: current.day)
        default: break
        }
    }
    #endif
}

/// Whether VoiceOver has finished one announcement: set from
/// `announcementDidFinishNotification`, which is delivered on the main queue,
/// and read on the main actor.
private final class SpokenWatch: @unchecked Sendable {
    var finished = false
}
