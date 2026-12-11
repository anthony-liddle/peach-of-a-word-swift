import Foundation

/// Local persistence for the streak and per-day progress. No backend, matching
/// the web version.
///
/// This lives in the engine package rather than the app for two reasons. It is
/// pure logic over engine concepts (`storageEpoch`, `dayIndex`,
/// `streakTierIndex`) with no UI in it, and putting it here means `swift test`
/// covers it. The app supplies the `UserDefaults`-backed store; the tests supply
/// an in-memory one. That is the same split the web version uses with its
/// `KeyValueStore` interface, and for the same reason.

/// The one thing storage needs from its backing: get and set bytes by key.
public protocol KeyValueStore: AnyObject {
    func data(forKey key: String) -> Data?
    func set(_ data: Data?, forKey key: String)
}

/// An in-memory store, for tests and for any environment where the real one is
/// unavailable. Progress held here does not survive relaunch.
public final class InMemoryStore: KeyValueStore {
    private var contents: [String: Data]

    public init(contents: [String: Data] = [:]) {
        self.contents = contents
    }

    public func data(forKey key: String) -> Data? { contents[key] }

    public func set(_ data: Data?, forKey key: String) {
        if let data { contents[key] = data } else { contents.removeValue(forKey: key) }
    }
}

/// Found words saved for one day, plus the word they belong to.
///
/// The source word is stored so a day can be rejected rather than
/// misattributed: if the calendar is regenerated and a date now serves a
/// different word, yesterday's finds must not appear under it. The web version
/// guards the same way, and it is also how the endless rehydration guard works
/// there (`data.sourceEntry(stored.sourceWord)`, only rehydrate a word the
/// shipped data still knows).
struct DayProgress: Codable {
    var sourceWord: String
    var found: [String]

    init(sourceWord: String, found: [String]) {
        self.sourceWord = sourceWord
        self.found = found
    }

    /// **Field by field, like `PersistedState` and `DayOutcome`.** The
    /// synthesised decode this used to have throws on a blob missing any field,
    /// and `GameStorage.read` turns a throw into `.empty`, so one added field in
    /// a later build would cost the streak of anyone who rolled back. Measured
    /// in `2026-09-13 Archive Day Progress.md`: a required field threw, an
    /// optional one did not, and the whole blob went with it either way.
    ///
    /// A day that decodes to an empty source word matches no puzzle, so a
    /// half-written entry reads as no progress rather than as someone else's.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        sourceWord = c.lenient(.sourceWord, "")
        found = c.lenient(.found, [])
    }
}

struct StreakState: Codable {
    var count: Int
    var lastClearedDayIndex: Int?

    static let empty = StreakState(count: 0, lastClearedDayIndex: nil)
}

/// Everything persisted, as one value under one key.
///
/// Decoding is deliberately lenient: every field has a default and is read with
/// `decodeIfPresent`. Swift's synthesised `Codable` is strict, and a strict
/// decode would mean that adding one field in a future version, or shipping one
/// malformed key, silently throws away a streak. Unknown keys are ignored by
/// `Codable` already.
struct PersistedState: Codable {
    static let currentVersion = 1

    var version: Int
    var days: [String: DayProgress]
    var streak: StreakState

    static let empty = PersistedState(
        version: currentVersion, days: [:], streak: .empty
    )

    init(version: Int, days: [String: DayProgress], streak: StreakState) {
        self.version = version
        self.days = days
        self.streak = streak
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        // A missing version is treated as the current one rather than as
        // corruption, so a hand-edited or partially written blob keeps its
        // streak. A version we do not understand is handled in GameStorage.read.
        version = try c.decodeIfPresent(Int.self, forKey: .version) ?? Self.currentVersion
        days = try c.decodeIfPresent([String: DayProgress].self, forKey: .days) ?? [:]
        streak = try c.decodeIfPresent(StreakState.self, forKey: .streak) ?? .empty
    }
}

/// Reads and writes the persisted state.
///
/// Every failure path starts clean rather than throwing. A launch crash from bad
/// persisted state is the worst failure this app could have, so a corrupt,
/// truncated, or future-versioned blob is treated as "no saved progress".
public final class GameStorage {
    /// Namespaced and versioned, so a future incompatible format can take a new
    /// key and leave this one untouched rather than overwriting it.
    static let storageKey = "peach-of-a-word/v1"

    /// How many days the one time back-fill rebuilds from their own words.
    ///
    /// **This was the prune's bound and is now a cap on work.** It used to mean
    /// "days retained", fourteen because that is what the web keeps, and the
    /// prune enforced it by dropping the lowest day index on every write. That
    /// bound is gone: every past day keeps its words under `archiveKey`.
    ///
    /// The number survives because the back-fill still has a reason to stop.
    /// Rebuilding a day's outcome from its found words costs a puzzle build, so
    /// the walk is held to the most recent days and the streak accounts for the
    /// rest, which is what it was always going to do for days beyond the words.
    /// Fourteen keeps that launch at the cost it was measured at.
    static let backFillWalkLimit = 14

    /// `backFillWalkLimit`, readable from outside the module.
    ///
    /// Exposed so a caller sizing work to the walk says the same number as the
    /// walk rather than repeating it.
    public static var backFillWalkDayCount: Int { backFillWalkLimit }

    private let store: KeyValueStore

    public init(store: KeyValueStore) {
        self.store = store
    }

    // MARK: Reading and writing

    func read() -> PersistedState {
        guard let data = store.data(forKey: Self.storageKey) else { return .empty }
        do {
            let decoded = try JSONDecoder().decode(PersistedState.self, from: data)
            // A blob written by a newer version of the app cannot be understood
            // here. Start clean rather than guess at its shape.
            guard decoded.version <= PersistedState.currentVersion else { return .empty }
            return decoded
        } catch {
            // Corrupt, truncated, or not JSON at all. Play, do not crash.
            return .empty
        }
    }

    /// **Nothing is trimmed here any more, and nothing needs to be.** This used
    /// to keep the fourteen highest day indices, which bounded the blob by
    /// dropping the lowest. That was a sound bound for a product where the only
    /// day ever written was today, and it became a defect the moment a past day
    /// could be opened: a day played from the calendar is a low index by
    /// definition, so the prune discarded the words in the same call that saved
    /// them. See `archiveKey`.
    ///
    /// The blob is bounded by what goes into it instead. `saveDayProgress` puts
    /// only the board in play here, and `retirePastDays` moves a day out as soon
    /// as it stops being that board, so `days` holds one entry, or two while a
    /// board is in flight across midnight.
    func write(_ state: PersistedState) {
        var state = state
        state.version = PersistedState.currentVersion
        guard let data = try? JSONEncoder().encode(state) else { return }
        store.set(data, forKey: Self.storageKey)
    }

    // MARK: Day progress

