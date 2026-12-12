import Foundation
import Testing
@testable import PeachEngine

/// What the shipped gloss corpus actually contains.
///
/// **Every assertion here is a presence check and the names say so.** A row
/// exists, or it does not. Whether the row says something useful is not
/// checkable from here and is not claimed: 80 glosses of 3,444 were read by
/// hand, three classes of defect turned up, and one of those was found only
/// because `one` and `ten` happened to be in the sample. `meal` reads "Correct
/// quotes." and passes every test in this file, correctly, because it has a
/// row. Naming these `hasARow` rather than `hasADefinition` is the whole
/// discipline: the day someone quotes one of these tests as evidence of
/// content, the name should stop them.
///
/// Enabled by the corpus's presence, matching `ShippedSourceEntriesTests`, so a
/// checkout without `Data/definitions.tsv` skips rather than fails.
@Suite(
    "the shipped definition corpus",
    .enabled(
        if: !readDefinitions().isEmpty,
        "Data/\(definitionsFileName) is not committed"
    )
)
struct ShippedDefinitionsTests {
    private struct CalendarFile: Codable { let words: [String] }

    private func calendarWords() throws -> [String] {
        let url = dataDirectory.appendingPathComponent("daily-calendar.json")
        return try JSONDecoder()
            .decode(CalendarFile.self, from: try Data(contentsOf: url))
            .words
    }

    /// **A row count, not a coverage figure**, and it exists because three
    /// different numbers for this one file are in circulation. orchard's own
    /// `data-raw/definitions.tsv` has 24,877 rows; the web's `meta.json`
    /// records `definitionsCovered`, which counts distinct words carrying a
    /// gloss in some shipped WEB BUNDLE and is therefore boundary-filtered and
    /// rack-filtered in ways this file is not (this app's copy stopped carrying
    /// it on 2026-09-26, since nothing here read it); the published corpus at orchard
    /// v1.6.0 has 24,895 rows, because `pack:release` merges the 18 curated
    /// glosses that are additions over the generated corpus.
    ///
    /// It moved 24,892 to 24,895 at v1.6.0: `spork`, `yeet` and `fae` gained
    /// rows. `sel` did NOT change the count, because her curated row for it was
    /// an override of a generated row rather than an addition, and her denial
    /// of the word withdrew only the override.
    ///
    /// Pinned here so the corpus itself is the thing counted. If a future
    /// release moves it, this fails and the number gets looked at rather than
    /// inherited.
    ///
    /// **24,895 to 24,896 at v1.7.0, by `tulpa` and nothing else.** It was
    /// promoted as an addition, so like `spork`, `yeet` and `fae` before it, it
    /// is a row the generated corpus did not have. The 38 glosses rewritten in
    /// the same release changed text and not membership, so they move no count
    /// here at all.
    ///
    /// **24,896 to 24,573 at v1.9.0, by the 323 rows for words this app
    /// refuses.** 68 were slurs on orchard's deny list and 255 were sweep
    /// denials. None could be shown, since a refused word is never found, but
    /// the file is bundled whole. No accepted word lost or changed its gloss.
    ///
    /// **Unmoved at v1.9.1, measured rather than assumed.** `thousand`'s row
    /// was rewritten to the numeral its reveal carries, by a curated row that
    /// overrides a generated one, as `sel`'s did, so the count stays put.
    ///
    /// **24,573 to 24,568 at v1.11.2, by the five rows of the hate words it
    /// denied:** `heil`, `heiled`, `heils`, `nazi` and `nazis`. No other gloss
    /// moved.
    ///
    /// **Unmoved at v1.11.3**, which denied words that had no gloss.
    ///
    /// **24,568 to 24,569 at v1.11.4, by `masc` and nothing else**, added by
    /// hand with a card written for it, as `tulpa` was.
    @Test("has the row count orchard v1.11.4 publishes")
    func rowCount() {
        #expect(readDefinitions().count == 24_569)
    }

    /// Every crown has a gloss row.
    ///
    /// Cheap: 626 dictionary lookups against a table already parsed. The set
    /// words behind them are not checked here, because that needs a
    /// `createPuzzle` per rack and 626 of those run for about 47 seconds in
    /// Release and minutes in Debug, against a suite that currently finishes in
    /// under four. That sweep was run once, off to the side, and is reported in
    /// the pull request: 21,988 of 21,988 set-word slots have a row, on all 626
    /// racks, with no distinct set word missing. `oneRacksSetWordsAllHaveARow`
    /// below keeps a single rack of it permanently.
    @Test("every crown the calendar can deal has a row")
    func everyCrownHasARow() throws {
        let definitions = readDefinitions()
        let missing = try calendarWords().filter { definitions[$0] == nil }
        #expect(missing.isEmpty, "no row for \(missing.sorted().prefix(10))")
    }

