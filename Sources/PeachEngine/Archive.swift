/// What one cell of the calendar draws.
///
/// A pure function over a day and its stored outcome, in the engine rather than
/// in the view, so the six states are decided once and tested rather than
/// assembled out of nested `if let` inside a `ForEach`. The grid then has nothing
/// left to decide, which is what keeps a ninety-row `LazyVGrid` cheap.

/// The state of one day in the archive.
///
/// Seven cases, not six. The list in the brief covers the days that exist; a
/// grid also has to draw the ones that do not yet, because `dailySourceWord`
/// will happily compute any date including next year and the archive must refuse
/// it.
public enum DayMark: Equatable, Sendable {
    /// After today. Computable, deliberately not playable.
    case notYet
    /// Before the app, or opened and never played. **Must read as *before this*,
    /// never as *you did not finish*.** Those two are the same absence in
    /// storage and very different things to a player looking at a streak.
    case noRecord
    /// Found at least one word, below the rank that counts.
    case incomplete
    /// Reached the rank that counts toward the streak.
    /// - Parameters:
    ///   - onTheDay: recorded on the day itself rather than caught up later.
    ///   - fromStreak: established by the streak's run rather than by a record
    ///     of the play itself. Not a claim about where it was played.
    case cleared(onTheDay: Bool, fromStreak: Bool)
    /// Every set word found. The peak, and above the named ladder.
    case basket(onTheDay: Bool)
}

/// The mark for one day.
///
/// `reached` is compared with `>=` rather than `==` throughout, so a rung
/// written by a later build reads as at least a full basket rather than falling
/// through to `incomplete`. That is the whole reason `DayOutcome.reached` is an
/// `Int` and not an enum.
public func dayMark(for dayIndex: Int, outcome: DayOutcome?, todayIndex: Int) -> DayMark {
    // Checked before the outcome, deliberately. A future day carrying a record
    // is a bug or a clock change somewhere, and drawing it as playable would
    // hand out tomorrow's board; drawing it as "not yet" is true either way.
    guard dayIndex <= todayIndex else { return .notYet }
    guard let outcome else { return .noRecord }

    if outcome.reached >= DayOutcome.basket {
        // No `fromStreak` here on purpose. A run records no basket completion,
        // so the expansion cannot produce this; a basket carrying the flag came
        // from somewhere else and the run is not what established it.
        return .basket(onTheDay: outcome.on == dayIndex)
    }
    if outcome.reached >= DayOutcome.cleared {
        return .cleared(onTheDay: outcome.on == dayIndex, fromStreak: outcome.fromStreak)
    }
    return .incomplete
}

/// How far a board got, from its standing on the ladder.
///
/// **One function because there are two callers and they must not diverge.**
/// Live play records an outcome as the board is played; the back-fill rebuilds
/// one from words stored earlier. If those two disagreed, reopening a day could
/// draw it differently from the day it was played, and the back-fill's floor
/// inside a streak run is only safe while this is the same rule that wrote the
/// run in the first place.
public func rungReached(_ standing: TierStanding) -> Int {
    if isComplete(standing) { return DayOutcome.basket }
    if standing.index >= streakTierIndex { return DayOutcome.cleared }
    return DayOutcome.played
}

/// Every day the archive can offer, oldest first.
///
/// Empty before the first board exists, rather than a range that runs backwards.
public func archiveDayIndices(firstPlayableDayIndex: Int, todayIndex: Int) -> [Int] {
    guard firstPlayableDayIndex <= todayIndex else { return [] }
    return Array(firstPlayableDayIndex...todayIndex)
}

/// Whether the board on screen should be replaced with today's.
///
/// **An archive board never rolls over, and that is the single most likely bug
/// in this feature.** `rollOverIfNewDay` rebuilds whenever the board's day
/// differs from today, which is correct for every board that existed before the
/// archive and wrong for every board the archive opens: a past board differs by
/// definition, so without this the first foregrounding would swap a July board
/// for today's while it was still being played. The code would look right in
/// review, because it is right for the only case it was written against.
public func shouldRollOver(boardDayIndex: Int, todayIndex: Int, isArchive: Bool) -> Bool {
    guard !isArchive else { return false }
    return boardDayIndex != todayIndex
}

/// Whether this day's completion has already been celebrated.
///
/// **Read from the stored outcome, never from the restored found list**, and the
/// substitution is the point rather than an implementation detail.
///
/// `GameModel.adopt` used to seed its `completionSeen` flag by recomputing
/// `isComplete` over the words it had just restored. That is correct only while
/// a completed day always has its words: the found list is pruned and the
/// outcome is not, so a board completed in September and reopened after its
/// words have aged out restores an empty list, seeds `false`, and fires the
/// whole peak a second time while the calendar is already drawing that day
/// filled.
///
/// **The outcome remembers what the found list is allowed to forget.** That is
/// the whole reason the two facts are stored separately and pruned on different
/// schedules, and it is why this reads a different source from the one directly
/// to hand.
public func completionAlreadySeen(outcome: DayOutcome?) -> Bool {
    guard let outcome else { return false }
    return outcome.reached >= DayOutcome.basket
}

/// A past day at random, for the title's "A day at random".
///
/// **Days before today that are not finished,** never played or started and
/// left below the streak's rank, the calendar's "Still on the tree" and
/// "Started". When every past day is finished it draws from all of them, so
/// the button always goes somewhere once there is a past at all. Never today,
/// never a day to come, and nil before the first board has a yesterday.
///
/// "Finished" is the calendar's own word, from `dayMark`, so the two cannot
/// disagree about which days are done.
///
/// **An ended day is done, whatever it reached,** and the fallback over every
/// past day leaves it out too: it takes no finds, so there's nothing to play
/// (seeing what you missed, decided 10 December 2026). With every past day
/// ended, nil, as with no past day.
public func randomPastDay<Generator: RandomNumberGenerator>(
    firstPlayableDayIndex first: Int,
    todayIndex today: Int,
    outcomes: [Int: DayOutcome],
    ended: Set<Int>,
    using generator: inout Generator
) -> Int? {
    guard today > first else { return nil }
    let past = Array(first..<today).filter { !ended.contains($0) }
    let unfinished = past.filter { day in
        switch dayMark(for: day, outcome: outcomes[day], todayIndex: today) {
        case .noRecord, .incomplete: true
        case .notYet, .cleared, .basket: false
        }
    }
    return (unfinished.isEmpty ? past : unfinished).randomElement(using: &generator)
}
