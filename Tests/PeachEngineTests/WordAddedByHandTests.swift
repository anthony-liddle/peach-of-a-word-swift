import Foundation
import Testing
@testable import PeachEngine

/// masc, added by hand at orchard v1.11.4 with a card written for the game,
/// asserted against the lists and the corpus this app ships.
///
/// Like `spork`, `yeet` and `fae`, it enters `enable.txt` and no other list:
/// not the common pool, so it is never in a basket, and neither of the two
/// beyond lists, so a board grades it Uncommon. The website took the same
/// release in its #226.
///
/// The rack here is made up. The boards that can spell it are found at run
/// time and never named, in a message or anywhere else.
@Suite("a word added by hand")
struct WordAddedByHandTests {

    /// The shipped lists, read once, the way the app holds them.
    struct Lists {
        let dictionary: ListDictionary
        let common: ListWordSource
        let beyond70: ListWordSource
        let beyond95: ListWordSource

        init() throws {
            dictionary = ListDictionary(
                try readWordList("enable.txt") + readWordList("scowl95-additions.txt"))
            common = ListWordSource(try readWordList("common-pool.txt"))
            beyond70 = ListWordSource(try readWordList("beyond-size-70.txt"))
            beyond95 = ListWordSource(try readWordList("beyond-size-95.txt"))
        }

        /// A puzzle built from them, the way the app builds one.
        func puzzle(for rack: String) -> Puzzle {
            createPuzzle(sourceWord: rack, dictionary: dictionary, commonPool: common,
                         beyond70Pool: beyond70, beyond95Pool: beyond95)
        }
    }

    @Test("masc is a word, graded Uncommon")
    func aWordGradedUncommon() throws {
        let puzzle = try Lists().puzzle(for: "mascprwt")
        if case .valid = validateGuess("masc", puzzle: puzzle, found: []) {
        } else {
            Issue.record("masc should be a word")
        }
        #expect(classifyWord("masc", in: puzzle) == .uncommon)
    }

    @Test("masc is in enable.txt and in no other list")
    func inEnableOnly() throws {
        #expect(try readWordList("enable.txt").contains("masc"))
        for name in ["scowl95-additions.txt", "common-pool.txt",
                     "beyond-size-70.txt", "beyond-size-95.txt"] {
            #expect(!(try readWordList(name).contains("masc")), "masc in \(name)")
        }
    }

    /// Every calendar board whose letters can spell masc, built from the
    /// shipped lists: each accepts it, grades it Uncommon, and keeps it out of
    /// the basket, so its basket and its par are what they were.
    ///
    /// **Counts only, never a board.** A failure here says how many boards
    /// failed, not which: a board is a day, and a day still to come has no
    /// place in a public log. The checks are worked out before `#expect` so it
    /// has nothing of a board's to print.
    @Test("on every board that can spell masc, it counts and stays out of the basket")
    func noBasketMoves() throws {
        struct CalendarFile: Codable { let words: [String] }
        let url = dataDirectory.appendingPathComponent("daily-calendar.json")
        let crowns = try JSONDecoder()
            .decode(CalendarFile.self, from: try Data(contentsOf: url)).words
        let lists = try Lists()
        var boards = 0
        var wrong = 0
        for crown in Set(crowns) where Self.canSpell("masc", from: crown) {
            boards += 1
            let puzzle = lists.puzzle(for: crown)
            let right = puzzle.validationWords.contains("masc")
                && !puzzle.commonWords.contains("masc")
                && classifyWord("masc", in: puzzle) == .uncommon
            if !right { wrong += 1 }
        }
        let anyBoard = boards > 0
        #expect(anyBoard, "no calendar board can spell masc, so this checked nothing")
        #expect(wrong == 0, "\(wrong) of \(boards) boards that can spell masc took it wrong")
    }

    @Test("its card shows the definition written for it, and says so")
    func itsCard() {
        #expect(readDefinitions()["masc"]
                == "adjective. Abbreviation of “masculine,” as used to describe a person’s gender identity or presentation.")
        let provenance = GlossProvenance(projectWords: readGlossProvenance())
        #expect(provenance.credit(for: "masc", includingEtymology: false)
                == "Written for this game.")
    }

    /// Whether `word`'s letters are all in `rack`, each as often.
    static func canSpell(_ word: String, from rack: String) -> Bool {
        var left = Array(rack)
        for letter in word {
            guard let at = left.firstIndex(of: letter) else { return false }
            left.remove(at: at)
        }
        return true
    }
}
