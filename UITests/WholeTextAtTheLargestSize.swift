import XCTest

/// At AX5, the texts the accessibility labels check found cut short or broken
/// read whole: no word split across lines, and no text ended with "…".
///
/// At AX5 on the SE and the iPhone 16 (25 November and 3 December 2026):
/// - the well read "Pick letters to m…", on the board and in Peach rush;
/// - a past board's way back read "Back to tod…";
/// - a rarity sheet's heading read "Uncomm…" and its way back "BACK TO TH…";
/// - the reminder's "Time" broke "Tim" over "e", and Licences' "Soundscape"
///   broke "Soundscap" over "e".
///
/// The review row at the foot of Settings, "Love the game? Leave a review",
/// came in 1.5 and is read on Settings' launch with the reminder's time.
///
/// XCUITest can't see any of it: an element's label is its whole string however
/// it draws, and `performAccessibilityAudit(for: .textClipped)` passed the
/// well's cut line on the board. So the verdicts come from `-exposeWordBreaks
/// 1` (`WholeTextProbe`): it finds the scale SwiftUI shrinks each text to, the
/// largest, no lower than its floor, at which the whole text fits the height
/// it was given, and sets the widest word at that scale against the width.
/// "whole" fits at full size; "scaled" fits once it shrinks, no further than
/// its floor; "broken" (a word wider than its line) and "cut" (too tall even
/// at the floor) are the two failures. The report names the texts, never a
/// board's words.
///
/// AX5 only: it's the size every one of these was found at, and a text whole
/// at the largest size is whole below it. Each launch lands one screen and
/// reads every text on it.
final class WholeTextAtTheLargestSize: XCTestCase {
    struct Screen {
        let what: String
        let launch: [String]
        let probed: [String]
    }

    static let screens: [Screen] = [
        Screen(what: "today's board, under a rarity sheet",
               launch: ["-seedBoard", "24", "-openRung", "Uncommon"],
               probed: ["well", "rung", "rungBack"]),
        Screen(what: "a past board",
               launch: ["-seedArchive", "showcase", "-archiveDay", "7"],
               probed: ["well", "date", "today"]),
        Screen(what: "Peach rush",
               launch: ["-timedRun", "running", "-timedRunFreeze", "40"],
               probed: ["well"]),
        Screen(what: "Settings: the reminder's time and the review row",
               launch: ["-notificationAnswer", "granted", "-reminderOn", "1", "-openSettings", "1"],
               probed: ["time", "review"]),
        Screen(what: "Licences",
               launch: ["-openSettings", "1", "-openLicences", "1"],
               probed: ["soundscape", "word-lists", "wiktionary", "typefaces"]
                .flatMap { ["title-\($0)", "covers-\($0)"] }),
    ]

    private func report(_ screen: Screen) -> String? {
        let app = XCUIApplication()
        app.launchArguments = ["-dayOffset", "-40", "-resetProgress", "1", "-howToPlaySeen", "1",
                               "-exposeWordBreaks", "1",
                               "-UIPreferredContentSizeCategoryName",
                               "UICTContentSizeCategoryAccessibilityXXXL"] + screen.launch
        app.launch()
        defer { app.terminate() }
        // The board shows the readings, and so does each sheet; any copy will
        // do, since they're one set of numbers.
        let probe = app.staticTexts.matching(identifier: "DebugWordBreaks").firstMatch
        guard probe.waitForExistence(timeout: 90) else { return nil }
        // Read once every probed text has a verdict, and the readings have
        // held for a second: a probe can report before its width has.
        var last = ""
        for _ in 0..<60 {
            let label = " " + probe.label
            let read = screen.probed.allSatisfy { name in
                ["whole", "scaled", "broken", "cut"].contains { label.contains(" \(name)=\($0)(") }
            }
            if read && label == last { return label }
            last = read ? label : ""
            sleep(1)
        }
        return " " + probe.label
    }

    func testEveryTextIsWholeAtAX5() {
        for screen in Self.screens {
            guard let label = report(screen) else {
                XCTFail("\(screen.what): the probe's readings never appeared")
                continue
            }
            print("WHOLETEXT \(screen.what):\(label)")
            for name in screen.probed {
                XCTAssertTrue(label.contains(" \(name)=whole(") || label.contains(" \(name)=scaled("),
                              "\(screen.what): \(name) isn't whole at AX5:\(label)")
            }
        }
    }
}
