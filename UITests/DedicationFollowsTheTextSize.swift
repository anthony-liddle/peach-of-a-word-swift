import XCTest

/// "for Bea" comes back down with the rest of the text.
///
/// Antoine's phone check, 12 December 2026: after the text size went from the
/// largest back to normal, every word on the board went back except the
/// dedication, which stayed at its largest until the app was quit. The slanted
/// faces are sized by hand (`CuteFont.bodyOblique`), and the size was read from
/// UIKit when the view was drawn, which the colophon isn't again when the text
/// size drops. In the simulator, with the setting changed while the board was
/// up: from AX5 down to L, "The basket" went from 126 points tall to 24 and
/// the dedication stayed at 56.
///
/// **A stand-in for the phone's setting.** A test can't change the phone's text
/// size while the app runs. `-textSizeDrop 1` (Debug builds only) turns
/// SwiftUI's text size down to Large when the app comes back from the Home
/// Screen, and leaves UIKit's at AX5, where the launch put it. So what this
/// holds is that the slanted face takes SwiftUI's text size, as the upright
/// text does: a face sized from UIKit's stays at AX5 here, whether or not its
/// view is drawn again. The real trigger, the setting changed with `simctl ui
/// content_size` while the board was up, was checked by hand before and after
/// the fix (#176). "The basket" is read to know the drop happened. Each height
/// is read once it has settled, since a read taken while the text changes size
/// catches it between the two. On 24 October's board, every launch.
final class DedicationFollowsTheTextSize: XCTestCase {
    func testTheDedicationComesBackDownWithTheText() {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1", "-howToPlaySeen", "1",
            "-dayOffset", MarkInTheWell.octoberTwentyFourth, "-seedBoard", "24", "-reduceMotion", "1",
            "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryAccessibilityXXXL",
            "-textSizeDrop", "1",
        ]
        app.launch()
        let basket = app.staticTexts["The basket"]
        let colophon = app.staticTexts["Colophon"]
        XCTAssertTrue(basket.waitForExistence(timeout: 60), "no board")
        XCTAssertTrue(colophon.waitForExistence(timeout: 10), "no dedication")
        let large = (basket: settledHeight(basket), colophon: settledHeight(colophon))

        XCUIDevice.shared.press(.home)
        Thread.sleep(forTimeInterval: 2)
        app.activate()

        // The upright text shrinking is how the test knows the size dropped.
        let end = Date().addingTimeInterval(15)
        var small = settledHeight(basket)
        while small > large.basket / 2, Date() < end { small = settledHeight(basket) }
        XCTAssertLessThan(small, large.basket / 2,
                          "the text size never dropped: \"The basket\" is still \(small) tall")
        let dedication = settledHeight(colophon)
        XCTAssertLessThan(dedication, large.colophon * 0.6,
                          "the dedication stayed \(dedication) tall after the text came down "
                          + "(it was \(large.colophon), and \"The basket\" went from \(large.basket) "
                          + "to \(small))")
    }

    /// An element's height once two reads half a second apart agree.
    private func settledHeight(_ element: XCUIElement, timeout: TimeInterval = 10) -> CGFloat {
        var last = element.frame.height
        let end = Date().addingTimeInterval(timeout)
        while Date() < end {
            usleep(500_000)
            let now = element.frame.height
            if abs(now - last) < 0.5 { return now }
            last = now
        }
        return last
    }
}
