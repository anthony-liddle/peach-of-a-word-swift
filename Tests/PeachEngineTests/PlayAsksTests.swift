import Foundation
import Testing
@testable import PeachEngine

/// Whether Play asks first, before it shows today's letters (Antoine, 27
/// December 2026): with today's run offered and a Peach rush streak riding
/// on it, since the letters end the run and the streak with it. Never with a
/// run waiting, where End's question asks, as before.
@Suite("play asks first")
struct PlayAsksTests {
    static let run = RunRecord(day: 330, words: ["sea"], points: 1, peachFound: false,
                               endedEarly: false, secondsLeft: 0, length: 90)

    @Test("the run offered with a streak: play asks")
    func offeredWithAStreak() {
        #expect(playAsksFirst(offer: .fresh, streak: 1))
        #expect(playAsksFirst(offer: .fresh, streak: 12))
    }

    @Test("the run offered with no streak: play doesn't ask")
    func offeredWithNoStreak() {
        #expect(!playAsksFirst(offer: .fresh, streak: 0))
    }

    @Test("a run waiting: not this question, streak or not, since end's asks there")
    func waiting() {
        #expect(!playAsksFirst(offer: .paused(remaining: 48), streak: 0))
        #expect(!playAsksFirst(offer: .paused(remaining: 48), streak: 3))
    }

    @Test("today's run played: play doesn't ask")
    func played() {
        #expect(!playAsksFirst(offer: .played(Self.run), streak: 3))
    }

    @Test("no run offered, as after a find in the basket: play doesn't ask")
    func noneOffered() {
        #expect(!playAsksFirst(offer: .none, streak: 3))
    }
}
