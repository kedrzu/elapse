import AppKit
import SwiftUI

/// The only window Elapse has: History and Settings behind one sidebar.
///
/// Resizable, and the size changes the layout rather than the scale — see
/// `WindowMetrics.twoColumnsFrom`. It remembers its frame and the last page it
/// showed; the menu bar item opens it on whichever page was asked for.
@MainActor
final class AppWindowController: NSWindowController {

    let model: AppWindowModel
    let history: HistoryModel
    private let settings: Settings

    var onSettingsChanged: (() -> Void)?
    var onResetPosition: (() -> Void)?
    /// Whether the Settings page is on screen, announced on every change.
    ///
    /// The pill peeks for exactly that long. Half of those controls describe
    /// it — size, seconds, where it sits — and a pill that is invisible for
    /// the first forty-five minutes of every session cannot be configured by
    /// looking at it. History has no such reason, so it leaves the pill alone.
    var onSettingsVisibilityChanged: ((Bool) -> Void)?
    /// Whether the window is on screen at all. The sidebar carries a live
    /// counter, so while it is visible the engine has to tick like it does for
    /// a visible pill.
    var onVisibilityChanged: ((Bool) -> Void)?

    private(set) var isVisible = false
    private var settingsShown = false

    private static let frameName = "Elapse.window"

    init(settings: Settings, history: HistoryModel) {
        self.settings = settings
        self.history = history
        self.model = AppWindowModel(tab: settings.windowTab.flatMap(WindowTab.init(rawValue:)) ?? .history)
        // Idempotent, and cheap: `HUDFonts.register` keeps a set of what it has
        // already handed the font manager. `AppEnvironment` has always called
        // this at launch, but this window draws in JetBrains Mono too and it
        // should not depend on the order.
        HUDFonts.registerBundled()

        let window = NSWindow(contentRect: NSRect(origin: .zero, size: WindowMetrics.defaultSize),
                              styleMask: [.titled, .closable, .miniaturizable, .resizable,
                                          .fullSizeContentView],
                              backing: .buffered,
                              defer: false)
        // Set even though the chrome does not draw it: the Window menu and
        // VoiceOver's window rotor both read this string.
        window.title = WindowStrings.windowTitle
        window.titleVisibility = .hidden
        window.titlebarAppearsTransparent = true
        window.isMovableByWindowBackground = true
        window.backgroundColor = HUDPalette.plainBackground
        // Pinned dark for the same reason `HUDPanel` is: this is the pill's own
        // surface at a larger size, and half of what it shows is drawn in the
        // pill's colours. A Light-mode copy would be a second design.
        window.appearance = NSAppearance(named: .darkAqua)
        window.isReleasedWhenClosed = false
        window.contentMinSize = WindowMetrics.minimumSize
        super.init(window: window)
        window.delegate = self

        let view = AppWindowView(model: model,
                                 history: history,
                                 settings: settings,
                                 onSettingsChanged: { [weak self] in self?.onSettingsChanged?() },
                                 onResetPosition: { [weak self] in self?.onResetPosition?() })
        let host = NSHostingView(rootView: view)
        // The window's size is its own business — remembered, clamped, resized
        // by hand — and not something the page on screen gets to push around.
        host.sizingOptions = []
        window.contentView = host

        if !window.setFrameUsingName(Self.frameName) {
            // Clamped to the screen: the default does not fit under the menu
            // bar of a 13-inch laptop.
            let visible = NSScreen.main?.visibleFrame.size ?? WindowMetrics.defaultSize
            window.setContentSize(NSSize(width: min(WindowMetrics.defaultSize.width, visible.width - 40),
                                         height: min(WindowMetrics.defaultSize.height, visible.height - 40)))
            window.center()
        }
        window.setFrameAutosaveName(Self.frameName)

        model.onTabChanged = { [weak self] tab in
            self?.settings.windowTab = tab.rawValue
            self?.updateVisibility()
        }
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    /// Brings the window up, on `tab` if one is asked for and on the last page
    /// shown otherwise.
    func present(_ tab: WindowTab? = nil) {
        if let tab { model.tab = tab }
        if !isVisible { history.reload() }
        // An accessory app cannot bring a window forward by ordering it front
        // alone — nothing would give it focus. Activating for the duration of
        // the window is the least surprising behaviour.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        updateVisibility()
    }

    /// On screen, in front, and taking the keyboard — the state in which a
    /// second click on the menu bar item means "put it away" rather than
    /// "show me". A window merely buried behind another app's is not it.
    var isFrontmost: Bool {
        isVisible && (window?.isKeyWindow ?? false) && NSApp.isActive
    }

    /// Closes through the same path as the close button, so the peek and
    /// visibility bookkeeping in `windowWillClose` runs exactly as it does
    /// for a click on the red light.
    override func close() {
        window?.performClose(nil)
    }

    /// The engine's latest reading, for the sidebar, the pill preview and the
    /// running session in History. Ignored while the window is away.
    func apply(_ snapshot: EngineSnapshot, formatter: TimeFormatter, live: WorkSession?) {
        guard isVisible else { return }
        if model.snapshot != snapshot { model.snapshot = snapshot }
        model.formatter = formatter
        history.setLive(live)
    }

    private func updateVisibility() {
        let visible = (window?.isVisible ?? false) && !(window?.isMiniaturized ?? false)
        if visible != isVisible {
            isVisible = visible
            onVisibilityChanged?(visible)
        }
        let settingsNow = visible && model.tab == .settings
        if settingsNow != settingsShown {
            settingsShown = settingsNow
            onSettingsVisibilityChanged?(settingsNow)
        }
    }
}

extension AppWindowController: NSWindowDelegate {

    /// The window is kept alive between openings (`isReleasedWhenClosed` is
    /// false and the environment holds the controller). By the time this runs
    /// `isVisible` is still true, so the state is set by hand.
    func windowWillClose(_ notification: Notification) {
        if settingsShown {
            settingsShown = false
            onSettingsVisibilityChanged?(false)
        }
        if isVisible {
            isVisible = false
            onVisibilityChanged?(false)
        }
    }

    func windowDidMiniaturize(_ notification: Notification) { updateVisibility() }

    func windowDidDeminiaturize(_ notification: Notification) {
        if !isVisible { history.reload() }
        updateVisibility()
    }
}
