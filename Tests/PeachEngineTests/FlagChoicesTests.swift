import Testing
@testable import PeachEngine

/// The choices a flagged card's line reopens (Antoine, 14 December): a reason
/// this phone has flagged stays in its place, ticked and not to be picked
/// again, so the list doesn't seem to have lost one, and the rest are what
/// `flagGroups` offers, so a word still gets one grade flag from each phone.
@Suite("the choices, reopened")
struct FlagChoicesTests {
    static func shown(_ groups: [FlagChoiceGroup]) -> [[FlagReason]] {
        groups.map { $0.choices.map(\.reason) }
    }

    static func ticked(_ groups: [FlagChoiceGroup]) -> Set<FlagReason> {
        Set(groups.flatMap(\.choices).filter(\.flagged).map(\.reason))
    }

    @Test(arguments: [Rung.set, .uncommon, .rare, .mythic])
    func areThePickersGroupsWithNothingFlagged(grade: Rung) {
        let choices = flagChoices(card: .definition, grade: grade, flagged: [])
        let groups = flagGroups(card: .definition, grade: grade, flagged: [])
        #expect(choices.map(\.kind) == groups.map(\.kind))
        #expect(Self.shown(choices) == groups.map(\.reasons))
        #expect(Self.ticked(choices).isEmpty)
    }

    @Test func keepsAFlaggedReasonTickedInItsPlace() {
        let choices = flagChoices(card: .definition, grade: .set, flagged: [.notAWord])
        #expect(choices.map(\.kind) == [.takeItOut, .fixItsCard, .itsGrade])
        #expect(Self.shown(choices) == [[.notAWord, .offensive], [.definition], [.rarer]])
        #expect(Self.ticked(choices) == [.notAWord])
    }

    /// The bug in the discovery's prototype: a Rare word flagged rarer was
    /// offered "more common" too, two grade flags from one phone.
    @Test(arguments: [FlagReason.rarer, .moreCommon])
    func offersNoOtherGradeOnceOneIsFlagged(flaggedGrade: FlagReason) {
        let choices = flagChoices(card: .definition, grade: .rare, flagged: [flaggedGrade])
        #expect(choices.last?.kind == .itsGrade)
        #expect(choices.last?.choices == [FlagChoice(reason: flaggedGrade, flagged: true)])
    }

    @Test func ticksEveryReasonOnceAllAreUsed() {
        let used: Set<FlagReason> = [.notAWord, .offensive, .definition, .rarer]
        let choices = flagChoices(card: .definition, grade: .set, flagged: used)
        #expect(Self.shown(choices) == [[.notAWord, .offensive], [.definition], [.rarer]])
        #expect(Self.ticked(choices) == used)
        #expect(flagGroups(card: .definition, grade: .set, flagged: used).isEmpty)
    }

    @Test func givesThePeachNoGradeTickedOrNot() {
        let choices = flagChoices(card: .peach, grade: nil, flagged: [.offensive])
        #expect(Self.shown(choices) == [[.offensive], [.definition]])
        #expect(Self.ticked(choices) == [.offensive])
    }
}
