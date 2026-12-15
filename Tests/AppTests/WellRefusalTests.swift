import Testing

/// The well's refusal of a word the list doesn't have: it names the word, on
/// the board and in Peach rush alike, shown and said the same (Antoine, 14
/// December). It said "Not in the word list." until then.
@Suite("the well's refusal")
struct WellRefusalTests {
    @Test func namesTheWordItRefused() {
        #expect(Vocabulary.notInList("yartiler") == "yartiler: not in the word list.")
        #expect(Vocabulary.notInList("ytr") == "ytr: not in the word list.")
    }
}
