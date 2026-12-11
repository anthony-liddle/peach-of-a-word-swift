import XCTest

/// A thin divider in the meter between the basket's pink and the rarer finds'
/// purple: fix 12 of the accessibility report (vault, `reports/2026-11-25
/// Accessibility Labels.md`). The two read at 1.12:1, one grey in grayscale,
/// so the split was the one thing on the board said by colour alone.
///
/// **Read from the bar's own pixels,** along its middle row, in light. The
/// bar is hidden from VoiceOver, and its colours are what's in question, so
/// the tree has nothing to say about them. The divider is the track showing
/// through: pink, then white, then purple.
///
/// On the 24 October board, so every run reads the same bar (`MarkInTheWell`).
/// Fills from the first rarer find to a full bar, at L and AX5; the bar's
/// height is held too, since the divider must move nothing. Every fill
/// between, at every width, is `MeterFillTests`' sweep. Nothing here names a
/// board's word.
final class MeterDivider: XCTestCase {
    override func setUp() { continueAfterFailure = true }

    private func launch(_ seed: String, _ size: String) -> XCUIApplication {
        let app = XCUIApplication()
        app.launchArguments = ["-resetProgress", "1", "-howToPlaySeen", "1",
                               "-dayOffset", MarkInTheWell.octoberTwentyFourth,
                               "-seedBoard", seed, "-appearance", "light",
                               "-UIPreferredContentSizeCategoryName", "UICTContentSizeCategory\(size)"]
        app.launch()
        return app
    }

    /// The light theme's three colours on the bar: `Cute.accent`,
    /// `Cute.discovery` and the track's `Cute.paperDeep`.
    private enum Ink: Character { case pink = "p", purple = "u", track = "w", other = "?" }
    private static let inks: [(Ink, (Int, Int, Int))] = [
        (.pink, (0xC4, 0x2E, 0x60)), (.purple, (0x6E, 0x4F, 0xB8)), (.track, (0xFF, 0xFF, 0xFF)),
    ]

    private static func ink(_ r: Int, _ g: Int, _ b: Int) -> Ink {
        for (ink, (cr, cg, cb)) in inks where abs(r - cr) + abs(g - cg) + abs(b - cb) <= 24 {
            return ink
        }
        return .other
    }

    /// The bar's middle row, as runs of one ink each, in points from the
    /// track's left edge, with the outline's two points at each end left out.
    private struct Row {
        var runs: [(ink: Ink, from: Double, to: Double)] = []
        var said: String {
            runs.map { String(format: "%@ %.1f-%.1f", String($0.ink.rawValue), $0.from, $0.to) }
                .joined(separator: ", ")
        }
        func last(_ ink: Ink) -> (from: Double, to: Double)? {
            runs.last { $0.ink == ink }.map { ($0.from, $0.to) }
        }
        func first(_ ink: Ink) -> (from: Double, to: Double)? {
            runs.first { $0.ink == ink }.map { ($0.from, $0.to) }
        }
    }

