import XCTest

/// Does a scroll that starts on a tile insert a letter?
///
/// This is the question that kept the touch-down commit off the accessibility
/// path. At those text sizes the whole screen is one scroll view with the rack
/// inside it, and the tiles' `DragGesture(minimumDistance: 0)`, until November
/// 2026, fired before the system could know whether the finger was tapping or
/// starting a scroll. That was reasoned, never observed, and a scroll view
/// that types at you would be a worse bug than a slow tile.
///
/// It could not be observed before because it needs a real gesture. `simctl`
/// can launch, seed and screenshot; it cannot drag. Four questions in this
/// project have now hit that wall, and each was worked around with a launch
/// argument. This is the instrument instead.
///
/// The experiment is one swipe, run against both configurations, so the result
/// is a comparison rather than a single observation:
///
///   - `-forceTouchDown 0`: the shipping behaviour at accessibility sizes,
///     where tiles are Buttons and commit on release
///   - `-forceTouchDown 1`: the touch-down gesture, extended to that path
///
/// If both scroll and neither types, the exclusion is unnecessary. If the
/// second types a letter, the exclusion is correct and now has evidence.
final class RackScrollTests: XCTestCase {

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
    }

    /// The compose well's placeholder. Its presence is the assertion: it is
    /// shown only while nothing has been composed, so if a swipe inserted a
    /// letter it is gone.
    private static let placeholder = "Pick letters to make a word"

    private func launch(forceTouchDown: Bool) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = [
            "-resetProgress", "1",
            "-seedBoard", "almost",
            "-forceTouchDown", forceTouchDown ? "1" : "0",
            // Dynamic Type per launch, which is what puts the rack inside the
            // scroll view in the first place.
            "-UIPreferredContentSizeCategoryName",
            "UICTContentSizeCategoryAccessibilityXXXL",
        ]
        app.launch()
        return app
    }

    /// Any rack tile, found by the accessibility label the tiles already carry.
    ///
    /// The predicate excludes the rack container, whose label is "Letter tiles"
    /// and therefore also begins with "Letter ". Matching it instead of a tile
    /// is why the first run reported that a tap composed nothing: the tap landed
    /// on the container. The control test caught it, which is what it is for.
    private func firstTile(in app: XCUIApplication) throws -> XCUIElement {
        // `app.buttons`, not every descendant. The rack container is labelled
        // "Letter tiles" and is an Other, so a loose query matches it first and
        // every tap lands on a gap between tiles.
        let tile = app.buttons
            .matching(NSPredicate(format: "label MATCHES %@", "^Letter [a-z].*"))
            .firstMatch
        XCTAssertTrue(tile.waitForExistence(timeout: 20), "no rack tile found")
        return tile
    }

    /// Something known to be far down the scroll, so scrolling can be detected
    /// by what moved rather than by a tile that may not move at all.
    private func scrollProbe(in app: XCUIApplication) -> XCUIElement {
        app.staticTexts["Words from ENABLE and SCOWL."]
    }

    /// Drag the layout up until the tile is clear of the pinned controls, by
    /// drags that start high on the screen, above the rack, so a drag never
    /// starts on a tile, which is the question the swipe tests ask. Skips the
    /// test, with the reason, where four drags don't bring it into reach.
    private func scrollIntoReach(_ tile: XCUIElement, in app: XCUIApplication) throws {
        var drags = 0
        while !LayoutBudget.tileIsUsableAtRest(tile, in: app) && drags < 4 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.3))
            start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -160)))
            Thread.sleep(forTimeInterval: 1)
            drags += 1
        }
        try XCTSkipUnless(
            LayoutBudget.tileIsUsableAtRest(tile, in: app),
            "the rack's first tile can't be scrolled clear of the pinned controls on "
            + "this phone at this size, after \(drags) drags, so there is no tile to tap")
    }

    /// Swipe up starting from the centre of a tile, the way a thumb would when
    /// scrolling from wherever it happens to be resting.
    private func swipeUp(from tile: XCUIElement, in app: XCUIApplication) {
        let start = tile.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let end = start.withOffset(CGVector(dx: 0, dy: -320))
        start.press(forDuration: 0.05, thenDragTo: end)
    }

    private func runSwipe(forceTouchDown: Bool) throws -> (scrolled: Bool, typed: Bool) {
        let app = launch(forceTouchDown: forceTouchDown)
        let tile = try firstTile(in: app)
        // The premise is a thumb resting on a tile it can see. On a phone where
        // the rack is below the fold at rest there is no such tile, and a swipe
        // from where the tile would be starts on the pinned controls instead,
        // which answers a different question. Skipped, not pre-scrolled: the
        // limitation is asserted in its own right by
        // `testTheRacksTilesUsableAtRestOnFivePhones`, on a pinned board, which
        // goes red when the count at rest changes either way.
        try XCTSkipUnless(
            LayoutBudget.tileIsUsableAtRest(tile, in: app),
            "the rack is below the fold at rest on this phone at this size")
        let before = tile.frame.origin.y
        swipeUp(from: tile, in: app)
        // Settle, since the scroll is animated and the assertion is about where
        // things ended up rather than where they were mid-flight.
        Thread.sleep(forTimeInterval: 1.2)
        let after = tile.frame.origin.y
        let placeholderGone = !app.staticTexts[Self.placeholder].exists
        return (scrolled: abs(after - before) > 20, typed: placeholderGone)
    }

    func testSwipeFromTileWithShippingBehaviour() throws {
        let r = try runSwipe(forceTouchDown: false)
        XCTContext.runActivity(named: "shipping: scrolled=\(r.scrolled) typed=\(r.typed)") { _ in }
        XCTAssertTrue(r.scrolled, "a swipe starting on a tile did not scroll the view")
        XCTAssertFalse(r.typed, "a swipe starting on a tile inserted a letter")
    }

    /// The conflict, measured, and then gone.
    ///
    /// Result on 2026-08-10, iPhone 15 simulator at AccessibilityXXXL, with the
    /// tiles' zero-distance drag: **scrolled = false, typed = true**. Forcing
    /// the touch-down commit onto this path did not merely insert a letter, it
    /// stopped the view scrolling at all. A rack you cannot scroll past, which
    /// types at you when you try, is a considerably worse bug than a tile that
    /// waits for your finger to lift. The exclusion in
    /// `ContentView.commitOnTouchDown` stayed, with evidence rather than an
    /// argument behind it.
    ///
    /// **This test was written to fail if the conflict ever went away, and on
    /// 2026-11-03 it did.** The tiles now commit in UIKit's `touchesBegan`, for
    /// the lost tap, and on an iPhone 17 Pro simulator (iOS 27.0) at
    /// AccessibilityXXXL the same swipe **scrolled and typed nothing**. Most
    /// likely the page's scroll view holds a touch back from the UIKit view
    /// inside it until it knows the finger is not scrolling, which the drag
    /// never waited for. So it now asserts the new result, and goes red if the
    /// conflict comes back.
    ///
    /// **The exclusion stays for now.** Whether large-text players get the
    /// touch-down tiles is Antoine's call, and a tap's timing on this path has
    /// not been measured yet.
    func testTouchDownCommitNoLongerConflictsWithTheScroll() throws {
        let r = try runSwipe(forceTouchDown: true)
        XCTAssertTrue(
            r.scrolled,
            "the touch-down commit blocks the scroll from a tile again"
        )
        XCTAssertFalse(
            r.typed,
            "the touch-down commit types again when scrolled from a tile"
        )
    }

    /// **How many of the rack's tiles are usable at rest, at every size, on
    /// five phones.** This asserts the limitation rather than stepping around
    /// it, and asserts it both ways: a tile gained at rest fails it as surely
    /// as a tile lost.
    ///
    /// The controls are pinned beneath the scrolling layout and stop growing
    /// at AX1, which brings the rack's first row into view at rest everywhere
    /// it can come. Where it cannot, the meter and the well above the rack take
    /// the room; since #164 the meter holds the room for its longest line at
    /// any rank, so the rack doesn't move as the rank changes. Measured on the
    /// 24 October 2026 board, iOS 26.5, at `b7ec41f`, twice on each phone, the
    /// two runs agreeing in every cell. CI's iPhone 17 Pro runs iOS 26.2, which
    /// wasn't on the Mac that measured, so its row is 26.5's, and CI's own run
    /// is its check there:
    ///
    ///                          L  XL XXL XXXL AX1 AX2 AX3 AX4 AX5
    ///   375 x 667 (iPhone SE)  8  8   8    8   4   4   0   0   0
    ///   375 x 812 (13 mini)    8  8   8    8   8   8   4   0   0
    ///   390 x 844 (iPhone 13)  8  8   8    8   8   8   4   4   0
    ///   393 x 852 (iPhone 16)  8  8   8    8   8   8   4   0   0
    ///   402 x 874 (17 Pro)     8  8   8    8   8   8   4   4   0
    ///
    /// Not the phone's height alone: the 16 is taller than the 13 and keeps
    /// fewer tiles at AX4. The likely difference is the top of the safe area,
    /// which the 16's Dynamic Island makes deeper; not measured.
    /// `LayoutBudget.testRackRowBudget` prints what the meter and the well
    /// would have to give back.
    ///
    /// **The board is pinned** to 24 October 2026 with `-dayOffset`, and Reduce
    /// Motion is on. The count depends on the board, so a table read against
    /// whatever day it is would pass today and fail on a later day with no
    /// layout change. Each count is read until two reads half a second apart
    /// agree.
    ///
    /// **When it fails,** something moved the rack: measure the phone again
    /// and update its row, naming what moved it. The swipe tests above run at
    /// AX5 on the day's board, and skip where no tile is usable at rest there.
    /// Phones not in the table are skipped after one launch. CI's iPhone 17
    /// Pro is in it, so CI runs this every time, about four minutes; its row
    /// is tied to the simulator's iOS, and a new runtime on the runner can
    /// turn it red with no change to the app. Every run prints its counts,
    /// numbers only, as `RACKATREST`, so a run's log holds the row it saw.
    ///
    /// **Its history:** written with only the cells at 0, from the boards of
    /// the days it was measured. The iPhone 16's AX5 came into reach with #153
    /// (`d049fde`) on 4 December 2026's board, found by bisecting this test;
    /// on the pinned board at `b7ec41f` its AX4 and AX5 are both at 0.
    func testTheRacksTilesUsableAtRestOnFivePhones() throws {
        let sizes: [(name: String, category: String)] = [
            ("L", "UICTContentSizeCategoryL"),
            ("XL", "UICTContentSizeCategoryXL"),
            ("XXL", "UICTContentSizeCategoryXXL"),
            ("XXXL", "UICTContentSizeCategoryXXXL"),
            ("AX1", "UICTContentSizeCategoryAccessibilityM"),
            ("AX2", "UICTContentSizeCategoryAccessibilityL"),
            ("AX3", "UICTContentSizeCategoryAccessibilityXL"),
            ("AX4", "UICTContentSizeCategoryAccessibilityXXL"),
            ("AX5", "UICTContentSizeCategoryAccessibilityXXXL"),
        ]
        // Keyed by the window as "width x height" in points, one count per
        // size above, L to AX5.
        let usableAtRest: [String: [Int]] = [
            "375x667": [8, 8, 8, 8, 4, 4, 0, 0, 0],  // iPhone SE
            "375x812": [8, 8, 8, 8, 8, 8, 4, 0, 0],  // iPhone 13 mini
            "390x844": [8, 8, 8, 8, 8, 8, 4, 4, 0],  // iPhone 13
            "393x852": [8, 8, 8, 8, 8, 8, 4, 0, 0],  // iPhone 16
            "402x874": [8, 8, 8, 8, 8, 8, 4, 4, 0],  // iPhone 17 Pro, CI's
        ]
        var wrong: [String] = []
        var counts: [Int] = []
        var phone = ""
        for (i, size) in sizes.enumerated() {
            let app = XCUIApplication()
            app.launchArguments = [
                "-resetProgress", "1",
                "-dayOffset", MarkInTheWell.octoberTwentyFourth,
                "-seedBoard", "almost", "-reduceMotion", "1",
                "-UIPreferredContentSizeCategoryName", size.category,
            ]
            app.launch()
            XCTAssertTrue(try firstTile(in: app).exists)
            let win = app.windows.firstMatch.frame.size
            phone = "\(Int(win.width))x\(Int(win.height))"
            guard let row = usableAtRest[phone] else {
                throw XCTSkip("this phone, \(phone), isn't in the table")
            }
            var last = -1
            var count = LayoutBudget.tilesUsableAtRest(app)
            var reads = 1
            while count != last && reads < 20 {
                Thread.sleep(forTimeInterval: 0.5)
                last = count
                count = LayoutBudget.tilesUsableAtRest(app)
                reads += 1
            }
            counts.append(count)
            if count != row[i] {
                wrong.append("\(size.name): \(count), the table says \(row[i])")
            }
            app.terminate()
        }
        print("RACKATREST \(phone) " + counts.map(String.init).joined(separator: " "))
        XCTAssertTrue(
            wrong.isEmpty,
            "rack tiles usable at rest on a \(phone) phone differ from the "
            + "table, so something moved the rack: " + wrong.joined(separator: "; "))
    }

    /// A tap must still commit, so a swipe test that passes by breaking taps
    /// cannot be mistaken for a result.
    ///
    /// **The tile is scrolled into reach first,** as a player would. At AX5 on
    /// a short phone the rack sits under the pinned controls at rest, and a
    /// tap there landed on the controls: this failed on the SE and the iPhone
    /// 13 and passed on the 13 mini and the 16, wherever more or less of the
    /// tile showed above them. Skipped only where it can't be reached, saying
    /// so.
    func testTapStillCommits() throws {
        let app = launch(forceTouchDown: false)
        let tile = try firstTile(in: app)
        try scrollIntoReach(tile, in: app)
        tile.tap()
        Thread.sleep(forTimeInterval: 0.6)
        XCTAssertFalse(app.staticTexts[Self.placeholder].exists,
                       "a tap on a tile did not compose a letter")
    }
}