    /// Found words saved for a day, but only if the source word still matches.
    ///
    /// A mismatch means the calendar moved under this date, so the stored words
    /// belong to a different puzzle and are discarded rather than restored.
    /// **The daily blob first, then the archive.** A day settles in exactly one
    /// of them, so the order is a tiebreak, and every case where both hold the
    /// day has the daily blob holding words at least as new as the archive's.
    ///
    /// Two cases put a day in both. A process killed partway through a move
    /// leaves it in both, and the writers order themselves so the daily copy is
    /// never the older one: see `saveDayProgress`. And if the device clock goes
    /// backwards, a day already retired can become the board in play again, and
    /// the copy being played now is the one in the daily blob. When the clock
    /// catches up, `retirePastDays` moves that copy over the archived one and
    /// the two agree again.
    ///
    /// A mismatched source word means the calendar moved under this date, so the
    /// stored words belong to a different puzzle and are discarded rather than
    /// restored. Checked in both stores, not only the first.
    public func loadDayProgress(dayIndex: Int, sourceWord: String) -> [String] {
        let key = String(dayIndex)
        if let day = read().days[key], day.sourceWord == sourceWord {
            return day.found
        }
        if let day = readArchive().days[key], day.sourceWord == sourceWord {
            return day.found
        }
        return []
    }

    /// The days among `days` whose saved words include the day's own word, the
    /// peach of a word: the calendar's peach.
    ///
    /// **By `loadDayProgress`'s rule,** so the mark says what opening the day
    /// would restore. The live store first, then the archive, and a store whose
    /// source word is not the day's is passed over. `sourceWord` is the day's
    /// word from the calendar, or nil before the word lists have loaded, when
    /// the stored word stands in; the two differ only on a date the calendar
    /// moved.
    ///
    /// Both stores are read once, however many days are asked about.
    public func daysWithTheirWordFound(
        _ days: some Sequence<Int>, sourceWord: (Int) -> String?
    ) -> Set<Int> {
        let live = read().days
        let archived = readArchive().days
        var marked = Set<Int>()
        for day in days {
            let key = String(day)
            let saved: DayProgress?
            if let word = sourceWord(day) {
                saved = [live[key], archived[key]].compactMap { $0 }.first { $0.sourceWord == word }
            } else {
                saved = live[key] ?? archived[key]
            }
            // An empty stored word is a half-written entry, and matches nothing.
            if let saved, !saved.sourceWord.isEmpty, saved.found.contains(saved.sourceWord) {
                marked.insert(day)
            }
        }
        return marked
    }

    /// Whether the one-time archive expansion has already happened.
    ///
    /// **Asked before the work, not after.** `backFillOutcomes` needs a
    /// classifier, and building one costs a puzzle per retained day. Without
    /// this the caller pays that on every launch and the flag then throws the
    /// answer away, which is the same wasted launch walk `archiveDays` was moved
    /// off the launch path to avoid.
    public func hasBackFilledOutcomes() -> Bool {
        readOutcomes().backFilled
    }

    /// Every day holding found words, across both stores, newest first.
    ///
    /// **Unbounded now, where it used to be held to fourteen by the prune.** The
    /// back-fill walks this to rebuild outcomes from play, and each day it walks
    /// costs a puzzle build, so `backFillWalkDays` caps it.
    public func daysWithProgress() -> [Int] {
        Set(read().days.keys).union(readArchive().days.keys)
            .compactMap(Int.init)
            .sorted(by: >)
    }

    /// The days the one time back-fill rebuilds from their own words: the
    /// `backFillWalkLimit` newest days with words, up to and including today.
    ///
    /// **Never a day after today.** No day's words are dated in the future by
    /// play. Only a clock moved forward and back again writes them, and when it
    /// has, those days used to fill the window ahead of every real one, so a
    /// recent basket day fell out of the walk and was written as merely
    /// cleared, permanently. A future day has no history to rebuild.
    public func backFillWalkDays(todayIndex: Int) -> [Int] {
        Array(daysWithProgress().filter { $0 <= todayIndex }.prefix(Self.backFillWalkLimit))
    }

    /// Every day's words, both stores merged, with the live board winning.
    ///
    /// The same precedence as `loadDayProgress`, and for the same reason.
    func allDayProgress() -> [String: DayProgress] {
        readArchive().days.merging(read().days) { _, live in live }
    }

    /// Save a day's found words, in the store that day belongs to.
    ///
    /// **`fromArchive` decides which store, and it has no default.** It is the
    /// same fact `recordDailyCleared` needs and it is required here for the same
    /// reason: only the caller knows whether the board on screen is the live one
    /// or one opened from the calendar, and a call site added later must not be
    /// able to guess wrong by saying nothing.
    ///
    /// The live board writes the daily blob, which stays small and is therefore
    /// cheap on the path that runs on every accepted word. An archive board
    /// writes the archive key, which is never pruned and can be large.
    ///
    /// **A day lands in one store and is removed from the other**, which is what
    /// makes the read order above a tiebreak rather than a decision. Only the
    /// archive path has to clean up: a day can sit in the daily blob and then be
    /// opened from the calendar before the rollover has moved it, but nothing
    /// can put an already retired day back on the live board except a clock that
    /// went backwards, which `retirePastDays` resolves. So the live path pays no
    /// archive read, and stays at a quarter of a millisecond however long the
    /// history gets.
    public func saveDayProgress(
        dayIndex: Int, sourceWord: String, found: [String], fromArchive: Bool
    ) {
        // An ended day takes no more words, however they come: its list stays
        // as it was when it ended. Under another word it's another board.
        guard !dayEnded(dayIndex: dayIndex, sourceWord: sourceWord) else { return }
        let key = String(dayIndex)
        let progress = DayProgress(sourceWord: sourceWord, found: found)
        guard fromArchive else {
            var state = read()
            state.days[key] = progress
            write(state)
            return
        }
        // **Three writes when the day is still in the daily blob, and the third
        // is not the interesting one.** There is no transaction across two keys,
        // so every gap between writes has to be safe on its own.
        //
        // Writing the archive first and then removing the live copy is not
        // enough, which a guard found rather than a reading of it: the live copy
        // left behind is the OLD word list, the read prefers the daily blob, and
        // a kill in that gap hands back the stale list and then overwrites the
        // newer archived one at the next rollover. The word is lost, quietly,
        // which is the defect this whole change exists to close.
        //
        // So the live copy is brought up to date first. After that every gap is
        // safe: a kill leaves the new words in the daily blob, or in both, or in
        // the archive alone, and the read finds them in all three.
        var state = read()
        let wasLive = state.days[key] != nil
        if wasLive {
            state.days[key] = progress
            write(state)
        }

        var archive = readArchive()
        archive.days[key] = progress
        writeArchive(archive)

        if wasLive {
            state.days.removeValue(forKey: key)
            write(state)
        }
    }

    /// Move every day that is no longer the board in play into the archive key.
    ///
    /// Called when the app learns what day it is: at launch, and at the
    /// rollover. **Not when a board is merely opened from the calendar**, because
    /// `saveDayProgress` already removes a day from the daily blob when it
    /// writes it to the archive, and a day nobody has played needs no moving.
    ///
    /// **A day in flight across midnight is moved by this, deliberately.** It
    /// stays in the daily blob only for as long as the app has not noticed the
    /// date change, which is exactly the window in which she is still playing
    /// that board. The rollover that takes the board off her screen is the same
    /// rollover that moves its words, so the two never disagree.
    ///
    /// Costs one small read when there is nothing to move, which is every launch
    /// after the first of a day.
    public func retirePastDays(todayIndex: Int) {
        var state = read()
        let past = state.days.keys.compactMap(Int.init).filter { $0 < todayIndex }
        guard !past.isEmpty else { return }

        var archive = readArchive()
        for day in past {
            guard let progress = state.days.removeValue(forKey: String(day)) else { continue }
            archive.days[String(day)] = progress
        }
        // Archive first, then the daily blob, for the reason `saveDayProgress`
        // gives: a kill between the two writes must leave a day in both stores
        // rather than in neither. `state` is only mutated in memory above, so
        // nothing is removed from disk until the archive copy is on it.
        writeArchive(archive)
        write(state)
    }

