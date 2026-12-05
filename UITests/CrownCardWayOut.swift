import XCTest

/// The crown card's way out: Keep playing is whole on screen as the card
/// opens, and a real tap on it closes the card.
///
/// On the iPhone SE the card opened at the sheet's medium height with Keep
/// playing at the foot of its scroll: at L 24 of its 50 points showed, at XL
/// 12, and on the phone a tap on that strip did nothing; at AX5 none of it.
/// The fix pins Keep playing and Share under the scroll, as the peach card's
/// way out is, and opens the card at the large height only.
///
/// Against the card before the fix, on the SE, this failed at all three
/// sizes on "whole on screen", and at AX5 on "nothing to tap" too. A tap in
/// the middle of the strip did close the card in the simulator at L and XL,
/// so it is the whole-on-screen check that holds those two.
///
/// **A real tap** is a point on the screen, the middle of the part of Keep
/// playing that shows, as a finger would find it. Not the element's own tap,
/// and not a coordinate taken from the element: XCUITest scrolls the card to
/// those first, which a finger can't.
final class CrownCardWayOut: XCTestCase {
    static let sizes: [(name: String, category: String)] = [
        ("L", "UICTContentSizeCategoryL"),
        ("XL", "UICTContentSizeCategoryXL"),
        ("AX5", "UICTContentSizeCategoryAccessibilityXXXL"),
    ]

    func testKeepPlayingIsWholeAndTakesARealTap() {
        for size in Self.sizes {
            let app = XCUIApplication()
            // The board is pinned so the card's numbers, and so its height,
            // are the same every day.
            app.launchArguments = [
                "-resetProgress", "1", "-howToPlaySeen", "1",
                "-dayOffset", MarkInTheWell.octoberTwentyFourth,
                "-seedBoard", "almost", "-exposeFindNext", "1", "-reduceMotion", "1",
                "-UIPreferredContentSizeCategoryName", size.category,
            ]
            app.launch()
            let fill = app.buttons["DebugFillBasket"]
            XCTAssertTrue(fill.waitForExistence(timeout: 60), "no basket to fill at \(size.name)")
            fill.tap()
            let headline = app.descendants(matching: .any)["CompletionHeadline"].firstMatch
            XCTAssertTrue(headline.waitForExistence(timeout: 10), "no crown card at \(size.name)")
            let keep = app.buttons.matching(NSPredicate(format: "label ==[c] %@", "Keep playing")).firstMatch
            XCTAssertTrue(keep.waitForExistence(timeout: 10), "the crown card has no Keep playing at \(size.name)")

            // Settled: the sheet rises even with Reduce Motion on, so the
            // frame is read until two reads half a second apart agree.
            var frame = keep.frame, last = CGRect.null, reads = 1
            while frame != last && reads < 20 {
                Thread.sleep(forTimeInterval: 0.5)
                last = frame
                frame = keep.frame
                reads += 1
            }
            let screen = app.windows.firstMatch.frame
            XCTAssertTrue(
                screen.contains(frame),
                String(format: "Keep playing isn't whole on screen at %@: %.1f to %.1f on a screen %.0f tall",
                       size.name, frame.minY, frame.maxY, screen.height))

            let shown = frame.intersection(screen)
            if shown.isNull || shown.height < 1 {
                XCTFail("none of Keep playing shows at \(size.name), so there's nothing to tap")
                app.terminate()
                continue
            }
            app.coordinate(withNormalizedOffset: .zero)
                .withOffset(CGVector(dx: shown.midX, dy: shown.midY))
                .tap()
            XCTAssertTrue(headline.waitForNonExistence(timeout: 5),
                          "a tap on Keep playing left the crown card up at \(size.name)")
            app.terminate()
        }
    }
}