    private func row(_ app: XCUIApplication, track: CGRect) -> Row? {
        let shot = app.screenshot().image
        guard let cg = shot.cgImage else { return nil }
        let scale = Double(cg.width) / Double(shot.size.width)
        // Drawn into a known layout and colour space, so the bytes are RGBA
        // in sRGB whatever the screenshot was.
        let width = cg.width, height = cg.height
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        let drew = bytes.withUnsafeMutableBytes { buffer -> Bool in
            guard let space = CGColorSpace(name: CGColorSpace.sRGB),
                  let context = CGContext(data: buffer.baseAddress, width: width, height: height,
                                          bitsPerComponent: 8, bytesPerRow: width * 4, space: space,
                                          bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
            else { return false }
            context.draw(cg, in: CGRect(x: 0, y: 0, width: width, height: height))
            return true
        }
        guard drew else { return nil }
        let y = Int((track.midY * scale).rounded())
        let x0 = Int(((track.minX + 2) * scale).rounded())
        let x1 = Int(((track.maxX - 2) * scale).rounded())
        var out = Row()
        for x in x0..<x1 {
            let i = (y * width + x) * 4
            let ink = Self.ink(Int(bytes[i]), Int(bytes[i + 1]), Int(bytes[i + 2]))
            let at = Double(x) / scale - track.minX
            if let lastRun = out.runs.last, lastRun.ink == ink {
                out.runs[out.runs.count - 1].to = at + 1 / scale
            } else {
                out.runs.append((ink, at, at + 1 / scale))
            }
        }
        return out
    }

    /// The bar once it has settled: the same row twice, half a second apart.
    private func settledRow(_ app: XCUIApplication, _ cell: String) -> (Row, CGRect)? {
        let track = app.descendants(matching: .any)["MeterTrack"].firstMatch
        guard track.waitForExistence(timeout: 60) else {
            XCTFail("\(cell): no meter")
            return nil
        }
        var last = ""
        for _ in 0..<10 {
            Thread.sleep(forTimeInterval: 0.5)
            guard let now = row(app, track: track.frame) else { break }
            if now.said == last { return (now, track.frame) }
            last = now.said
        }
        XCTFail("\(cell): the bar didn't settle, or the screen couldn't be read")
        return nil
    }

    static let sizes = ["L", "AccessibilityXXXL"]

    /// Two basket finds and one rarer find, the most finds of each the next,
    /// all but one basket word with a third of every rarer band, and every
    /// basket word with more beyond it, so the bar is full.
    static let bothColours = ["3", "24", "almost", "999"]

    func testTheDividerSitsBetweenThePinkAndThePurple() {
        for seed in Self.bothColours {
            for size in Self.sizes {
                let cell = "seed \(seed) at \(size)"
                let app = launch(seed, size)
                guard let (row, track) = settledRow(app, cell) else { continue }
                print("METERROW \(cell) height=\(track.height) \(row.said)")
                XCTAssertEqual(track.height, 12, accuracy: 0.01, "\(cell): the bar isn't 12 points tall")
                guard let pink = row.last(.pink), let purple = row.first(.purple) else {
                    XCTFail("\(cell): the bar doesn't show both colours: \(row.said)")
                    continue
                }
                XCTAssertLessThanOrEqual(pink.to, purple.from, "\(cell): the purple starts before the pink ends")
                // Between the pink's end and the purple's start, the track's
                // white, a point or more and no more than the divider's two.
                let between = row.runs.filter { $0.from >= pink.to - 0.01 && $0.to <= purple.from + 0.01 }
                let white = between.filter { $0.ink == .track }.map { $0.to - $0.from }.reduce(0, +)
                XCTAssertGreaterThanOrEqual(white, 1, "\(cell): no divider between the pink and the purple: \(row.said)")
                XCTAssertLessThanOrEqual(purple.from - pink.to, 2.7, "\(cell): the gap is wider than a divider: \(row.said)")
                app.terminate()
            }
        }
    }

    /// No divider where there's nothing to divide: only basket finds, or only
    /// a rarer find. The purple alone starts at the bar's left end.
    func testNoDividerWithOnlyOneColour() {
        for (seed, ink) in [("mixed", Ink.pink), ("outside", Ink.purple)] {
            let cell = "seed \(seed) at L"
            let app = launch(seed, "L")
            guard let (row, _) = settledRow(app, cell) else { continue }
            print("METERROW \(cell) \(row.said)")
            let coloured = row.runs.filter { $0.ink == .pink || $0.ink == .purple }
            XCTAssertFalse(coloured.isEmpty, "\(cell): no colour on the bar: \(row.said)")
            XCTAssertTrue(coloured.allSatisfy { $0.ink == ink }, "\(cell): the wrong colour: \(row.said)")
            // One stretch of colour, then the track: nothing cut into it.
            if let firstColour = coloured.first, let lastColour = coloured.last {
                let inside = row.runs.filter {
                    $0.ink == .track && $0.from > firstColour.from && $0.to < lastColour.to
                }
                XCTAssertTrue(inside.isEmpty, "\(cell): a gap inside one colour: \(row.said)")
            }
            app.terminate()
        }
    }
}
