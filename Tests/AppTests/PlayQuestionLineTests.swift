import Testing

/// Play's question's line, Antoine's of 27 December 2026. The UI tests read it
/// off the alert, whose label drops the word joiner, so the joiner is held
/// here, where the line is built.
@Suite("play's question's line")
struct PlayQuestionLineTests {
    @Test(arguments: [1, 2, 5, 12])
    func readsAsAntoineWroteIt(days: Int) {
        #expect(Vocabulary.skipRunQuestionMessage(days).replacingOccurrences(of: "\u{2060}", with: "")
                == "Play ends today's run and your \(days)-day streak.")
    }

    /// At the default size on the SE the line broke "2-" over "day streak."
    /// A word joiner after the hyphen keeps the count with its day.
    @Test(arguments: [1, 2, 5, 12])
    func keepsTheCountWithItsDay(days: Int) {
        #expect(Vocabulary.skipRunQuestionMessage(days).contains("\(days)-\u{2060}day"))
    }
}