    // MARK: Streak

    /// Record that a daily reached the streak rank. Consecutive days extend the
    /// streak, a gap restarts it, and recording the same day twice is a no-op.
    ///
    /// **The streak must not move backwards, and the two cases below are what
    /// stop it.** Handed a July index and nothing else, this compares against
    /// `lastClearedDayIndex`, sees a gap, and restarts a live seventy-day
    /// streak at 1. That is the worst single outcome this feature can produce,
    /// so the rule is enforced here, in the engine, where it runs under `swift
    /// test` rather than only where it is called.
    ///
    /// Two cases record. Nothing else does.
    ///
    /// **Today, whichever way the board was opened.** Tapping today's cell in
    /// the calendar reaches the board through the archive route, and it is
    /// still today. Refusing every board that came from the archive would cost
    /// her the day she is actually playing, which is the mirror of the defect
    /// this guard exists for and no better than it.
    ///
    /// **Yesterday, but only from a board that was not opened from the
    /// archive.** A board opened at 23:58 and cleared at 00:01 records under
    /// the day it was built for, because `storageDayIndex` is captured once
    /// when the board is adopted and never recomputed while it is in play. By
    /// then that day is yesterday. It works today, nobody would think to test
    /// it, and refusing it would silently drop the clear and cost her the day.
    /// Yesterday reached from the calendar is the same two numbers and a
    /// different event, and it must not record: the run it would restart is
    /// live, and the run it would revive has already lapsed. Only the caller
    /// knows which event this is, so the caller says.
    ///
    /// **`fromArchive` has no default, deliberately.** The guard used to read
    /// the pair of indices and infer the rest, which was right for as long as
    /// the only way to arrive with yesterday's index was the midnight crossing.
    /// The calendar made yesterday openable hours later and the inference did
    /// not change with it. A default would let the next call site reopen that
    /// by saying nothing.
    ///
    /// The old form was one range, `>= todayIndex - 1` and `<= todayIndex`,
    /// which admits exactly these two days and no others. Nothing was narrowed
    /// by writing it out as cases. It is written as cases because the two days
    /// no longer follow the same rule.
    ///
    /// The upper bound survives as an equality. A day that has not happened
    /// cannot have been cleared, and accepting a future index would freeze the
    /// streak, since every real day after it then reads as a gap. That is the
    /// same reasoning `adoptStreak` records for the same reason.
    public func recordDailyCleared(dayIndex: Int, todayIndex: Int, fromArchive: Bool) {
        let isToday = dayIndex == todayIndex
        let isMidnightCrossing = dayIndex == todayIndex - 1 && !fromArchive
        guard isToday || isMidnightCrossing else { return }
        var state = read()
        let last = state.streak.lastClearedDayIndex
        if last == dayIndex { return }
        state.streak.count = (last == dayIndex - 1) ? state.streak.count + 1 : 1
        state.streak.lastClearedDayIndex = dayIndex
        write(state)
    }

    /// The streak as of today. A missed day shows it as broken.
    public func currentStreak(todayIndex: Int) -> Int {
        let streak = read().streak
        guard let last = streak.lastClearedDayIndex else { return 0 }
        return last >= todayIndex - 1 ? streak.count : 0
    }

    /// Take a streak transferred from the web build, if it beats what is here.
    ///
    /// **Why both fields.** A streak is two values, and carrying only `count`
    /// produces a state the app cannot otherwise reach: a 53 with no record of
    /// when it was last extended. The next morning `currentStreak` sees
    /// `last < today - 1`, reads it as broken, and the first clear restarts at
    /// 1. The player would get the number, feel good about it, and lose it
    /// overnight, which is worse than never transferring.
    ///
    /// **Why the indices are comparable at all.** Both surfaces key days off
    /// `storageEpoch`, fixed at 2026-01-01 and documented as never moving, and
    /// both count whole calendar days by re-anchoring local Y/M/D into UTC. So
    /// an incoming `lastClearedDayIndex` needs no translation.
    ///
    /// The assumption inside that: each side computes local midnight on
    /// whichever device is computing. The web reads `date.getFullYear()` and so
    /// silently uses the browser's zone; this app is passed `.current`. The two
    /// indices therefore agree only while both devices are in the same time
    /// zone. Across zones near midnight they can differ by one, which would
    /// show up as a streak arriving a day stale or a day early. That is
    /// acceptable for a one-time handoff in one place and would not be for
    /// anything recurring.
    ///
    /// **The rule, in order.** Liveness first, because it is the condition that
    /// prevents an actively bad outcome rather than merely a suboptimal one.
    ///
    /// 1. Is the incoming streak still alive by this app's own rule,
    ///    `last >= todayIndex - 1`? A 53 that stopped a week ago is already
    ///    dead. Accepting it would show 53 today and reset tomorrow.
    /// 2. Is it strictly higher than what is here *live*, from
    ///    `currentStreak(todayIndex:)` rather than the stored `count`? A stored
    ///    count that is itself dead has an effective value of 0, so comparing
    ///    raw counts would let a dead 12 reject a live 53, which is exactly the
    ///    case the transfer exists for. Equal is rejected too, and not only as
    ///    a no-op: adopting an equal streak whose `lastCleared` is more recent
    ///    would make today's clear on this device a no-op and cost a day.
    ///
    /// Returns whether the streak was taken, so a caller can tell the player.
    @discardableResult
    public func adoptStreak(count: Int, lastClearedDayIndex: Int, todayIndex: Int) -> Bool {
        // A count of zero or less is not a streak, and a day that has not
        // happened yet cannot have been cleared. Both mean the input is wrong
        // rather than merely unlucky; a future index would additionally freeze
        // the streak, since every real day after it reads as a gap.
        guard count > 0, lastClearedDayIndex <= todayIndex else { return false }
        guard lastClearedDayIndex >= todayIndex - 1 else { return false }
        guard count > currentStreak(todayIndex: todayIndex) else { return false }

        var state = read()
        state.streak.count = count
        state.streak.lastClearedDayIndex = lastClearedDayIndex
        write(state)

        // Re-arm the expansion. A transfer can land after the app has already
        // launched and marked the back-fill done, and without this the run she
        // just handed over would never be expanded into the calendar.
        var outcomes = readOutcomes()
        if outcomes.backFilled {
            outcomes.backFilled = false
            writeOutcomes(outcomes)
        }
        return true
    }
}

// MARK: - Day outcomes

extension KeyedDecodingContainer {
    /// Decode a field, or fall back. **Never throws.**
    ///
    /// A missing key, a key of the wrong type, and a malformed value all give
    /// the fallback. `decodeIfPresent` alone covers only the first of those: it
    /// throws on the other two, and a throw inside a hand-written `init(from:)`
    /// propagates out and costs the caller the whole value.
    func lenient<T: Decodable>(_ key: Key, _ fallback: T) -> T {
        ((try? decodeIfPresent(T.self, forKey: key)) ?? nil) ?? fallback
    }
}

