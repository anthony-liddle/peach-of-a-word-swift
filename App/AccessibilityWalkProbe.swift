#if DEBUG
import SwiftUI
import UIKit

/// `-exposeAccessibilityWalk 1`: what VoiceOver's headings rotor, the Large
/// Content Viewer and Voice Control get on the screen showing, and the order
/// VoiceOver meets its elements in, read twice a second into a line a test
/// reads.
///
/// **XCUITest can't see any of them.** Its tree has no heading trait, nothing
/// in it says what a long press at an accessibility text size would show, and
/// it has no input labels, the names Voice Control is given.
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

    /// How many times the game has told iOS a screen's layout changed, so
    /// Voice Control numbers what's there now (`PeachRushResult`).
    var layoutChanges = 0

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
            for view in top.map({ [$0] }) ?? shown {
                Self.forEachElement(in: view) { Self.visit($0, in: window, into: &found) }
            }
            // Voice Control's names, from the sheet and from what it's over
            // too: whether Voice Control keeps to the sheet as VoiceOver does
            // is unknown, so a name is checked against both.
            for view in shown { Self.forEachElement(in: view) { Self.name($0, into: &found.names) } }
        }
        line.accessibilityLabel = "headings=\(found.headings.joined(separator: "|"))"
            + " ;shown=\(found.shown.joined(separator: "|"))"
            + " ;names=\(found.names.joined(separator: "|"))"
            + " ;layoutChanged=\(layoutChanges)"
            + " ;order=\(found.order.joined(separator: "|"))"
    }

    private struct Found {
        var headings: [String] = []
        /// `label>title`: an element's spoken label, and what the viewer
        /// would show for a long press on it.
        var shown: [String] = []
        var interactions: [UILargeContentViewerInteraction] = []
        /// `label>name¦name`: each control's spoken label, and the input
        /// labels Voice Control is given for it, in order. None when the app
        /// gives none, and Voice Control makes its names from the label.
        var names: [String] = []
        /// Every element's spoken label, in the order VoiceOver meets them,
        /// so a test can hold where a screen's way on comes.
        var order: [String] = []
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

    private static func visit(_ element: NSObject, in window: UIWindow, into found: inout Found) {
        let label = element.accessibilityLabel ?? ""
        found.order.append(label)
        if element.accessibilityTraits.contains(.header) { found.headings.append(label) }
        // The frame is in screen coordinates; the window's are the same for a
        // window that fills the screen, as the game's does.
        let frame = element.accessibilityFrame
        let centre = window.convert(CGPoint(x: frame.midX, y: frame.midY), from: nil)
        if let title = shown(at: centre, in: window, among: found.interactions) {
            found.shown.append("\(label)>\(title)")
        }
    }

    /// A control's names, if it's one Voice Control can tap.
    private static func name(_ element: NSObject, into names: inout [String]) {
        guard !element.accessibilityTraits.isDisjoint(with: [.button, .link, .adjustable]) else { return }
        let inputs = element.accessibilityUserInputLabels ?? []
        names.append("\(element.accessibilityLabel ?? "")>\(inputs.joined(separator: "\u{00A6}"))")
    }

    /// Each accessibility element under `object`, in the order VoiceOver
    /// meets them.
    private static func forEachElement(in object: NSObject, _ body: (NSObject) -> Void) {
        if object.accessibilityElementsHidden { return }
        if let view = object as? UIView, view.isHidden { return }
        if object.isAccessibilityElement {
            body(object)
            return
        }
        if let elements = object.accessibilityElements as? [NSObject], !elements.isEmpty {
            for element in elements { forEachElement(in: element, body) }
            return
        }
        let count = object.accessibilityElementCount()
        if count != NSNotFound, count > 0 {
            for index in 0..<count {
                if let element = object.accessibilityElement(at: index) as? NSObject {
                    forEachElement(in: element, body)
                }
            }
            return
        }
        if let view = object as? UIView {
            for subview in view.subviews { forEachElement(in: subview, body) }
        }
    }
}
#endif
