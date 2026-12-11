#if DEBUG
import SwiftUI
import UIKit

/// `-exposeAccessibilityWalk 1`: what VoiceOver's headings rotor and the Large
/// Content Viewer get on the screen showing, read twice a second into a line a
/// test reads.
///
/// **XCUITest can't see either.** Its tree has no heading trait, and nothing
/// in it says what a long press at an accessibility text size would show.
/// This walks the windows through UIKit's accessibility containers, the way
/// VoiceOver does (as `SpokenProbe`), and lists the headings in the order
/// VoiceOver meets them. Then, at each element's centre, it asks the Large
/// Content Viewer interaction a touch there would reach what it would show.
///
/// **What it can't say:** that the viewer appears. iOS shows it only at the
/// accessibility text sizes and only on a real long press, which no test
/// here makes. This is the answer the viewer would be given.
///
/// **In a window of its own,** above the game's, so a sheet over the board
/// doesn't hide the line from the test. The walk leaves that window out.
@MainActor
final class AccessibilityWalkProbe {
    static let shared = AccessibilityWalkProbe()

    private var window: UIWindow?
    private let line = UILabel()

    func start() {
        guard window == nil,
              let scene = UIApplication.shared.connectedScenes.compactMap({ $0 as? UIWindowScene }).first
        else { return }
        let window = UIWindow(windowScene: scene)
        window.windowLevel = .alert + 1
        window.isUserInteractionEnabled = false
        window.backgroundColor = .clear
        line.font = .systemFont(ofSize: 4)
        line.numberOfLines = 1
        line.frame = CGRect(x: 0, y: 0, width: 4, height: 4)
        line.isAccessibilityElement = true
        line.accessibilityIdentifier = "DebugAccessibilityWalk"
        window.addSubview(line)
        window.isHidden = false
        self.window = window
        Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { _ in
            MainActor.assumeIsolated { AccessibilityWalkProbe.shared.walk() }
        }
        walk()
    }

    private func walk() {
        let windows = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .filter { $0 !== window && !$0.isHidden }
        var found = Found()
        for window in windows { Self.interactions(in: window, into: &found.interactions) }
        for window in windows {
            // As VoiceOver: a presented sheet is modal, and hides what it's
            // over, so the walk is the topmost sheet's, not the board under
            // it. Each presentation is one of the window's subviews; inside
            // one, its dimming view is marked modal too, so the rule is read
            // here, at the window, and nowhere deeper.
            let shown = window.subviews.filter { !$0.isHidden }
            let top = shown.last { $0.accessibilityViewIsModal }
            for view in top.map({ [$0] }) ?? shown { Self.visit(view, in: window, into: &found) }
        }
        line.accessibilityLabel = "headings=\(found.headings.joined(separator: "|"))"
            + " ;shown=\(found.shown.joined(separator: "|"))"
    }

    private struct Found {
        var headings: [String] = []
        /// `label>title`: an element's spoken label, and what the viewer
        /// would show for a long press on it.
        var shown: [String] = []
        var interactions: [UILargeContentViewerInteraction] = []
    }

    private static func interactions(in view: UIView, into list: inout [UILargeContentViewerInteraction]) {
        list += view.interactions.compactMap { $0 as? UILargeContentViewerInteraction }
        for subview in view.subviews { interactions(in: subview, into: &list) }
    }

    /// What the viewer would show for a long press at `point`, in window
    /// coordinates: asked of the interaction on the view a touch there lands
    /// in, so a board under a sheet isn't asked about the sheet's cells.
    private static func shown(at point: CGPoint, in window: UIWindow,
                              among interactions: [UILargeContentViewerInteraction]) -> String? {
        guard let hit = window.hitTest(point, with: nil) else { return nil }
        for interaction in interactions {
            guard let view = interaction.view, view.window === window, hit.isDescendant(of: view),
                  let item = interaction.delegate?.largeContentViewerInteraction?(
                      interaction, itemAt: view.convert(point, from: window)),
                  item.showsLargeContentViewer
            else { continue }
            return item.largeContentTitle ?? ""
        }
        return nil
    }

    private static func visit(_ object: NSObject, in window: UIWindow, into found: inout Found) {
        if object.accessibilityElementsHidden { return }
        if let view = object as? UIView, view.isHidden { return }
        if object.isAccessibilityElement {
            let label = object.accessibilityLabel ?? ""
            if object.accessibilityTraits.contains(.header) { found.headings.append(label) }
            // The frame is in screen coordinates; the window's are the same
            // for a window that fills the screen, as the game's does.
            let frame = object.accessibilityFrame
            let centre = window.convert(CGPoint(x: frame.midX, y: frame.midY), from: nil)
            if let title = shown(at: centre, in: window, among: found.interactions) {
                found.shown.append("\(label)>\(title)")
            }
            return
        }
        if let elements = object.accessibilityElements as? [NSObject], !elements.isEmpty {
            for element in elements { visit(element, in: window, into: &found) }
            return
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let element = object.accessibilityElement(at: index) as? NSObject {
                    visit(element, in: window, into: &found)
                }
            }
            return
        }
        if let view = object as? UIView {
            for subview in view.subviews { visit(subview, in: window, into: &found) }
        }
    }
}
#endif
