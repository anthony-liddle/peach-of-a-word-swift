import XCTest

/// What `-exposeAccessibilityWalk 1` reads on the screen showing: the headings
/// VoiceOver's rotor would list, in its order, what a long press on each
/// element would show in the Large Content Viewer, as `label>title`, the
/// names Voice Control is given for each control, and every element in the
/// order VoiceOver meets them.
///
/// XCUITest can't see any of them: its tree has no heading trait, nothing in it
/// says what the viewer shows, and it has no input labels. The app walks its
/// own windows the way VoiceOver does and writes the answer into one line
/// (`AccessibilityWalkProbe`).
struct AccessibilityWalk {
    let headings: [String]
    /// Each element the viewer would show something for: its spoken label,
    /// and the title the viewer shows.
    let shown: [(label: String, title: String)]
    /// Each control Voice Control can tap, on the sheet showing and under it:
    /// its spoken label, and the names Voice Control is given for it, which
    /// are the label alone when the app gives none.
    let names: [(label: String, names: [String])]
    /// How many times the game has told iOS the layout changed.
    let layoutChanges: Int
    /// Every element's spoken label, in the order VoiceOver meets them.
    let order: [String]

    init(_ line: String) {
        var fields: [String: String] = [:]
        for part in line.components(separatedBy: " ;") {
            let pair = part.split(separator: "=", maxSplits: 1).map(String.init)
            if pair.count == 2 { fields[pair[0]] = pair[1] }
        }
        func list(_ key: String) -> [String] {
            (fields[key] ?? "").split(separator: "|").map(String.init)
        }
        headings = list("headings")
        shown = list("shown").map { entry in
            let pair = entry.split(separator: ">", maxSplits: 1).map(String.init)
            return (pair.first ?? "", pair.count == 2 ? pair[1] : "")
        }
        layoutChanges = Int(fields["layoutChanged"] ?? "") ?? 0
        order = list("order")
        names = list("names").map { entry in
            let pair = entry.split(separator: ">", maxSplits: 1).map(String.init)
            let label = pair.first ?? ""
            let given = pair.count == 2
                ? pair[1].split(separator: "\u{00A6}").map(String.init) : []
            return (label, given.isEmpty ? [label] : given)
        }
    }

    /// The walk's line, read until two reads half a second apart agree, so a
    /// screen still arriving isn't taken for the screen.
    static func read(_ app: XCUIApplication, timeout: TimeInterval = 20,
                     file: StaticString = #filePath, line: UInt = #line) -> AccessibilityWalk {
        let probe = app.descendants(matching: .any)["DebugAccessibilityWalk"].firstMatch
        XCTAssertTrue(probe.waitForExistence(timeout: 30), "no walk probe", file: file, line: line)
        let end = Date().addingTimeInterval(timeout)
        var last = probe.label
        while Date() < end {
            usleep(600_000)
            let now = probe.label
            if now == last, !now.isEmpty { break }
            last = now
        }
        return AccessibilityWalk(last)
    }

    /// The viewer's title for the first element whose spoken label starts so.
    func title(forLabelStarting prefix: String) -> String? {
        shown.first { $0.label.hasPrefix(prefix) }?.title
    }
}
