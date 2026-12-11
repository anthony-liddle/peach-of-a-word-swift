import XCTest

/// Past days' cells and the title's week print each day's number in a type
/// fixed to the cell, which doesn't grow with the text setting. At the
/// accessibility sizes a long press on one shows its date large, in the Large
/// Content Viewer, in the words VoiceOver says it in (vault, `reports/2026-11-25
/// Accessibility Labels.md`, fix 11).
///
/// What the viewer would show is asked of the app (`AccessibilityWalk`), since
/// XCUITest can't see it. That it appears under a finger is a phone check, in
/// 1.5's Submission Kit. On 24 October's board, every launch, so October's
/// grid has days played, today, and days not yet come.
final class LargeContentOnTheDays: XCTestCase {
    private func launch(_ extra: [String]) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1", "-howToPlaySeen", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth,
            "-exposeAccessibilityWalk", "1",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityL",
        ] + extra
        app.launch()
        return app
    }

    /// Every cell named by `identifiers` that's on the screen, where a finger
    /// can press it, shows a title large, and the title is its date: the start
    /// of what VoiceOver says of it, in `date`'s shape.
    private func checkEachDay(_ app: XCUIApplication, identifiers: [String], date: String, on screen: String) {
        let window = app.windows.firstMatch.frame
        let labels = identifiers.flatMap { identifier in
            app.descendants(matching: .any).matching(identifier: identifier).allElementsBoundByIndex
                .filter { window.contains($0.frame) }
                .map { $0.label }
        }
        XCTAssertGreaterThan(labels.count, 6, "\(screen): too few days to check")
        let walk = AccessibilityWalk.read(app)
        let shape = try! NSRegularExpression(pattern: "^\(date)$")
        for label in labels {
            guard let title = walk.shown.first(where: { $0.label == label })?.title else {
                XCTFail("\(screen): a long press on \"\(label)\" shows nothing large")
                continue
            }
            let range = NSRange(title.startIndex..., in: title)
            XCTAssertTrue(shape.firstMatch(in: title, range: range) != nil && label.hasPrefix(title),
                          "\(screen): \"\(label)\" shows \"\(title)\", not its date")
        }
    }

    func testEachDayInPastDaysShowsItsDate() {
        let app = launch(["-openArchive", "1"])
        XCTAssertTrue(app.descendants(matching: .any)["ArchiveTodayCell"].waitForExistence(timeout: 60),
                      "Past days didn't open")
        checkEachDay(app, identifiers: ["ArchiveDayCell", "ArchiveTodayCell"],
                     date: "[A-Z][a-z]+ [0-9]{1,2}", on: "Past days")
    }

    func testEachDayInTheTitlesWeekShowsItsDate() {
        let app = launch(["-showTitle", "1"])
        XCTAssertTrue(app.buttons["WeekToday"].waitForExistence(timeout: 60), "no week on the title")
        checkEachDay(app, identifiers: ["WeekDay", "WeekToday"],
                     date: "[A-Z][a-z]+day, [A-Z][a-z]+ [0-9]{1,2}", on: "the title's week")
    }
}
