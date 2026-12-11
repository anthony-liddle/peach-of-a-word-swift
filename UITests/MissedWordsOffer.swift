import XCTest

/// Seeing what you missed: where the button sits, and when it's offered. Only
/// after a first find, any find, in the basket or out of it; never over a
/// full basket, and never on the start while today's run is offered. Small,
/// centred under the key, with room to tap. See `MissedBoard`.
final class MissedWordsOffer: XCTestCase {
    func testNotOfferedBeforeAFirstFind() {
        let app = MissedBoard.launch(["-coldStart", "1"])
        XCTAssertTrue(app.buttons["StartPlay"].waitForExistence(timeout: 60), "no start")
        app.buttons["StartPlay"].tap()
        MissedBoard.waitForTheBoard(app)
        XCTAssertFalse(MissedBoard.endButton(app).waitForExistence(timeout: 3),
                       "a board with no finds offers the button")
    }

    /// The one find is outside the basket, so this is what tells "any find"
    /// from "a basket find".
    func testOfferedAfterAFindOutsideTheBasketAlone() {
        let app = MissedBoard.launch(["-seedBoard", "outside"])
        MissedBoard.waitForTheBoard(app)
        XCTAssertTrue(MissedBoard.endButton(app).waitForExistence(timeout: 10),
                      "a find outside the basket didn't offer the button")
    }

    /// Under the key and over the colophon, centred, at least 44 points each
    /// way. The key is hidden from VoiceOver, so `-exposeKeyFrame 1` stands a
    /// Debug element over it to measure against.
    func testOfferedUnderTheKeyCentredWithRoomToTap() {
        let app = MissedBoard.launch(["-seedBoard", "6", "-exposeKeyFrame", "1"])
        MissedBoard.waitForTheBoard(app)
        let button = MissedBoard.endButton(app)
        XCTAssertTrue(button.waitForExistence(timeout: 10), "no button on a basket with words missing")
        MissedBoard.scroll(to: button, in: app)
        let key = app.descendants(matching: .any)["DebugKeyFrame"]
        let colophon = app.descendants(matching: .any)["Colophon"]
        XCTAssertTrue(key.waitForExistence(timeout: 5), "no key to measure against")
        XCTAssertTrue(colophon.exists, "no colophon under the list")
        XCTAssertGreaterThanOrEqual(button.frame.minY, key.frame.maxY, "the button isn't under the key")
        XCTAssertLessThanOrEqual(button.frame.maxY, colophon.frame.minY, "the button isn't over the colophon")
        XCTAssertEqual(button.frame.midX, app.windows.firstMatch.frame.midX, accuracy: 1,
                       "the button isn't centred")
        XCTAssertGreaterThanOrEqual(button.frame.height, 44, "the button's too short to tap")
        XCTAssertGreaterThanOrEqual(button.frame.width, 44, "the button's too narrow to tap")
    }

    func testNotOfferedOnAFullBasket() {
        let app = MissedBoard.launch(["-seedBoard", "full"])
        MissedBoard.waitForTheBoard(app)
        XCTAssertFalse(MissedBoard.endButton(app).waitForExistence(timeout: 3),
                       "a full basket offers the button")
    }

    /// The start shows the basket under it while today's run is offered: the
    /// button there would show today's words before the run.
    func testNotOfferedOnTheStartWhileTheRunIsOffered() {
        let app = MissedBoard.launch(["-coldStart", "1"])
        XCTAssertTrue(app.buttons["StartPlay"].waitForExistence(timeout: 60), "no start")
        XCTAssertFalse(MissedBoard.endButton(app).waitForExistence(timeout: 3),
                       "the start offers the basket's words")
        XCTAssertEqual(MissedBoard.missed(app), 0, "the start shows missing words")
    }
}
