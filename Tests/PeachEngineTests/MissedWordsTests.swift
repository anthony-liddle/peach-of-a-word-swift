import Foundation
import Testing
@testable import PeachEngine

/// Seeing what you missed (decided 10 December 2026): after a first find, a
/// board can be ended, and the basket words not yet found are shown. It takes
/// no more finds after that, and nothing it shows counts as found.
///
/// What the engine holds of it here: the mark that a day was ended, refused
/// to a day with no finds, which outlives the day's words as the outcome does
/// and leaves the outcome as it was; and the day at random, which leaves
/// ended days out. A day's words refused once it has ended, and the days
/// brought from the web, come with the screen.
///
/// The board is `Fixture.puzzle`, SERENADE, whose basket is "sea", "near",
/// "dean" and "serenade": `DaysImportTests` pins what each set reaches.
@Suite("an ended board")
struct MissedWordsTests {
    let store = InMemoryStore()
    var storage: GameStorage { GameStorage(store: store) }

    static let first = 173
    static let today = 318
    static let crown = "serenade"

    func played(_ day: Int, _ words: [String]) {
        storage.saveDayProgress(dayIndex: day, sourceWord: Self.crown, found: words,
                                fromArchive: day != Self.today)
        storage.raiseOutcome(
            dayIndex: day,
            reached: rungReached(computeTier(found: Set(words), puzzle: Fixture.puzzle)),
            on: day
        )
    }

    // MARK: The mark

    @Test("ending a day marks it ended, under its own word only")
    func theMark() {
        played(300, ["sea"])
        #expect(storage.endDay(dayIndex: 300, sourceWord: Self.crown))
        #expect(storage.dayEnded(dayIndex: 300, sourceWord: Self.crown))
        #expect(!storage.dayEnded(dayIndex: 300, sourceWord: "nebulous"))
        #expect(!storage.dayEnded(dayIndex: 301, sourceWord: Self.crown))
        #expect(storage.endedDays { _ in Self.crown } == [300])
    }

    /// The calendar can move a day's word. A day ended under its old word is
    /// not ended under the new one, so it can be played again. Before the word
    /// lists load, the word it was ended under stands in, as with the peach.
    @Test("the ended days are the ones ended under the word each has now")
    func endedUnderTheirWord() {
        played(300, ["sea"])
        played(301, ["near"])
        storage.endDay(dayIndex: 300, sourceWord: Self.crown)
        storage.endDay(dayIndex: 301, sourceWord: Self.crown)
        #expect(storage.endedDays { $0 == 301 ? "nebulous" : Self.crown } == [300])
        #expect(storage.endedDays { _ in nil } == [300, 301])
    }

    /// Offered only after a first find (decided 10 December 2026), so a day
    /// with none can't be ended, and nothing is recorded for it.
    @Test("a day with no finds under its word can't be ended, and gets no outcome")
    func refusesADayWithNoFinds() {
        #expect(!storage.endDay(dayIndex: Self.today, sourceWord: Self.crown))
        #expect(!storage.dayEnded(dayIndex: Self.today, sourceWord: Self.crown))
        #expect(storage.outcome(dayIndex: Self.today) == nil)

        storage.saveDayProgress(dayIndex: 300, sourceWord: "nebulous", found: ["blue"],
                                fromArchive: true)
        #expect(!storage.endDay(dayIndex: 300, sourceWord: Self.crown))
        #expect(!storage.dayEnded(dayIndex: 300, sourceWord: Self.crown))
        #expect(storage.endedDays { _ in nil }.isEmpty)
    }

    @Test("ending keeps the outcome as it was, and the streak with it")
    func keepsTheOutcome() {
        played(300, ["serenade"])
        let outcome = storage.outcome(dayIndex: 300)
        let streak = storage.currentStreak(todayIndex: Self.today)
        #expect(storage.endDay(dayIndex: 300, sourceWord: Self.crown))
        #expect(storage.outcome(dayIndex: 300) == outcome)
        #expect(storage.currentStreak(todayIndex: Self.today) == streak)

        played(301, ["sea"])
        #expect(storage.endDay(dayIndex: 301, sourceWord: Self.crown))
        #expect(storage.outcome(dayIndex: 301)?.reached == DayOutcome.played)
    }

    // MARK: What it outlives

    @Test("stays ended when its words go, as the outcome does")
    func outlivesTheWords() {
        played(Self.today, ["sea"])
        #expect(storage.endDay(dayIndex: Self.today, sourceWord: Self.crown))
        storage.retirePastDays(todayIndex: Self.today + 1)
        #expect(storage.dayEnded(dayIndex: Self.today, sourceWord: Self.crown))
        storage.writeArchive(.empty)
        storage.write(.empty)
        #expect(storage.loadDayProgress(dayIndex: Self.today, sourceWord: Self.crown).isEmpty)
        #expect(storage.dayEnded(dayIndex: Self.today, sourceWord: Self.crown))
    }