/// What happened on one day's board: how far it got, when that happened, and
/// whether it was earned here or transferred from the web.
///
/// **`reached` is an `Int` rather than an enum, deliberately.** An enum with a
/// raw value throws on a case this build has not heard of, and this is exactly
/// the field a later build would extend. Read it with `>=` against the constants
/// below and a rung from the future still reads as at least a full basket,
/// rather than as nothing at all. That is the opposite of the usual advice in
/// this package, where `Rung` is an enum precisely so a `switch` over it is
/// checked; the difference is that a `Rung` is computed and this is read back
/// off a disk that a newer build may have written.
public struct DayOutcome: Codable, Equatable, Sendable {
    /// Found at least one word, and did not reach the rank that counts.
    ///
    /// **This is "Incomplete" as it was deliberately narrowed.** The state the
    /// calendar wanted was "opened, not completed", and a board opened and
    /// abandoned with no finds leaves no trace at all: `foundDidChange` is the
    /// only writer of persisted state and is reached only from a successful
    /// find. Writing on open would have put an exception in the property that
    /// taps, delete, clear and shuffle never write, for a case that is rare and
    /// nearly always indistinguishable from never having opened the board. So
    /// the state was conceded and redefined, and a zero-find day reads as
    /// "No record" rather than as "you did not finish".
    public static let played = 0
    /// Reached `streakTierIndex`, the rank that counts toward the streak.
    public static let cleared = 1
    /// Every set word found. The peak.
    public static let basket = 2

    public var reached: Int
    /// The storage day index on which this was achieved. Equal to the day's own
    /// index when it was played on the day, greater when it was caught up after.
    public var on: Int
    /// True when the streak's run is the only thing establishing this day,
    /// rather than a record of the play itself.
    ///
    /// **It is not a claim about the web, and it used to be.** The field was
    /// called `web` and VoiceOver read it as "played on the web", on the theory
    /// that an expanded run was the transfer. The run is not all transfer: the
    /// streak kept counting in this app after the transfer landed, so every day
    /// played here since would have been labelled as the web's, permanently, by
    /// the one write that is never revised.
    ///
    /// What a run does establish is that the day reached the streak rank, and
    /// that is all this says. Such a day may claim `cleared` and never `basket`,
    /// because a run records no basket completion: a missing crown on one of
    /// these means "not known", not "not achieved".
    public var fromStreak: Bool

    public init(reached: Int, on: Int, fromStreak: Bool) {
        self.reached = reached
        self.on = on
        self.fromStreak = fromStreak
    }

    /// Every field defaults, and every field is read leniently.
    ///
    /// `PersistedState`'s decoder defaults every MISSING field and still loses
    /// the whole blob to one field that is present and the wrong type, because a
    /// throwing `decodeIfPresent` propagates out to `read`'s catch. That is a
    /// narrower guarantee than its own comment claims. This type does not
    /// inherit it: one bad field costs that field, never the entry.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        reached = c.lenient(.reached, Self.played)
        on = c.lenient(.on, 0)
        fromStreak = c.lenient(.fromStreak, false)
    }
}

/// The container under the outcomes key.
struct OutcomeState: Codable {
    static let currentVersion = 1

    var version: Int
    var days: [String: DayOutcome]
    /// Whether the one-time expansion of a transferred streak run has happened.
    ///
    /// Kept here rather than beside the streak so the whole archive, including
    /// the record of how it was built, lives under one key and moves together.
    var backFilled: Bool

    static let empty = OutcomeState(version: currentVersion, days: [:], backFilled: false)

    init(version: Int, days: [String: DayOutcome], backFilled: Bool) {
        self.version = version
        self.days = days
        self.backFilled = backFilled
    }

    /// **Deliberately NOT version-gated, and that is the difference from
    /// `PersistedState`.**
    ///
    /// `GameStorage.read` discards a blob stamped newer than this build, which
    /// is right for a value whose shape it cannot guess at. It is wrong here.
    /// Discarding would throw away the archive on a rollback, which is the exact
    /// problem the separate key exists to avoid. Fields here are additive only,
    /// so an older build reads what it understands and `Codable` ignores the
    /// rest.
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.lenient(.version, Self.currentVersion)
        days = c.lenient(.days, [:])
        backFilled = c.lenient(.backFilled, false)
    }
}

/// Found words for every day that is no longer the board in play.
///
/// Same lenient decode as `OutcomeState`, for the same reason: this is written
/// once per day at the rollover and read on every archive board, and a strict
/// decode would turn one unreadable field into a whole history discarded.
struct ArchiveProgressState: Codable {
    static let currentVersion = 1

    var version: Int
    var days: [String: DayProgress]

    static let empty = ArchiveProgressState(version: currentVersion, days: [:])

    init(version: Int, days: [String: DayProgress]) {
        self.version = version
        self.days = days
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        version = c.lenient(.version, Self.currentVersion)
        days = c.lenient(.days, [:])
    }
}

extension GameStorage {
    /// A third key, and like `outcomesKey` the reason belongs beside it.
    ///
    /// **Never pruned.** Every day the player has ever played keeps its words
    /// here, which is the whole point: a day the calendar draws as finished must
    /// open with the words that finished it, whether that was yesterday or in
    /// June. The bound this replaces held fourteen days and reached 83% of the
    /// calendar the day it shipped, growing to 97% within a year, measured in
    /// `2026-09-13 Archive Day Progress.md`.
    ///
    /// **The daily blob stays small because this exists.** `storageKey` now
    /// holds only the board in play, plus a day still in flight across midnight,
    /// and it is the one rewritten on every accepted word. Keeping the history
    /// out of it is what keeps that write at a quarter of a millisecond instead
    /// of growing with the calendar: at three years of words the merged blob
    /// would cost 21 ms per find, which is longer than a frame.
    ///
    /// **Invisible to an older build**, which has never heard of this key and
    /// therefore cannot rewrite it. A TestFlight rollback loses nothing here, and
    /// `PersistedState.currentVersion` stays at 1 because a new key is not a
    /// change to the old one's format.
    static let archiveKey = "peach-of-a-word/archive/v1"

    func readArchive() -> ArchiveProgressState {
        guard let data = store.data(forKey: Self.archiveKey) else { return .empty }
        // Corrupt or truncated costs the archived words and nothing else. The
        // board in play and the streak live under a different key.
        return (try? JSONDecoder().decode(ArchiveProgressState.self, from: data)) ?? .empty
    }

    func writeArchive(_ state: ArchiveProgressState) {
        var state = state
        state.version = ArchiveProgressState.currentVersion
        guard let data = try? JSONEncoder().encode(state) else { return }
        store.set(data, forKey: Self.archiveKey)
    }

    /// A second key, and the reason is worth stating where it is used.
    ///
    /// The outcomes map is never pruned and is written at most twice a day,
    /// where the main blob is pruned to fourteen days and is rewritten on every
    /// find. Keeping them apart means the find path never carries the archive's
    /// weight, and it means an older build that has never heard of this key
    /// cannot rewrite it. A TestFlight rollback therefore loses nothing here,
    /// rather than silently dropping the history on the next find.
    ///
    /// It is also why `PersistedState.currentVersion` stays at 1. Adding this
    /// fact needed no change to that blob at all, and a bump would mean an older
    /// build reading a newer blob, failing the `version <=` guard in `read`, and
    /// starting clean: the streak gone, for a field it did not need to
    /// understand.
    static let outcomesKey = "peach-of-a-word/outcomes/v1"

    func readOutcomes() -> OutcomeState {
        guard let data = store.data(forKey: Self.outcomesKey) else { return .empty }
        // Corrupt or truncated costs the outcomes and nothing else. The streak
        // lives under a different key and is not in reach of this failure.
        return (try? JSONDecoder().decode(OutcomeState.self, from: data)) ?? .empty
    }

