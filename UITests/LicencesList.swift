import XCTest

/// Licences is a list, and each entry opens its text.
///
/// It was one long page until 22 October 2026. The list's four rows must sit
/// on one screen at L, which on an iPhone SE, the smallest window, is the real
/// question; on a larger phone it holds trivially. Each row opens a page that
/// starts with its own text. That each page shows its text whole is the
/// engine's to check, `PlayerLicencesTests`, against the files themselves.
final class LicencesList: XCTestCase {
    /// Each entry, by its identifier, a line from its page's first text, and
    /// for the typefaces a line from its second.
    private let entries: [(id: String, lines: [String])] = [
        ("soundscape", ["MIT License"]),
        ("word-lists", ["ENABLE (Enhanced North American Benchmark LExicon) is in the public domain."]),
        ("wiktionary", ["A few definitions were written for this game"]),
        ("typefaces", ["Copyright 2016 The Fredoka Project Authors",
                       "Copyright 2014 The Nunito Project Authors"]),
    ]

    private func licences() -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-openSettings", "1", "-openLicences", "1",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()
        return app
    }

    /// The text that starts with `line`.
    private func text(_ app: XCUIApplication, _ line: String) -> XCUIElement {
        app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", line)).firstMatch
    }

    private func pageHas(_ app: XCUIApplication, _ line: String) -> Bool {
        text(app, line).waitForExistence(timeout: 10)
    }

    /// Opens an entry's page from its row, and says whether `shown` came.
    ///
    /// **Once more if the page doesn't come, and on the record when it
    /// doesn't.** Twice a tap on Soundscape's row opened nothing: in a local
    /// run on 12 December 2026, and on 13 December on CI's shard 3, in #179's
    /// run, whose result bundle shows the row still on the list, whole and in
    /// reach, after the wait. Each rerun passed: iOS never acted on the tap.
    /// Every row here is the same link, so each gets the second tap. A row
    /// that never opens its page still fails, after the second. See
    /// `SecondTap`.
    private func open(_ app: XCUIApplication, _ id: String, showing shown: XCUIElement) -> Bool {
        let row = app.buttons["Licence-\(id)"]
        row.tap()
        if shown.waitForExistence(timeout: 10) { return true }
        // Only a row still there and in reach was left untapped.
        guard row.exists, row.isHittable else { return shown.exists }
        SecondTap.record("Licences' \(id) row opened nothing, so it was tapped again")
        row.tap()
        return shown.waitForExistence(timeout: 10)
    }

    func testTheListFitsOneScreenAndEachEntryOpensItsText() {
        let app = licences()
        for entry in entries {
            let row = app.buttons["Licence-\(entry.id)"]
            XCTAssertTrue(row.waitForExistence(timeout: 30), "no \(entry.id) on the list")
            XCTAssertTrue(row.isHittable, "\(entry.id) is not on the list's first screen")
        }
        for entry in entries {
            let first = entry.lines[0]
            XCTAssertTrue(open(app, entry.id, showing: text(app, first)),
                          "\(entry.id)'s page does not show \"\(first)\"")
            for line in entry.lines.dropFirst() {
                XCTAssertTrue(pageHas(app, line), "\(entry.id)'s page does not show \"\(line)\"")
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertTrue(app.buttons["Licence-\(entry.id)"].waitForExistence(timeout: 10),
                          "\(entry.id)'s page did not go back to the list")
        }
    }

    /// Soundscape's page leads on to the notices of the code it adapts.
    func testSoundscapesPageLeadsToTheNotices() {
        let app = licences()
        XCTAssertTrue(app.buttons["Licence-soundscape"].waitForExistence(timeout: 30))
        let notices = app.buttons["Licence-soundscape-notices"]
        XCTAssertTrue(open(app, "soundscape", showing: notices), "Soundscape's page has no way to the notices")
        var swipes = 0
        while !notices.isHittable && swipes < 10 { app.swipeUp(); swipes += 1 }
        XCTAssertTrue(open(app, "soundscape-notices", showing: text(app, "Soundscape is MIT licensed: see LICENSE.")),
                      "the notices' page does not show them")
    }
}