    /// The mark has a key of its own, never a field of `DayOutcome`: every
    /// writer here that builds a fresh outcome would drop a field kept inside
    /// it, and so would a build from before this rewriting the outcomes. Each
    /// writer runs here over an ended day.
    @Test("stays ended through every writer of outcomes")
    func outlivesEveryOutcomeWriter() {
        played(300, ["sea"])
        #expect(storage.endDay(dayIndex: 300, sourceWord: Self.crown))

        storage.raiseOutcome(dayIndex: 300, reached: DayOutcome.cleared, on: Self.today)
        #expect(storage.dayEnded(dayIndex: 300, sourceWord: Self.crown))

        storage.recordOutcome(dayIndex: 300, DayOutcome(reached: DayOutcome.cleared, on: 300, fromStreak: false))
        #expect(storage.dayEnded(dayIndex: 300, sourceWord: Self.crown))

        storage.rearmBackFill()
        storage.backFillOutcomes(firstPlayableDayIndex: Self.first) { _, _, _ in DayOutcome.cleared }
        storage.raiseOutcomeOnOpening(dayIndex: 300, found: ["sea", "near", "dean", "serenade"],
                                      puzzle: Fixture.puzzle)
        #expect(storage.dayEnded(dayIndex: 300, sourceWord: Self.crown))

        _ = storage.adoptStreak(count: 3, lastClearedDayIndex: 302, todayIndex: 303)
        #expect(storage.dayEnded(dayIndex: 300, sourceWord: Self.crown))
    }

    @Test("a store from before this change has nothing ended, and reads as before")
    func anOlderStore() {
        played(300, ["sea"])
        played(Self.today, ["near"])
        let outcomes = storage.allOutcomes()
        // The same keys, read by a build that has the mark.
        let later = GameStorage(store: store)
        #expect(later.endedDays { _ in nil }.isEmpty)
        #expect(later.allOutcomes() == outcomes)
        #expect(later.loadDayProgress(dayIndex: 300, sourceWord: Self.crown) == ["sea"])
        later.saveDayProgress(dayIndex: Self.today, sourceWord: Self.crown,
                              found: ["near", "sea"], fromArchive: false)
        #expect(later.loadDayProgress(dayIndex: Self.today, sourceWord: Self.crown) == ["near", "sea"])
    }

    #if DEBUG
    /// A seed or `-resetProgress` starts from a phone never played, so the
    /// marks go with everything else.
    @Test("erasing for a seed takes the marks too")
    func erasedForSeeding() {
        played(300, ["sea"])
        #expect(storage.endDay(dayIndex: 300, sourceWord: Self.crown))
        storage.seeding.eraseAll()
        #expect(storage.endedDays { _ in nil }.isEmpty)
    }
    #endif

    // MARK: A day at random

    struct Seeded: RandomNumberGenerator {
        var state: UInt64
        mutating func next() -> UInt64 {
            state &+= 0x9E37_79B9_7F4A_7C15
            var z = state
            z = (z ^ (z >> 30)) &* 0xBF58_476D_1CE4_E5B9
            z = (z ^ (z >> 27)) &* 0x94D0_49BB_1331_11EB
            return z ^ (z >> 31)
        }
    }

    func draws(_ outcomes: [Int: DayOutcome], ended: Set<Int>, count: Int = 500) -> [Int?] {
        var generator = Seeded(state: 21)
        return (0..<count).map { _ in
            randomPastDay(firstPlayableDayIndex: 190, todayIndex: 200,
                          outcomes: outcomes, ended: ended, using: &generator)
        }
    }

    func finished(_ day: Int) -> DayOutcome {
        DayOutcome(reached: DayOutcome.cleared, on: day, fromStreak: false)
    }

    @Test("a day at random treats an ended day as done")
    func randomTreatsEndedAsDone() {
        var outcomes: [Int: DayOutcome] = [:]
        for day in 190..<200 { outcomes[day] = finished(day) }
        // Started and ended, and started but not ended: only the second is left.
        outcomes[193] = DayOutcome(reached: DayOutcome.played, on: 193, fromStreak: false)
        outcomes[197] = DayOutcome(reached: DayOutcome.played, on: 197, fromStreak: false)
        #expect(Set(draws(outcomes, ended: [193]).compactMap { $0 }) == [197])
    }

    @Test("its fallback over every past day leaves out the ended ones")
    func randomFallbackSkipsEnded() {
        var outcomes: [Int: DayOutcome] = [:]
        for day in 190..<200 { outcomes[day] = finished(day) }
        let picks = draws(outcomes, ended: [191, 192, 198]).compactMap { $0 }
        #expect(picks.count == 500)
        #expect(Set(picks).isDisjoint(with: [191, 192, 198]))
        #expect(Set(picks).count > 4)
    }

    @Test("with every past day ended, it draws nothing, as with no past day")
    func randomWithEveryDayEnded() {
        var outcomes: [Int: DayOutcome] = [:]
        for day in 190..<200 { outcomes[day] = finished(day) }
        #expect(draws(outcomes, ended: Set(190..<200)).allSatisfy { $0 == nil })
    }
}