    func writeOutcomes(_ state: OutcomeState) {
        var state = state
        state.version = OutcomeState.currentVersion
        guard let data = try? JSONEncoder().encode(state) else { return }
        store.set(data, forKey: Self.outcomesKey)
    }

    /// What happened on a day, or nil if nothing was ever recorded for it.
    ///
    /// Nil means "no record", which the calendar must draw as *before this*
    /// rather than as *you did not finish*.
    public func outcome(dayIndex: Int) -> DayOutcome? {
        readOutcomes().days[String(dayIndex)]
    }

    /// Record how far a day's board got. **There is no prune here, and that is
    /// the point of the type existing separately.**
    public func recordOutcome(dayIndex: Int, _ outcome: DayOutcome) {
        var state = readOutcomes()
        state.days[String(dayIndex)] = outcome
        writeOutcomes(state)
    }

    /// Raise a day's outcome to what its board shows, as the board opens.
    ///
    /// **The board is recomputed from the word lists every time it opens, and
    /// the outcome is written only by a find**, so a change to the lists leaves
    /// the two apart. A word demoted out of the basket made a board that was one
    /// short a full basket: the board said so, the calendar went on drawing the
    /// day finished, and the next find on it, any find, played the full basket
    /// card and recorded the basket as caught up later, for a basket nobody had
    /// just completed. Raised here, before `completionAlreadySeen` reads it, the
    /// calendar agrees with the board and the card has already been seen.
    ///
    /// **Raised, never lowered.** The stored rung is the high-water mark, as it
    /// is for a find, so a board that now recomputes below its record keeps the
    /// record.
    ///
    /// **On the day it already carries.** A day finished on the day stays on the
    /// day and one caught up later stays later: what moved is the lists, not
    /// when it was played. A day with words and no record takes its own index,
    /// as the back-fill gives one, since only play before the archive leaves
    /// words without an outcome.
    ///
    /// **Not before the one-time back-fill.** It writes each day's first
    /// outcome, the run's floor included, and passes over a day that already has
    /// one, so a raise ahead of it would take the run's place.
    ///
    /// An empty board must not claim to have been played, the back-fill's rule
    /// and live play's. Returns whether anything was written.
    @discardableResult
    public func raiseOutcomeOnOpening(dayIndex: Int, found: [String], puzzle: Puzzle) -> Bool {
        guard !found.isEmpty else { return false }
        var state = readOutcomes()
        guard state.backFilled else { return false }

        let key = String(dayIndex)
        let reached = rungReached(computeTier(found: Set(found), puzzle: puzzle))
        let stored = state.days[key]
        if let stored, stored.reached >= reached { return false }

        state.days[key] = DayOutcome(reached: reached, on: stored?.on ?? dayIndex, fromStreak: false)
        writeOutcomes(state)
        return true
    }

    /// Replace the whole map, keeping the back-fill marker.
    ///
    /// **A replace, deliberately, not a merge.** The one caller that wants this
    /// is putting a known history in place, and merging would leave whatever was
    /// there before showing through: a seeded calendar came back with two cells
    /// that were meant to be empty carrying values from an earlier seed, and it
    /// was only caught by checking the render against the spec cell by cell.
    ///
    /// The marker survives because it records something about the streak
    /// expansion rather than about any day, and re-arming it here would make a
    /// dead run expand a second time over the map that just replaced it.
    /// Put the archive back to never expanded: no days, and the flag down.
    ///
    /// **For a seed that wants to watch the expansion happen rather than plant
    /// its result.** `adoptStreak` re-arms the flag too, but only when it
    /// actually takes, and it refuses a count that does not beat the live one.
    /// A seed run twice would then clear the days without re-arming and leave an
    /// empty calendar, which looks exactly like the expansion having produced
    /// nothing.
    ///
    /// Internal, not `#if DEBUG`. See `Seeding`.
    func rearmBackFill() {
        var outcomes = readOutcomes()
        outcomes.days = [:]
        outcomes.backFilled = false
        writeOutcomes(outcomes)
    }

    /// Replace the whole outcome map.
    ///
    /// **The one write the storage design refuses.** Everything else here adds a
    /// day or raises one; this can lower or erase any of them, which is exactly
    /// what the separate, never-pruned key exists to prevent. Its only callers
    /// are the seeds that plant a calendar to look at, and the tests.
    ///
    /// **Internal, where this used to be `public` behind `#if DEBUG`.** The gate
    /// was right about what it was protecting and wrong about how. It kept a
    /// shipping app from reaching this, and it also kept the whole engine suite
    /// from compiling in the configuration that ships, because a test that calls
    /// this is a test that cannot exist in Release. The module boundary does the
    /// same job without that cost: the app imports `PeachEngine` as a module and
    /// cannot see anything internal to it, in any configuration, while the tests
    /// use `@testable import` and can. See `Seeding` for the app's way in.
    func replaceOutcomes(_ outcomes: [Int: DayOutcome]) {
        var state = readOutcomes()
        state.days = Dictionary(
            uniqueKeysWithValues: outcomes.map { (String($0.key), $0.value) }
        )
        writeOutcomes(state)
    }

    /// Every outcome, keyed by day index, for drawing the grid.

    ///
    /// Keys that are not integers are dropped rather than crashing: they cannot
    /// be produced by this code, and a hand-edited or foreign blob is not worth
    /// a trap.
    public func allOutcomes() -> [Int: DayOutcome] {
        var result: [Int: DayOutcome] = [:]
        for (key, value) in readOutcomes().days {
            if let day = Int(key) { result[day] = value }
        }
        return result
    }
}

// MARK: An ended board

extension GameStorage {
    /// The days whose board was ended, each with the word it was ended under
    /// (seeing what you missed, decided 10 December 2026).
    ///
    /// **Its own key, never pruned, and not a field of `DayOutcome`.** Codable
    /// re-encoding drops a field it doesn't know, so a build from before this,
    /// a TestFlight rollback, would erase the mark from every outcome it
    /// rewrote. So would every writer here that builds a fresh outcome:
    /// `raiseOutcome`, `raiseOutcomeOnOpening`, `applyImport` and the
    /// back-fill. A key an older build has never heard of, it never rewrites.
    /// Kept by day and word, as the word lists are, so a day whose word the
    /// calendar moved is not ended under the new one.
    static let endedKey = "peach-of-a-word/ended/v1"

    struct EndedState: Codable {
        var version = 1
        var days: [String: String] = [:]
    }

    func readEnded() -> [String: String] {
        guard let data = store.data(forKey: Self.endedKey) else { return [:] }
        return (try? JSONDecoder().decode(EndedState.self, from: data))?.days ?? [:]
    }

    /// End a day's board, so it takes no more finds and its missing basket
    /// words show. Returns whether the day is ended.
    ///
    /// **Refused to a day with no finds saved under its word,** since the board
    /// offers it only after a first find. So an ended day always has its
    /// outcome, from that find, and this leaves the outcome as it was: the
    /// streak, the calendar's mark and the reminder read it as before.
    @discardableResult
    public func endDay(dayIndex: Int, sourceWord: String) -> Bool {
        guard !loadDayProgress(dayIndex: dayIndex, sourceWord: sourceWord).isEmpty else {
            return false
        }
        var days = readEnded()
        days[String(dayIndex)] = sourceWord
        guard let data = try? JSONEncoder().encode(EndedState(days: days)) else { return false }
        store.set(data, forKey: Self.endedKey)
        return true
    }

