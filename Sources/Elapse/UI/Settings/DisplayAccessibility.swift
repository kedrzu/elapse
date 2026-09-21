import AppKit
import Observation

/// Increase Contrast and Reduce Transparency, as something SwiftUI can observe.
///
/// `HUDPalette.increasedContrast` asks `NSWorkspace` on every call, which is
/// exactly right for AppKit: `HUDController` re-renders the pill on the system
/// notification and the fresh answer is picked up on the way through. A SwiftUI
/// tree has no such moment. It re-evaluates `body` when a value it read
/// changes, and a function that starts returning something else is not a value
/// changing — so the accessibility branch would freeze at whatever it was when
/// the window opened, and only right itself at the next launch. Which is a
/// strange thing for an accessibility control to do.
@MainActor
@Observable
final class DisplayAccessibility {

    static let shared = DisplayAccessibility()

    private(set) var increasedContrast: Bool
    private(set) var reduceTransparency: Bool

    private init() {
        let workspace = NSWorkspace.shared
        increasedContrast = workspace.accessibilityDisplayShouldIncreaseContrast
        reduceTransparency = workspace.accessibilityDisplayShouldReduceTransparency

        workspace.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
    }

    private func refresh() {
        let workspace = NSWorkspace.shared
        increasedContrast = workspace.accessibilityDisplayShouldIncreaseContrast
        reduceTransparency = workspace.accessibilityDisplayShouldReduceTransparency
    }
}
