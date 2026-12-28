import XCTest

/// An element scrolled clear of a view pinned over its list, before a tap.
///
/// **XCUITest taps an element under a pinned view, and the pinned view takes
/// the tap.** An element a pinned view covers still counts as on screen, and
/// `isHittable` still says yes, so a test taps its centre, which is the pinned
/// view's. Twice so far:
///
/// - A Peach rush result's word, listed near the end under On to the basket
///   (27 December 2026, #183). The tap went to the basket.
/// - Shake the tree at the largest text size, under the board's Shuffle and
///   Pick word (28 December 2026). `MissedBoard.scroll` stopped swiping once
///   the button was hittable, the tap's point was on Pick word, and the
///   question never came. On CI's iPhone 17 Pro that hung on where the swipes
///   stopped; on an iPhone SE it failed every time.
///
/// The app is right both times: each list lets a person scroll the element out
/// from under the pinned view, and a person does that before tapping. So this
/// drags until the element is wholly on screen and a gap clear of the pinned
/// view, and fails by name if it can't. Never `isHittable` to stop on: it's
/// what says yes under a pinned view.
///
/// **Clear above or below.** The pinned view isn't always at the foot: at the
/// usual text size the board's controls sit above its list, not over it, and
/// the list scrolls under nothing.
enum ClearOfPinned {
    /// Drags `surface` up until `element` is wholly in the window and `gap`
    /// points clear of the band `pinned` spans from top to bottom, at most
    /// `swipes` times, then fails by name if it isn't. Give every row of a
    /// pinned block, its top and its foot, so the band covers it all.
    static func scroll(_ what: String, _ element: XCUIElement,
                       clearOf pinnedName: String, _ pinned: [XCUIElement],
                       in app: XCUIApplication, swiping surface: XCUIElement,
                       velocity: XCUIGestureVelocity = .default,
                       swipes: Int = 15, gap: CGFloat = 12,
                       file: StaticString = #filePath, line: UInt = #line) {
        guard element.waitForExistence(timeout: 10) else {
            XCTFail("\(what) isn't there to scroll to", file: file, line: line)
            return
        }
        let window = app.windows.firstMatch.frame
        func band() -> ClosedRange<CGFloat>? {
            let frames = pinned.filter { $0.exists }.map { $0.frame }
            guard let top = frames.map({ $0.minY }).min(), let foot = frames.map({ $0.maxY }).max() else { return nil }
            return top...foot
        }
        func clear() -> Bool {
            let e = element.frame
            guard e.minY >= window.minY, e.maxY <= window.maxY else { return false }
            guard let b = band() else { return true }
            return e.maxY <= b.lowerBound - gap || e.minY >= b.upperBound + gap
        }
        // **From the surface's middle, not its foot.** `swipeUp()` starts near
        // an element's foot, where a pinned view or a test's own line may sit,
        // and a swipe that starts there moves nothing: on the board's list,
        // `-exposeAnnounced`'s line along the foot took every one (28 December
        // 2026).
        let middle = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        let nearTop = surface.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.1))
        var swiped = 0
        while !clear() && swiped < swipes {
            middle.press(forDuration: 0.05, thenDragTo: nearTop, withVelocity: velocity, thenHoldForDuration: 0)
            swiped += 1
        }
        XCTAssertTrue(clear(), "\(what) couldn't be scrolled clear of \(pinnedName): "
                      + "it's at \(element.frame), they span \(band().map { "\($0)" } ?? "nothing"), "
                      + "the window is \(window)", file: file, line: line)
    }
}