    /// Whether a day's board was ended under this word.
    public func dayEnded(dayIndex: Int, sourceWord: String) -> Bool {
        readEnded()[String(dayIndex)] == sourceWord
    }

    /// The days ended under the word each has now. `sourceWord` is the day's
    /// word from the calendar, or nil before the word lists have loaded, when
    /// the word it was ended under stands in, as in `daysWithTheirWordFound`.
    public func endedDays(sourceWord: (Int) -> String?) -> Set<Int> {
        Set(readEnded().compactMap { key, ended in
            guard let day = Int(key) else { return nil }
            return (sourceWord(day) ?? ended) == ended ? day : nil
        })
    }
}

/// The title's peach as it last stood: one day and its stage.
///
/// Lenient field by field, as every value here is, so a half-written entry
/// reads as no stage rather than as a throw: a missing day matches no day,
/// and a missing stage names none.
struct RememberedStage: Codable {
    var day: Int
    var stage: String

    init(day: Int, stage: String) {
        self.day = day
        self.stage = stage
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        day = c.lenient(.day, Int.min)
        stage = c.lenient(.stage, "")
    }
}

extension GameStorage {
    /// A fourth key: the stage the title's peach reached on a day, so the
    /// title can draw it before the word lists load.
    ///
    /// **Why it is stored at all.** A stage is computed from the board, and the
    /// title draws before the board exists. The outcome says played, cleared or
    /// basket, which is three answers to a question with seven. So the stage is
    /// remembered whenever it changes, and the title draws the remembered one
    /// until today's board is ready (Antoine's choice, 24 October 2026).
    ///
    /// **Its own key, not a field beside the day's words.** The words' blob is
    /// rewritten on every find and is the one thing whose loss costs a streak;
    /// this changes at most seven times a day and costs a drawing if it is lost.
    /// One day only: the title asks about today, so yesterday's stage is
    /// overwritten rather than kept.
    static let stageKey = "peach-of-a-word/stage/v1"

    /// The stage remembered for a day, or nil when none was, when the one
    /// remembered is another day's, or when it is a stage this build does not
    /// know.
    public func rememberedStage(dayIndex: Int) -> GrowthStage? {
        guard let data = store.data(forKey: Self.stageKey),
              let remembered = try? JSONDecoder().decode(RememberedStage.self, from: data),
              remembered.day == dayIndex
        else { return nil }
        return GrowthStage(rawValue: remembered.stage)
    }

    /// Remember a day's stage. Writes only when it differs from what is
    /// already remembered, so a find that keeps the stage costs no write.
    public func rememberStage(_ stage: GrowthStage, dayIndex: Int) {
        guard rememberedStage(dayIndex: dayIndex) != stage,
              let data = try? JSONEncoder().encode(RememberedStage(day: dayIndex, stage: stage.rawValue))
        else { return }
        store.set(data, forKey: Self.stageKey)
    }
}

/// The board in play as it last stood: the day it is the board for, and the
/// day it was in play on.
///
/// **Whole or nothing, unlike the values above.** They fall back field by
/// field because a partial outcome or stage is still worth something. A
/// partial record of the board is not: a board with no day it was in play on
/// could be any day's, and the only safe reading of it is today's board. So
/// the synthesized decoder is used and a throw reads as no record.
struct BoardInPlay: Codable, Equatable {
    var board: Int
    var on: Int
}

extension GameStorage {
    /// A fifth key: the board in play, so a launch later the same day opens on
    /// the board she was on rather than on today's.
    ///
    /// **Why it is stored at all.** Switching away and back always kept her
    /// place, since the view was still there. A launch did not: the app ended,
    /// whether she swiped it away or iOS ended it in the background, and the
    /// load built today's board, because nothing remembered which one was open.
    /// Bea opened a past day, closed the app, and came back to today's
    /// (5 November 2026).
    ///
    /// **Its own key, and one board only.** It changes when a board opens, not
    /// on a find, and losing it costs a tap into Past days. The day it was in
    /// play on is kept with it so it is never read on a later day: a new day
    /// opens on the title, which leads to today.
    static let boardKey = "peach-of-a-word/board/v1"

    /// Remember the board now in play. Writes only a change, so a launch that
    /// opens on today's board again costs no write. One that opens on a past
    /// day costs two, since the launch adopts today's board before the past
    /// day's.
    public func rememberBoardInPlay(dayIndex: Int, todayIndex: Int) {
        let board = BoardInPlay(board: dayIndex, on: todayIndex)
        guard readBoardInPlay() != board, let data = try? JSONEncoder().encode(board) else { return }
        store.set(data, forKey: Self.boardKey)
    }

    /// The past day to open at launch: the board in play earlier today, when it
    /// was a past day's. Nil for today's board, which the launch opens anyway,
    /// for a board last in play on an earlier day, and for no record.
    ///
    /// Whether the day can still be opened is the archive's gate to say, not
    /// this: `openArchiveDay` refuses a day before the calendar's first.
    public func pastBoardToResume(todayIndex: Int) -> Int? {
        guard let kept = readBoardInPlay(), kept.on == todayIndex, kept.board < todayIndex
        else { return nil }
        return kept.board
    }

    private func readBoardInPlay() -> BoardInPlay? {
        store.data(forKey: Self.boardKey).flatMap { try? JSONDecoder().decode(BoardInPlay.self, from: $0) }
    }
}

extension GameStorage {
    /// Peach rush's runs, by day: the first run of each day, kept.
    ///
    /// **Their own key.** A run's record is the run's: its words, its points
    /// and how it ended, for its result and its share. Its words reach the
    /// day's basket when it ends, as finds, through `carryRun` or the board's
    /// find path, never through this key.
    static let runsKey = "peach-of-a-word/runs/v1"

    /// The run in flight, if one is: one run, today's, saved at each find and
    /// each pause.
    static let runInFlightKey = "peach-of-a-word/run-in-flight/v1"

    /// The runs, **each day decoded on its own.** Decoded whole, one record
    /// that failed to decode read as no runs at all, and the next run kept
    /// wrote a map of itself alone, losing every day before it. A record that
    /// can't be read is left out, and goes at the next write; the web's save
    /// reads its runs the same way.
    private func readRuns() -> [String: RunRecord] {
        guard let data = store.data(forKey: Self.runsKey),
              let days = try? JSONDecoder().decode([String: OneRun].self, from: data)
        else { return [:] }
        return days.compactMapValues(\.record)
    }

    /// One day's record, or nil where it can't be read.
    private struct OneRun: Decodable {
        let record: RunRecord?
        init(from decoder: Decoder) throws {
            record = try? RunRecord(from: decoder)
        }
    }

    /// Peach rush's streak, from the runs kept (Antoine, 28 November 2026):
    /// never a counter of its own, so it can't drift from them, and it goes
    /// when they do.
    public func runStreak(todayIndex: Int) -> Int {
        PeachEngine.runStreak(days: Set(readRuns().keys.compactMap(Int.init)), today: todayIndex)
    }

    /// A day's run, if it was played.
    public func runRecord(dayIndex: Int) -> RunRecord? {
        readRuns()[String(dayIndex)]
    }

