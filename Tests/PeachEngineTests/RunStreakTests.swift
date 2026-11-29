import Foundation
import Testing
@testable import PeachEngine

/// Peach rush's streak: the days in a row with a run kept (Antoine, 28
/// November 2026). Counted from the runs the phone already keeps, never from
/// a counter of its own, so it can't drift from them. Apart from the basket's
/// streak, which stays as it is.
@Suite("peach rush's streak")
struct RunStreakTests {
    static let today = 330

    static func run(_ day: Int) -> RunRecord {
        RunRecord(day: day, words: ["sea"], points: 1, peachFound: false,
                  endedEarly: false, secondsLeft: 0, length: 90)
    }

    // MARK: The rule, held to the web's fixture

    @Test("the rule gives the fixture's answer", arguments: runStreakVectors)
    func theFixture(_ vector: RunStreakVector) {
        #expect(runStreak(days: vector.days, today: vector.today) == vector.streak)
    }

    // MARK: From the runs kept

    @Test("a run each day counts up, and a day with no run breaks it")
    func countsUpAndBreaks() {
        let storage = GameStorage(store: InMemoryStore())
        for day in (Self.today - 2)...Self.today { storage.recordRun(Self.run(day)) }
        #expect(storage.runStreak(todayIndex: Self.today) == 3)
        // Two days on with no run: broken.
        #expect(storage.runStreak(todayIndex: Self.today + 2) == 0)
    }

    @Test("today with no run yet still shows yesterday's count")
    func todayHoldsUntilMidnight() {
        let storage = GameStorage(store: InMemoryStore())
        for day in (Self.today - 3)...(Self.today - 1) { storage.recordRun(Self.run(day)) }
        #expect(storage.runStreak(todayIndex: Self.today) == 3)
    }

    @Test("a run left waiting overnight counts for its own day")
    func aWaitingRunCountsForItsDay() {
        let storage = GameStorage(store: InMemoryStore())
        storage.recordRun(Self.run(Self.today - 2))
        storage.saveRunInFlight(RunInFlight(day: Self.today - 1, words: ["sea"], points: 1,
                                            peachFound: false, remaining: 40, length: 90))
        // Still waiting: it hasn't ended, so it doesn't count yet.
        #expect(storage.runStreak(todayIndex: Self.today - 1) == 1)
        // The next open keeps it as its own day's.
        #expect(storage.endRunLeftBefore(todayIndex: Self.today) == Self.today - 1)
        #expect(storage.runStreak(todayIndex: Self.today) == 2)
    }

    @Test("a day with only the basket played doesn't count")
    func theBasketAloneIsNoRun() {
        let storage = GameStorage(store: InMemoryStore())
        storage.recordRun(Self.run(Self.today - 2))
        storage.saveDayProgress(dayIndex: Self.today - 1, sourceWord: "serenade",
                                found: ["sea", "near"], fromArchive: false)
        storage.recordDailyCleared(dayIndex: Self.today - 1, todayIndex: Self.today - 1,
                                   fromArchive: false)
        #expect(storage.runStreak(todayIndex: Self.today) == 0)
    }

    // The seeds' erase is Debug only; on a phone, deleting the app erases.
    #if DEBUG
    @Test("erasing everything clears it")
    func erasingClearsIt() {
        let storage = GameStorage(store: InMemoryStore())
        for day in (Self.today - 1)...Self.today { storage.recordRun(Self.run(day)) }
        #expect(storage.runStreak(todayIndex: Self.today) == 2)
        storage.seeding.eraseAll()
        #expect(storage.runStreak(todayIndex: Self.today) == 0)
    }
    #endif

    // MARK: Each day read on its own

    /// The runs are one map. Decoded whole, one record that failed to decode
    /// would read as no runs at all, and the next run kept would write a map
    /// of itself alone, losing every day before it.
    @Test("a record that can't be read loses no other day, now or at the next run kept")
    func oneBadRecordLosesNoOtherDay() throws {
        let store = InMemoryStore()
        let good = String(decoding: try JSONEncoder().encode(Self.run(Self.today - 1)), as: UTF8.self)
        let map = "{\"\(Self.today - 1)\": \(good), \"\(Self.today - 2)\": {\"day\": \"not a day\"}}"
        store.set(Data(map.utf8), forKey: GameStorage.runsKey)
        let storage = GameStorage(store: store)
        #expect(storage.runRecord(dayIndex: Self.today - 1) == Self.run(Self.today - 1))
        #expect(storage.recordRun(Self.run(Self.today)))
        #expect(storage.runRecord(dayIndex: Self.today - 1) == Self.run(Self.today - 1))
        #expect(storage.runStreak(todayIndex: Self.today) == 2)
    }
}
