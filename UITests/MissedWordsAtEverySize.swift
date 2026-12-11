import XCTest

/// Seeing what you missed, at the usual size and the largest: an ended board
/// takes the scrolling layout, its letters scrolling with the page, so the
/// reveal is never left a strip under pinned furniture.
///
/// The discovery's pictures found it at AX5 on the 17 Pro and the 16. With no
/// controls, the fixed layout fitted, pinned the meter, the well and the
/// letters, and gave the list, the reveal in it, its minimum height: on the 16
/// the heading alone filled it. The fixed layout is there to keep the tiles
/// quick to tap, and an ended board takes no taps. See `MissedBoard`.
final class MissedWordsAtEverySize: XCTestCase {
    private func endedBoardScrolls(at size: String) {
        let app = MissedBoard.launch(["-seedBoard", "6", "-UIPreferredContentSizeCategoryName", size])
        MissedBoard.waitForTheBoard(app)
        MissedBoard.endTheBoard(app)
        XCTAssertTrue(MissedBoard.lettersScroll(app), "the ended board's letters are pinned at \(size)")
        let word = app.buttons.matching(NSPredicate(format: "label ENDSWITH ', not found'")).firstMatch
        MissedBoard.scroll(to: word, in: app)
        XCTAssertTrue(word.isHittable, "no missing word can be reached at \(size)")
    }

    func testAnEndedBoardScrollsAtTheUsualSize() {
        endedBoardScrolls(at: "UICTContentSizeCategoryL")
    }

    func testAnEndedBoardScrollsAtTheLargestSize() {
        endedBoardScrolls(at: "UICTContentSizeCategoryAccessibilityXXXL")
    }
}