    /// Keep a day's run. **Only the first:** a day that already has one keeps
    /// it, and this returns false.
    @discardableResult
    public func recordRun(_ record: RunRecord) -> Bool {
        var runs = readRuns()
        guard runs[String(record.day)] == nil else { return false }
        runs[String(record.day)] = record
        guard let data = try? JSONEncoder().encode(runs) else { return false }
        store.set(data, forKey: Self.runsKey)
        return true
    }

    /// The day Play last showed today's letters (Antoine, 28 November 2026).
    ///
    /// **One day, the latest,** since only today's is ever asked. Its own key,
    /// so it touches neither the basket's nor a run's. Saved the moment the
    /// letters show, so no way back to the title and no relaunch offers the
    /// run again that day.
    static let lettersShownKey = "peach-of-a-word/letters-shown/v1"

    /// Mark a day's letters shown, by Play.
    public func markLettersShown(dayIndex: Int) {
        store.set(try? JSONEncoder().encode(dayIndex), forKey: Self.lettersShownKey)
    }

    /// Whether Play showed this day's letters.
    public func lettersShown(dayIndex: Int) -> Bool {
        store.data(forKey: Self.lettersShownKey)
            .flatMap { try? JSONDecoder().decode(Int.self, from: $0) } == dayIndex
    }

    public func runInFlight() -> RunInFlight? {
        store.data(forKey: Self.runInFlightKey)
            .flatMap { try? JSONDecoder().decode(RunInFlight.self, from: $0) }
    }

    public func saveRunInFlight(_ run: RunInFlight?) {
        store.set(run.flatMap { try? JSONEncoder().encode($0) }, forKey: Self.runInFlightKey)
    }

    /// A run's words, into its day's basket, as if found on its board
    /// (Antoine, 25 November 2026, reversing "nothing carries"): the words its
    /// board takes, after the basket's own, since a run is only offered before
    /// the basket's first find; the outcome they reach, on the run's own day;
    /// and the streak, when they reach its rank, by `recordDailyCleared`'s
    /// rule, which takes today, and yesterday's run ended since midnight. A run
    /// that fills the basket owes the full basket's card, which plays when the
    /// basket next opens.
    ///
    /// **For a run whose board isn't the one in play:** one left waiting
    /// overnight, ended at the next launch. A run that ends on its own board
    /// goes in through the board's find path instead, so the screen and the
    /// store can't disagree. The shape is `applyImport`'s.
    ///
    /// Returns whether any word was new to the basket.
    @discardableResult
    public func carryRun(_ record: RunRecord, puzzle: Puzzle, todayIndex: Int) -> Bool {
        let mine = loadDayProgress(dayIndex: record.day, sourceWord: puzzle.sourceWord)
        let known = Set(mine)
        let new = record.words.filter { puzzle.validationWords.contains($0) && !known.contains($0) }
        guard !new.isEmpty else { return false }
        let merged = mine + new
        saveDayProgress(dayIndex: record.day, sourceWord: puzzle.sourceWord, found: merged,
                        fromArchive: record.day != todayIndex)

        let before = computeTier(found: known, puzzle: puzzle)
        let after = computeTier(found: Set(merged), puzzle: puzzle)
        raiseOutcome(dayIndex: record.day, reached: rungReached(after), on: record.day)
        if after.index >= streakTierIndex {
            recordDailyCleared(dayIndex: record.day, todayIndex: todayIndex, fromArchive: false)
        }
        if isComplete(after), !isComplete(before) { oweCompletion(dayIndex: record.day) }
        return true
    }

    /// The day's run filled its basket, and the full basket's card hasn't
    /// played yet.
    public func owesCompletion(dayIndex: Int) -> Bool {
        runRecord(dayIndex: dayIndex)?.completionOwed ?? false
    }

    /// The day's run filled its basket: its card is owed until the basket
    /// next opens. Kept on the run's record, so a relaunch keeps it owed.
    public func oweCompletion(dayIndex: Int) { setCompletionOwed(true, dayIndex: dayIndex) }

    /// The full basket's card has played.
    public func settleCompletion(dayIndex: Int) { setCompletionOwed(false, dayIndex: dayIndex) }

    /// The day's run found the peach of a word, and its card hasn't been
    /// seen: it opens once, on the first screen after the run ends (Antoine,
    /// 25 November 2026). Kept on the run's record, with the word, so a run
    /// ended at the next launch, or a relaunch, keeps it owed.
    public func owePeachCard(_ word: String, dayIndex: Int) {
        updateRun(dayIndex: dayIndex) { $0.owedPeachCard = word }
    }

    /// The latest day whose run's peach of a word is owed, and the word.
    public func owedPeachCard() -> (day: Int, word: String)? {
        readRuns().values
            .compactMap { record in record.owedPeachCard.map { (day: record.day, word: $0) } }
            .max { $0.day < $1.day }
    }

    /// The run's peach of a word's card has been seen.
    public func settlePeachCard(dayIndex: Int) {
        updateRun(dayIndex: dayIndex) { $0.owedPeachCard = nil }
    }

    private func setCompletionOwed(_ owed: Bool, dayIndex: Int) {
        updateRun(dayIndex: dayIndex) { $0.completionOwed = owed }
    }

    /// Change a day's kept run, if it has one, and write the runs back only
    /// when something changed.
    private func updateRun(dayIndex: Int, _ change: (inout RunRecord) -> Void) {
        var runs = readRuns()
        guard let record = runs[String(dayIndex)] else { return }
        var changed = record
        change(&changed)
        guard changed != record else { return }
        runs[String(dayIndex)] = changed
        guard let data = try? JSONEncoder().encode(runs) else { return }
        store.set(data, forKey: Self.runsKey)
    }

    /// A run left in flight on an earlier day ends with what it had, kept as
    /// that day's. Asked at launch and at a new day. Returns the day it ended.
    @discardableResult
    public func endRunLeftBefore(todayIndex: Int) -> Int? {
        guard let waiting = runInFlight(), waiting.day < todayIndex else { return nil }
        recordRun(waiting.ended(early: false))
        saveRunInFlight(nil)
        return waiting.day
    }
}

extension GameStorage {
    /// Expand a transferred streak run into one outcome per day it covers. Once.
    ///
    /// **Why this exists at all.** A streak is a run-length encoding of cleared
    /// days: `recordDailyCleared` only increments when `last == dayIndex - 1`, so
    /// `count: 70, lastClearedDayIndex: L` proves that every day from `L - 69` to
    /// `L` reached the streak rank. That is seventy days of history the web never
    /// stored per-day and this app never stored at all, and it is destroyed by
    /// the first clear after a missed day, when `count` is set back to 1. This
    /// converts it into something durable before that happens.
    ///
    /// **It reads the STORED pair, never `currentStreak(todayIndex:)`.** That
    /// function returns 0 once the run is dead, and a dead run is still a true
    /// record of the days it covers. Reading the live value would silently expand
    /// nothing in exactly the case this was written for.
    ///
    /// **It clamps at the first playable day.** A run reaching back past the
    /// daily epoch would write outcomes for dates that have no board. Bea's
    /// seventy days start nine days after the epoch, so this is theoretical
    /// today; it stops being theoretical the moment a run is longer or
    /// `dailyEpoch` is re-anchored, which `Config.swift` documents as a thing
    /// that can happen.
    ///
    /// **It never overwrites a day that already has an outcome.** A day played
    /// here carries a richer record than the run can express, and the run can
    /// only ever claim `cleared`: the web did not record basket completion, so an
    /// expanded day must not claim it.
    ///
    /// - Parameter firstPlayableDayIndex: the daily epoch in storage days. Passed
    ///   in rather than derived here for the same reason `dayIndex` takes a time
    ///   zone: the engine does not reach for ambient values.
    /// - Returns: how many days were written, so a caller can tell whether the
    ///   expansion actually found anything.
    @discardableResult
    public func backFillOutcomesFromStreak(firstPlayableDayIndex: Int) -> Int {
        backFillOutcomes(
            firstPlayableDayIndex: firstPlayableDayIndex, fromPlay: { _, _, _ in nil }
        ).fromStreak
    }