    /// One real rack, built from the shipped lists, every set word checked.
    ///
    /// One rather than 626, because this is the invariant and the sweep is the
    /// measurement. A single `createPuzzle` is the price of catching a corpus
    /// that stops covering set words at all, which is the regression that would
    /// matter; catching it on rack 1 of 626 is enough to know.
    ///
    /// `serenade` rather than today's rack, deliberately: a test keyed on the
    /// date passes on roughly one day in however many and fails on the rest,
    /// which this repository has already shipped once. See `LayoutBudget`.
    @Test("every set word on one real rack has a row")
    func oneRacksSetWordsAllHaveARow() throws {
        let data = dataDirectory
        let enable = try readWordList("enable.txt", in: data)
        let additions = try readWordList("scowl95-additions.txt", in: data)
        let puzzle = createPuzzle(
            sourceWord: "serenade",
            dictionary: ListDictionary(enable + additions),
            commonPool: ListWordSource(try readWordList("common-pool.txt", in: data)),
            beyond70Pool: ListWordSource(try readWordList("beyond-size-70.txt", in: data)),
            beyond95Pool: ListWordSource(try readWordList("beyond-size-95.txt", in: data))
        )
        let definitions = readDefinitions()
        let missing = puzzle.commonWords.filter { definitions[$0] == nil }
        #expect(missing.isEmpty, "no row for \(missing.sorted().prefix(10))")
        // Guards the guard: a puzzle that built nothing would pass the line
        // above by having nothing to check.
        #expect(puzzle.commonWords.count > 20)
    }

    /// The three known corpus defects, pinned as present rather than patched.
    ///
    /// **This test asserts that the bugs are still there, which is the point.**
    /// They belong to orchard and are deliberately unbundled from the
    /// sense-ranking work, so the app must not work around them: a regex that
    /// closed the 92 spaced hyphens would also rewrite any gloss where a spaced
    /// hyphen is correct, and it would hide the class from the queue that has
    /// to fix it.
    ///
    /// Pinning them means the day a corpus release fixes one, this fails, and
    /// the failure is the notification. Delete the line, do not loosen it.
    /// **Two of the four figures came over slightly wrong and are corrected
    /// against the file rather than transcribed.** The spaced-hyphen class was
    /// described as 92 glosses; at orchard v1.5.0 it is 96. `meal` was
    /// described as reading "Correct quotes."; it reads "noun. Correct quotes",
    /// with the part-of-speech prefix every gloss carries and no full stop.
    /// Neither changes what the defects are, and both are pinned here as
    /// measured so the next person counts rather than inherits.
    ///
    /// **Unmoved at v1.6.0, and that was measured rather than assumed.** All
    /// four texts and the count of 96 are identical against the v1.6.0 corpus.
    /// That release added three glosses and withdrew one curated override, and
    /// none of the four carries a spaced hyphen, so the class is untouched.
    /// Only `rowCount` above moved.
    ///
    /// **96 to 95 at v1.7.0, and this is the pin working rather than a number
    /// to bump.** One spaced hyphen left the corpus because the gloss carrying
    /// it stopped existing: `gaen` read
    /// "verb Past participle of gae (to go - Scots). Gone." and was rewritten to
    /// "verb. Scots past participle of gae: gone." It was one of the 38 rewritten
    /// to strip other dictionaries' apparatus, and the spaced hyphen went with
    /// the apparatus.
    ///
    /// So the class shrank by an edit that was not aiming at it, which is
    /// exactly the event this pin exists to surface. The four named defects are
    /// untouched: none of `gin`, `ship`, `sector` or `meal` is among the 38, so
    /// their text comes from the generated corpus, which did not move.
    ///
    /// **`sector` left at v1.10.0, by a fix aimed at it.** Orchard's extractor
    /// now strips Wiktionary's notes to its editors from every card, so its
    /// "(Can we add an example for this sense?)" is gone, with fifteen others.
    /// It is pinned the other way now. The other three are untouched.
    @Test("the known corpus defects are present and unpatched")
    func knownDefectsAreStillHere() {
        let definitions = readDefinitions()
        #expect(definitions["gin"]?.contains("non - aged") == true)
        #expect(definitions["ship"]?.contains("water - borne") == true)
        #expect(definitions["sector"] == "noun. A section.")
        #expect(definitions["meal"] == "noun. Correct quotes")

        let spacedHyphens = definitions.values.filter { $0.contains(" - ") }.count
        #expect(spacedHyphens == 95)
    }
}
