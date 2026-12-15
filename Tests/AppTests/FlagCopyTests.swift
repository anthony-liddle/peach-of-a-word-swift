import Testing
import PeachEngine

/// The flag's words, as the wording pass has them with Antoine's lines (21,
/// 22 and 23 November), and as the web's `src/flags/model.ts` says them.
///
/// The app has only the cute theme, so a basket word is "a basket word".
@Suite("the flag's words")
struct FlagCopyTests {
    @Test func namesTheCardsFlagWithAHintForVoiceOver() {
        #expect(FlagCopy.flagLabel == "Flag this word")
        #expect(FlagCopy.flagHint == "Report a problem with this word")
    }

    @Test func titlesThePickerWithTheWordAndNoQuestionMark() {
        #expect(FlagCopy.pickerTitle("zorp") == "Flag “zorp”")
    }

    @Test func headsEachGroup() {
        #expect(FlagCopy.heading(.takeItOut) == "Take it out")
        #expect(FlagCopy.heading(.fixItsCard) == "Fix its card")
        #expect(FlagCopy.heading(.itsGrade) == "Its grade")
    }

    @Test func saysEachChoiceAsTheWordingPassHasIt() {
        #expect(FlagCopy.choice(.notAWord, card: .definition, grade: .set) == "It's not a real word")
        #expect(FlagCopy.choice(.offensive, card: .peach, grade: nil) == "It's offensive")
        #expect(FlagCopy.choice(.definition, card: .definition, grade: .set) == "The definition is wrong")
        #expect(FlagCopy.choice(.definition, card: .noDefinition, grade: .set) == "It needs a definition")
        #expect(FlagCopy.choice(.definition, card: .peach, grade: nil) == "The definition or origin is wrong")
    }

    @Test func namesTheGradeAsTheGameShowsIt() {
        #expect(FlagCopy.choice(.rarer, card: .definition, grade: .set) == "It's rarer than a basket word")
        #expect(FlagCopy.choice(.rarer, card: .definition, grade: .uncommon) == "It's rarer than Uncommon")
        #expect(FlagCopy.choice(.rarer, card: .definition, grade: .rare) == "It's rarer than Rare")
        #expect(FlagCopy.choice(.moreCommon, card: .definition, grade: .uncommon) == "It's more common than Uncommon")
        #expect(FlagCopy.choice(.moreCommon, card: .definition, grade: .rare) == "It's more common than Rare")
        #expect(FlagCopy.choice(.moreCommon, card: .definition, grade: .mythic) == "It's more common than Mythic")
    }

    @Test func saysCancel() {
        #expect(FlagCopy.cancel == "Cancel")
    }

