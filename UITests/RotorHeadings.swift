import XCTest

/// The headings VoiceOver's rotor lists, so a swipe by headings goes straight
/// to what each screen is about: the board's rank, each card's word, the crown
/// card's headline as the other cards' words (Antoine, 11 December 2026), Past
/// days' title above its month, and How the words work's title (vault,
/// `reports/2026-11-25 Accessibility Labels.md`, fix 15).
///
/// XCUITest's tree has no heading trait, so the headings are read from the app
/// (`AccessibilityWalk`), walked as VoiceOver walks it. On 24 October's board,
/// every launch. The words checked are a past day's, which the tests already
/// name elsewhere.
final class RotorHeadings: XCTestCase {
    private static let ranks = ["First Sprout", "Little Bud", "Blossom", "Ripening", "Sweet",
                                "Perfectly Peachy", "Peachy Keen Supreme"]

    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1", "-howToPlaySeen", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-exposeAccessibilityWalk", "1",
        ] + extra
        app.launch()
        return app
    }

    /// The rank's name, once. The meter holds a hidden copy of every name for
    /// its room, and none of those may be heard.
    func testTheBoardsRankIsAHeading() {
        let app = launch(["-seedBoard", "24"])
        XCTAssertTrue(app.staticTexts["MeterPoints"].waitForExistence(timeout: 60), "no board")
        let headings = AccessibilityWalk.read(app).headings
        let ranks = headings.filter { Self.ranks.contains($0) }
        XCTAssertEqual(ranks.count, 1, "the board's headings are \(headings), with \(ranks.count) ranks")
    }

    func testEachCardsWordIsAHeading() {
        let definition = launch(["-seedBoard", "24", "-definitionCard", "tel"])
        XCTAssertTrue(definition.buttons["Back to the basket"].waitForExistence(timeout: 60), "no definition card")
        let defined = AccessibilityWalk.read(definition).headings
        XCTAssertTrue(defined.contains("tel"), "the definition card's headings are \(defined)")
        definition.terminate()

        let peach = launch(["-revealCard", "withdraw"])
        XCTAssertTrue(peach.staticTexts["RevealWord"].waitForExistence(timeout: 60), "no peach card")
        let revealed = AccessibilityWalk.read(peach).headings
        XCTAssertTrue(revealed.contains(peach.staticTexts["RevealWord"].label),
                      "the peach card's headings are \(revealed)")
    }

    /// The crown's name, first on its card. The meter names the crown too, but
    /// the card covers the board, so the meter's isn't heard under it.
    func testTheCrownCardsHeadlineIsAHeading() {
        let app = launch(["-seedBoard", "almost", "-exposeFindNext", "1", "-reduceMotion", "1"])
        let fill = app.buttons["DebugFillBasket"]
        XCTAssertTrue(fill.waitForExistence(timeout: 60), "no basket to fill")
        fill.tap()
        let headline = app.staticTexts["CompletionHeadline"]
        XCTAssertTrue(headline.waitForExistence(timeout: 10), "no crown card")
        let headings = AccessibilityWalk.read(app).headings
        XCTAssertEqual(headings.first, headline.label, "the crown card's headings are \(headings)")
    }

    /// Past days' title, then its month's, which was a heading already.
    func testPastDaysTitleIsAHeadingAboveItsMonth() {
        let app = launch(["-openArchive", "1"])
        XCTAssertTrue(app.descendants(matching: .any)["ArchiveTodayCell"].waitForExistence(timeout: 60),
                      "Past days didn't open")
        let headings = AccessibilityWalk.read(app).headings
        XCTAssertEqual(Array(headings.prefix(2)), ["Past days", "October 2026"], "Past days' headings are \(headings)")
    }

    func testHowTheWordsWorksTitleIsAHeading() {
        let app = launch(["-openSettings", "1", "-openExplainer", "1"])
        XCTAssertTrue(app.buttons["ExplainerClose"].waitForExistence(timeout: 60), "the explainer didn't open")
        let headings = AccessibilityWalk.read(app).headings
        XCTAssertEqual(headings.first, "How the words work", "How the words work's headings are \(headings)")
    }
}
