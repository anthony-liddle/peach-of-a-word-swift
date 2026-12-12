import Foundation
import Testing
@testable import PeachEngine

/// The review row at the foot of Settings, held where XCUITest can't look.
///
/// Its hint isn't in the tree XCUITest reads, and the address it opens leaves
/// the app, so both are held here, by reading the source as
/// `VoiceControlNamesTests` does: `App/` belongs to the Xcode target, which
/// this package can't import. The UI test `LeaveAReview` holds the rest on a
/// running app: the row's words, its place, its name, and the address a tap
/// hands over.
///
/// **The game never asks for a review on its own, at any moment.** The row is
/// the only way to the review page, and only when the player taps it. The last
/// test here holds the whole app to that.
@Suite("the review row")
struct LeaveAReviewTests {

    @Test("its words and its hint are the ones in Game Copy")
    func wordsAndHint() throws {
        let copy = try #require(Self.source("Copy.swift"), "no Copy.swift")
        #expect(copy.contains(#"static let reviewTitle = "Love the game? Leave a review""#))
        #expect(copy.contains(#"static let reviewHint = "Opens the App Store""#))
    }

    @Test("it opens the App Store's write-a-review page for this game")
    func address() throws {
        let copy = try #require(Self.source("Copy.swift"), "no Copy.swift")
        #expect(copy.contains(
            #"static let reviewLink = URL(string: "https://apps.apple.com/app/id6799815181?action=write-review")!"#))
    }

    /// Its name is its words, as every control's has been since Voice Control
    /// names (#161): no label or input labels of its own, so VoiceOver and
    /// Voice Control both take the words shown. The hint says where it goes.
    @Test("Settings gives the row its hint, its address, and no other name")
    func theRow() throws {
        let sheet = try #require(Self.source("SettingsSheet.swift"), "no SettingsSheet.swift")
        let row = try #require(Self.body(of: "struct ReviewRow", in: sheet), "no ReviewRow in Settings")
        #expect(row.contains("openURL(Vocabulary.reviewLink)"))
        #expect(row.contains(".accessibilityHint(Vocabulary.reviewHint)"))
        #expect(row.contains("title: Vocabulary.reviewTitle"))
        for naming in [".accessibilityLabel(", ".accessibilityInputLabels(", ".spokenName("] {
            #expect(!row.contains(naming), "the review row names itself with \(naming)")
        }
    }

    /// No review prompt, by any of the ways iOS offers one: StoreKit's old
    /// controller, its `AppStore` call, or SwiftUI's environment action.
    /// Comment lines are left out, so a comment can say what's banned.
    @Test("the app never asks for a review on its own")
    func neverAsks() {
        let files = Self.appSwiftFiles()
        #expect(files.count > 30, "read only \(files.count) of the app's Swift files")
        for (name, text) in files {
            let code = text.split(separator: "\n")
                .filter { !$0.trimmingCharacters(in: .whitespaces).hasPrefix("//") }
                .joined(separator: "\n")
            for call in ["requestReview", "SKStoreReviewController", "RequestReviewAction",
                         "import StoreKit"] {
                #expect(!code.contains(call), "\(name) has \(call)")
            }
        }
    }

    // MARK: - Reading the app's sources

    private static let appDirectory: URL = {
        let fromSource = repositoryRoot.appendingPathComponent("App")
        if FileManager.default.fileExists(atPath: fromSource.path) { return fromSource }
        for bundle in Bundle.allBundles {
            guard let resources = bundle.resourceURL else { continue }
            let candidate = resources.appendingPathComponent("App")
            if FileManager.default.fileExists(atPath: candidate.path) { return candidate }
        }
        return fromSource
    }()

    private static func source(_ name: String) -> String? {
        try? String(contentsOf: appDirectory.appendingPathComponent(name), encoding: .utf8)
    }

    /// Every Swift file under `App/`, folders included, by name.
    private static func appSwiftFiles() -> [(String, String)] {
        let walk = FileManager.default.enumerator(at: appDirectory, includingPropertiesForKeys: nil)
        return (walk?.allObjects as? [URL] ?? [])
            .filter { $0.pathExtension == "swift" }
            .compactMap { url in
                (try? String(contentsOf: url, encoding: .utf8)).map { (url.lastPathComponent, $0) }
            }
    }

    /// The text from `opening` to the first line after it that closes a
    /// declaration at the left margin: one top-level type's whole body.
    static func body(of opening: String, in text: String) -> String? {
        guard let start = text.range(of: opening) else { return nil }
        let rest = text[start.lowerBound...]
        guard let end = rest.range(of: "\n}\n") else { return String(rest) }
        return String(rest[..<end.upperBound])
    }
}