    @Test func hasAShortFormForEachReason() {
        #expect(FlagReason.allCases.map(FlagCopy.shortForm) == [
            "not a real word", "offensive", "its definition", "suggested", "rarer", "more common",
        ])
    }

    /// One line in the flag's place once flagged (Antoine, 14 December):
    /// what was flagged, "Waiting to send" only while it waits, and never
    /// "Sent", the usual case. It was "You flagged this: not a real word.
    /// Sent." over a way to Your flags, over the flag again.
    @Test func saysWhatWasFlaggedOnTheCardInOneLine() {
        #expect(FlagCopy.flaggedLine([.notAWord], waiting: false) == "Flagged: not a real word")
        #expect(FlagCopy.flaggedLine([.notAWord, .definition], waiting: false)
            == "Flagged: not a real word, its definition")
        #expect(FlagCopy.flaggedLine([.offensive, .rarer], waiting: true)
            == "Flagged: offensive, rarer. Waiting to send.")
        #expect(FlagCopy.yourFlags == "Your flags")
    }

    /// The line is one button: it reopens the choices while reasons are left,
    /// and opens Your flags once they're all used. Voice Control knows it as
    /// "Flagged", its first word, and as "Your flags" only once it opens them.
    @Test func namesAndHintsTheLineByWhatItOpens() {
        #expect(FlagCopy.flagged == "Flagged")
        #expect(FlagCopy.flaggedLine([.offensive], waiting: false).hasPrefix(FlagCopy.flagged))
        #expect(FlagCopy.flaggedHint(reasonsLeft: true) == "Opens the flag's choices")
        #expect(FlagCopy.flaggedHint(reasonsLeft: false) == "Opens Your flags")
    }

    /// A reason already flagged, ticked in the reopened choices: VoiceOver
    /// says so after its words.
    @Test func saysAReasonAlreadyFlagged() {
        #expect(FlagCopy.choiceFlagged("It's not a real word") == "It's not a real word, flagged")
    }

    /// "Flagged." alone once sent, as the card no longer says "Sent" (Antoine,
    /// 14 December), and the state only while it waits.
    @Test func saysFlaggedAndOnlyAWaitToVoiceOver() {
        #expect(FlagCopy.spoken(sent: true) == "Flagged.")
        #expect(FlagCopy.spoken(sent: false) == "Flagged. Waiting to send.")
    }

    /// Your flags, a row (Antoine, 14 December): the word over its reason,
    /// and "Waiting to send" only on a row that waits. No row says Sent.
    /// VoiceOver hears the row as one line, which Take back carries too.
    @Test func wordsYourFlags() {
        #expect(FlagReason.allCases.map(FlagCopy.reasonLine) == [
            "Not a real word", "Offensive", "Its definition", "Suggested", "Rarer", "More common",
        ])
        #expect(FlagCopy.waiting == "Waiting to send")
        #expect(FlagCopy.rowSpoken(word: "zorp", reason: .definition, waiting: false) == "zorp, its definition")
        #expect(FlagCopy.rowSpoken(word: "zorp", reason: .definition, waiting: true)
            == "zorp, its definition, waiting to send")
        #expect(FlagCopy.takeBack == "Take back")
        #expect(FlagCopy.listNote
            == "Flags send right away, or once you're back online. You can take one back for 60 days.")
        #expect(FlagCopy.full == "50 flags are waiting to send. They'll go once you're online.")
    }

    // MARK: The refused word

    @Test func wordsTheRefusedWordsFlagAndItsPopup() {
        #expect(FlagCopy.suggestLabel == "Suggest this word")
        #expect(FlagCopy.suggestQuestion("zorp") == "Suggest “zorp” for the dictionary?")
        #expect(FlagCopy.suggestCancel == "Cancel")
        #expect(FlagCopy.suggestSend == "Suggest")
    }

    /// What VoiceOver hears after "Not in the word list." on a board's first
    /// refusal that offers the flag, in Antoine's words (13 December). It
    /// names the control by its own name, so the two can't drift apart.
    @Test func tellsVoiceOverWhereTheRefusedWordsFlagIs() {
        #expect(FlagCopy.suggestHint == "Suggest this word comes right after this line.")
        #expect(FlagCopy.suggestHint.hasPrefix(FlagCopy.suggestLabel))
    }

    /// The well once a word is suggested names it, as its refusal did
    /// (Antoine, 14 December), with no tick and no "Sent", as a card's line
    /// once flagged: "Waiting to send" only while it waits, for every case a
    /// suggestion didn't go, offline or not (Antoine, 23 November).
    @Test func confirmsASuggestionNamingTheWord() {
        #expect(FlagCopy.suggestedLine("yartiler", sent: true) == "yartiler: suggested.")
        #expect(FlagCopy.suggestedLine("yartiler", sent: false) == "yartiler: suggested. Waiting to send.")
        #expect(!FlagCopy.suggestedLine("yartiler", sent: false).contains("online"))
    }

    @Test func neverNamesAnyoneInTheGamesOwnScreens() {
        let all = [
            FlagCopy.flagLabel, FlagCopy.flagHint, FlagCopy.pickerTitle("zorp"),
            FlagCopy.flaggedLine([.notAWord], waiting: true), FlagCopy.listNote, FlagCopy.full,
        ] + FlagReason.allCases.map { FlagCopy.choice($0, card: .definition, grade: .uncommon) }
        for line in all {
            #expect(!line.contains("Antoine"), "\(line)")
        }
    }
}
