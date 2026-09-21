import AppKit
import SwiftUI

/// The only window Elapse has, and one most users should never need to open.
@MainActor
final class SettingsWindowController: NSWindowController {

    private let settings: Settings
    var onSettingsChanged: (() -> Void)?
    var onResetPosition: (() -> Void)?
    /// Called when the window goes on screen and again when it closes.
    ///
    /// The pill peeks for as long as this window is open. Half these controls
    /// describe it — size, the daily column, the material, where it sits — and a
    /// pill that is invisible for the first forty-five minutes of every session
    /// cannot be configured by looking at it.
    var onVisibilityChanged: ((Bool) -> Void)?

    init(settings: Settings) {
        self.settings = settings
        // Idempotent, and cheap: `HUDFonts.register` keeps a set of what it has
        // already handed the font manager. `AppEnvironment` has always called
        // this at launch, but this window is now the second place in the app
        // that draws in JetBrains Mono and it should not depend on the order.
        HUDFonts.registerBundled()

        let window = NSWindow(contentRect: NSRect(x: 0, y: 0,
                                                  width: SettingsMetrics.windowWidth,
                                                  height: SettingsMetrics.windowHeight),
                              styleMask: [.titled, .closable],
                              backing: .buffered,
                              defer: false)
        // Set even though the chrome does not draw it: the Window menu and
        // VoiceOver's window rotor both read this string.
        window.title = SettingsStrings.windowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = HUDPalette.plainBackground
        // Pinned dark for the same reason `HUDPanel` is: this is the pill's own
        // surface at a larger size, and half of what it configures is drawn in
        // the pill's colours. A Light-mode copy would be a second design.
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        super.init(window: window)
        window.delegate = self

        let view = SettingsView(settings: settings,
                                onChange: { [weak self] in self?.onSettingsChanged?() },
                                onResetPosition: { [weak self] in self?.onResetPosition?() })
        window.contentView = NSHostingView(rootView: view)

        // Sized here rather than from the hosting view's own measurement: a
        // `ScrollView` reports a near-zero ideal height and the window would
        // open as a sliver. Clamped to the screen, because the full column does
        // not fit under the menu bar of a 13-inch laptop.
        let available = (NSScreen.main?.visibleFrame.height ?? 900) - 80
        window.setContentSize(NSSize(width: SettingsMetrics.windowWidth,
                                     height: min(SettingsMetrics.windowHeight, available)))
        window.center()
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func present() {
        // An accessory app cannot bring a window forward by ordering it front
        // alone — nothing would give it focus. Activating for the duration of
        // the settings window is the least surprising behaviour.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        // Announced every time, including on an already-open window. The peek
        // holds a set rather than a count, so saying it twice costs nothing.
        onVisibilityChanged?(true)
    }
}

extension SettingsWindowController: NSWindowDelegate {

    /// The window is kept alive between openings (`isReleasedWhenClosed` is
    /// false and the environment holds the controller), so this fires once per
    /// close and pairs with every `present()`.
    func windowWillClose(_ notification: Notification) {
        onVisibilityChanged?(false)
    }
}
