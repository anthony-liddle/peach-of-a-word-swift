import XCTest

/// The review row at the foot of Settings: its words, its place under
/// Transfer from the website, and the address a tap opens.
///
/// **The tap is held, not followed.** A simulator has no App Store, so the
/// address would open in Safari and leave Safari in front of the shard's next
/// test. Under `-holdLinks 1`, Settings keeps the address a row opens and
/// shows it as `DebugHeldLink`. That the address opens the write-a-review
/// sheet is a phone check, in the Submission Kit: only a real iPhone's App
/// Store does that.
///
/// Its hint, "Opens the App Store", isn't in the tree XCUITest reads;
/// `LeaveAReviewTests` holds Settings to giving it. Whether it reads whole at
/// AX5 is `WholeTextAtTheLargestSize`'s.
final class LeaveAReview: XCTestCase {
    static let link = "https://apps.apple.com/app/id6799815181?action=write-review"

    func testTheLastRowOfSettingsOpensTheReviewPageOnlyWhenTapped() {
        let app = XCUIApplication()
        app.launchArguments = ["-showTitle", "1", "-resetProgress", "1", "-openSettings", "1",
                               "-holdLinks", "1",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryL"]
        app.launch()

        let row = app.buttons["SettingsReview"]
        XCTAssertTrue(row.waitForExistence(timeout: 30), "Settings has no review row")
        // Its words are its whole name, for VoiceOver and for Voice Control.
        XCTAssertEqual(row.label, "Love the game? Leave a review")

        // Under Transfer from the website, and below everything else Settings
        // shows: every control and text it names `Settings...`.
        let paste = app.buttons["SettingsPasteDays"]
        XCTAssertTrue(paste.exists, "no Paste under Transfer from the website")
        XCTAssertGreaterThanOrEqual(row.frame.minY, paste.frame.maxY, "the row isn't under Paste")
        let others = app.descendants(matching: .any)
            .matching(NSPredicate(format: "identifier BEGINSWITH 'Settings' AND identifier != 'SettingsReview'"))
            .allElementsBoundByIndex
        XCTAssertGreaterThan(others.count, 5, "found too few of Settings' controls to compare")
        for other in others {
            XCTAssertLessThan(other.frame.minY, row.frame.minY, "\(other.identifier) is below the review row")
        }

        // Scrolled to the end, it sits above Close, clear of it, so the tap
        // can't land on Close instead.
        let close = app.buttons["SheetClose"]
        for _ in 0..<6 where !(row.isHittable && row.frame.maxY <= close.frame.minY) {
            app.swipeUp()
        }
        XCTAssertTrue(row.isHittable, "the review row can't be reached")
        XCTAssertLessThanOrEqual(row.frame.maxY, close.frame.minY, "the review row is under Close")

        // Nothing is opened until it's tapped, and then only the review page.
        let held = app.staticTexts["DebugHeldLink"]
        XCTAssertFalse(held.exists, "a link was opened before the row was tapped")
        row.tap()
        XCTAssertTrue(held.waitForExistence(timeout: 5), "the review row opened nothing")
        XCTAssertEqual(held.label, Self.link)
        XCTAssertEqual(app.state, .runningForeground)
    }
}