    /// Build the archive once, taking the play record over the run wherever it
    /// reaches further.
    ///
    /// **The run is the weakest true statement about a day, and some days can do
    /// better.** A run establishes only that the day reached the streak rank. A
    /// day whose found words are still stored was played here and can be
    /// classified exactly as live play classifies it, which is the difference
    /// between a recent basket day keeping its heart and losing it for good:
    /// this write is never revised, so no later pass can recover what is not
    /// taken now. The words themselves are no longer pruned, but the walk that
    /// reaches them is capped at `backFillWalkLimit`, so the same one chance
    /// applies to any day beyond it.
    ///
    /// **The play record may only ever raise a day inside the run, never lower
    /// it.** `classify` recomputes a rung from stored words, and that
    /// computation depends on the lexicon, the tier thresholds and the scoring,
    /// none of which are frozen. If any of them moved between the build that
    /// stored the words and the build running this, a day that genuinely cleared
    /// can recompute below the rank and would be written as `incomplete`
    /// permanently. Inside the run, the rung is floored at `cleared`, so the
    /// worst this can do is agree with the run.
    ///
    /// - Parameters:
    ///   - firstPlayableDayIndex: the daily epoch in storage days.
    ///   - classify: given a day index, the source word stored with its
    ///     progress, and the words found, the rung that day reached, or nil if
    ///     it cannot be classified. Passed in because classifying needs the word
    ///     lists, which the engine does not hold.
    /// - Returns: how many days each source accounted for.
    @discardableResult
    public func backFillOutcomes(
        firstPlayableDayIndex: Int,
        fromPlay classify: (Int, String, [String]) -> Int?
    ) -> BackFillCounts {
        var outcomes = readOutcomes()
        guard !outcomes.backFilled else { return BackFillCounts(fromPlay: 0, fromStreak: 0) }
        // Marked done even when there is nothing to expand, so this does not run
        // on every launch forever. `adoptStreak` re-arms it if a transfer lands
        // later.
        outcomes.backFilled = true

        let state = read()
        let streak = state.streak
        // Both stores. The play record used to live entirely in the daily blob;
        // now everything older than the board in play is under `archiveKey`.
        let dayProgress = allDayProgress()
        // The same days the import fills for a web run (`DaysImport.swift`).
        var run: ClosedRange<Int>?
        if let last = streak.lastClearedDayIndex {
            run = Self.run(count: streak.count, lastClearedDayIndex: last,
                           firstPlayableDayIndex: firstPlayableDayIndex, todayIndex: last)
        }

        var counts = BackFillCounts(fromPlay: 0, fromStreak: 0)

        // The play record first. Enumerated from the days that have progress,
        // which the caller caps, rather than from the run, which can be any
        // length. A day that reaches neither is covered by the run below.
        for (key, progress) in dayProgress {
            guard let day = Int(key), outcomes.days[key] == nil else { continue }
            // An empty board must not claim to have been played. Same rule, and
            // the same reason, as the guard in the caller that records live play.
            guard !progress.found.isEmpty else { continue }
            guard let reached = classify(day, progress.sourceWord, progress.found) else { continue }

            if run?.contains(day) == true, reached < DayOutcome.cleared {
                // The run knows more than the recomputation found. Take the run.
                outcomes.days[key] = DayOutcome(
                    reached: DayOutcome.cleared, on: day, fromStreak: true
                )
                counts.fromStreak += 1
            } else {
                // A board can only have been played on its own day here, because
                // nothing could open a past one until the archive existed and
                // this runs once, before it can have been used.
                outcomes.days[key] = DayOutcome(reached: reached, on: day, fromStreak: false)
                counts.fromPlay += 1
            }
        }

        // Then the run, for every day the play record could not speak for.
        if let run {
            for day in run where outcomes.days[String(day)] == nil {
                outcomes.days[String(day)] = DayOutcome(
                    reached: DayOutcome.cleared, on: day, fromStreak: true
                )
                counts.fromStreak += 1
            }
        }

        writeOutcomes(outcomes)
        return counts
    }
}

/// What one run of the archive back-fill accounted for, by source.
public struct BackFillCounts: Equatable, Sendable {
    /// Days classified from words still held in the main blob.
    public var fromPlay: Int
    /// Days the streak's run established, including any the play record could
    /// not raise above it.
    public var fromStreak: Int

    public init(fromPlay: Int, fromStreak: Int) {
        self.fromPlay = fromPlay
        self.fromStreak = fromStreak
    }
}

#if DEBUG
extension GameStorage {
    /// The seeds' door into the writes the storage design otherwise refuses.
    ///
    /// **Debug only, and a door rather than a set of public functions.** The
    /// capabilities behind it are internal, so a shipping app cannot reach them
    /// whatever the build flags say. This is what lets the app's own seeds reach
    /// them anyway, and it puts that fact at the call site: `storage.seeding`
    /// reads as debug scaffolding in a way `storage.replaceOutcomes` did not.
    ///
    /// A Release build has no `seeding`, so a call to one of these from
    /// shipping code fails to compile, which is the check the old `#if DEBUG`
    /// was there to provide.
    public var seeding: Seeding { Seeding(storage: self) }

    public struct Seeding {
        let storage: GameStorage

        /// Replace the whole outcome map. See `GameStorage.replaceOutcomes`.
        public func replaceOutcomes(_ outcomes: [Int: DayOutcome]) {
            storage.replaceOutcomes(outcomes)
        }

        /// Put the archive back to never expanded. See
        /// `GameStorage.rearmBackFill`.
        public func rearmBackFill() { storage.rearmBackFill() }

        /// Erase every stored day's words, the streak and every outcome, so a
        /// seed or `-resetProgress` starts from a phone that has never been
        /// played. The app calls it before the store is first read.
        ///
        /// **A seed that models a first open has to own the whole store.** The
        /// `bea` seed wrote its inputs on top of whatever the simulator already
        /// held, and `-resetProgress` then cleared only today. On 2026-09-23 a sweep
        /// of positive `-dayOffset` launches left about thirty days of words
        /// dated after today; the back-fill walks the fourteen newest days with
        /// words, so those filled the walk, none of the seed's basket days was
        /// ever rebuilt, and the test failed from then on (issue #73).
        public func eraseAll() { storage.eraseAllForSeeding() }
    }

    /// See `Seeding.eraseAll`. Removes the nine blobs outright rather than
    /// writing empty ones, which is what a fresh install reads as. The
    /// remembered stage goes too, or a reset launch would draw the last test's,
    /// and so does the board in play, or it would open on the last test's past
    /// day.
    func eraseAllForSeeding() {
        for key in [Self.storageKey, Self.archiveKey, Self.outcomesKey, Self.stageKey,
                    Self.boardKey, Self.runsKey, Self.runInFlightKey, Self.lettersShownKey,
                    Self.endedKey] {
            store.set(nil, forKey: key)
        }
    }
}
#endif
