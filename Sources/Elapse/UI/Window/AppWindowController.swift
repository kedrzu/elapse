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
    private let gitHub: GitHubStatusModel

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
    /// What the GitHub card's check of `gh` found.
    var onGitHubChecked: ((GitHubCLIStatus) -> Void)?

    private(set) var isVisible = false
    private var settingsShown = false

    private static let frameName = "Elapse.window"

    init(settings: Settings, history: HistoryModel, gitHub: any GitHubCLI,
         gitHubRepositories: @escaping @MainActor () -> [SeenRepository]) {
        self.settings = settings
        self.history = history
        self.gitHub = GitHubStatusModel(cli: gitHub, settings: settings, repositories: gitHubRepositories)
        self.model = AppWindowModel(tab: settings.windowTab.flatMap(WindowTab.init(rawValue:)) ?? .history)
        // Idempotent, and cheap: `HUDFonts.register` keeps a set of what it has
        // already handed the font manager. `AppEnvironment` has always called
        // this at launch, but this window draws in JetBrains Mono too and it
        // should not depend on the order.
        HUDFonts.registerBundled()

        let window = AppWindow(contentRect: NSRect(origin: .zero, size: WindowMetrics.defaultSize),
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
        // The window comes to the user, not the other way round: it opens on
        // whichever Space is active — a full-screen editor's included — rather
        // than dragging the screen back to the Space it was last shown on.
        window.collectionBehavior = [.moveToActiveSpace, .fullScreenAuxiliary]
        super.init(window: window)
        window.delegate = self
        self.gitHub.onAnswer = { [weak self] in self?.onGitHubChecked?($0) }

        let view = AppWindowView(model: model,
                                 history: history,
                                 settings: settings,
                                 gitHub: self.gitHub,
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
        //
        // Ordered front first, activated second: ordering front is what moves
        // the window onto the active Space. Activating while it still sits on
        // another one would switch Spaces to it instead.
        //
        // `ignoringOtherApps`, deprecated as it is: the plain `activate()` is
        // only a request since macOS 14, and a click on a menu bar extra is
        // not one the system grants — the window came up in front but without
        // the keyboard, so ⌘W and Escape went to the app underneath. Made key
        // only once the app is active, so it is key for real.
        //
        // The display is the same idea one level up: `moveToActiveSpace` only
        // moves between Spaces of one display, so the window is carried over
        // to the one the user is at by hand.
        if let window, let target = Self.currentScreen(),
           Self.screen(of: window)?.frame != target.frame {
            window.setFrame(WindowRelocation.frame(window.frame,
                                                   from: Self.screen(of: window)?.visibleFrame,
                                                   onto: target.visibleFrame),
                            display: false)
        }
        window?.orderFrontRegardless()
        NSApp.activate(ignoringOtherApps: true)
        window?.makeKeyAndOrderFront(nil)
        // Becoming key hands focus to the first field in the key view loop —
        // on Settings, a number field — and the first Escape then only ends
        // an edit nobody started. The window opens with nothing focused; Tab
        // or a click still reaches every field.
        window?.makeFirstResponder(nil)
        updateVisibility()
    }

    /// On screen, in front, and where the user is — the state in which a
    /// second click on the menu bar item means "put it away" rather than
    /// "show me". A window buried behind another app's, left on another Space
    /// or on another display is not it: that click wants it here.
    ///
    /// "In front" is asked of the window server, not read from key or active:
    /// the click in the menu bar takes focus away from the window before the
    /// action arrives, so by then neither says what the user was looking at.
    var isFrontmost: Bool {
        guard isVisible, let window, window.isOnActiveSpace,
              Self.topWindowNumber(over: window.frame) == window.windowNumber else { return false }
        guard let current = Self.currentScreen() else { return true }
        return Self.screen(of: window)?.frame == current.frame
    }

    /// The ordinary window on top of everything else covering `frame`.
    /// The pill, the menu bar and other floating levels are not counted: they
    /// sit above every window and hide none of this one.
    private static func topWindowNumber(over frame: NSRect) -> Int? {
        guard let primary = NSScreen.screens.first,
              let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        // The window server counts from the top-left of the primary display,
        // AppKit from its bottom-left.
        let area = CGRect(x: frame.minX, y: primary.frame.maxY - frame.maxY,
                          width: frame.width, height: frame.height)
        // Front to back, so the first hit is the top one.
        for info in windows {
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let bounds = (info[kCGWindowBounds as String] as? NSDictionary)
                      .flatMap({ CGRect(dictionaryRepresentation: $0) }),
                  WindowRelocation.area(bounds.intersection(area)) > 0
            else { continue }
            return info[kCGWindowNumber as String] as? Int
        }
        return nil
    }

    /// The application whose window lies under this one: on a full-screen
    /// Space the one that owns it, elsewhere whatever the user sees once this
    /// window is gone. Asked of the window server for the same reason
    /// `isFrontmost` is, and front to back, so the first stranger's window is
    /// the one underneath.
    private static func appUnderneath() -> NSRunningApplication? {
        guard let windows = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements],
                                                       kCGNullWindowID) as? [[String: Any]]
        else { return nil }
        let own = ProcessInfo.processInfo.processIdentifier
        for info in windows {
            guard info[kCGWindowLayer as String] as? Int == 0,
                  (info[kCGWindowAlpha as String] as? Double ?? 1) > 0,
                  let pid = info[kCGWindowOwnerPID as String] as? pid_t, pid != own,
                  let app = NSRunningApplication(processIdentifier: pid),
                  app.activationPolicy == .regular
            else { continue }
            return app
        }
        return nil
    }

    /// The display the user is at: the one under the pointer, which for a
    /// click in the menu bar is the display whose menu bar it was.
    private static func currentScreen() -> NSScreen? {
        let pointer = NSEvent.mouseLocation
        return NSScreen.screens.first { NSMouseInRect(pointer, $0.frame, false) } ?? NSScreen.main
    }

    /// The display holding most of the window. Worked out from the frame
    /// rather than read from `NSWindow.screen`, which is `nil` for a window
    /// that is closed or on another Space — exactly the ones asked about.
    private static func screen(of window: NSWindow) -> NSScreen? {
        NSScreen.screens.max { a, b in
            WindowRelocation.area(a.frame.intersection(window.frame))
                < WindowRelocation.area(b.frame.intersection(window.frame))
        }.flatMap { WindowRelocation.area($0.frame.intersection(window.frame)) > 0 ? $0 : nil }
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
    ///
    /// Focus goes back to the app underneath. An accessory app with no window
    /// left stays active and takes every keystroke into nowhere — on a
    /// full-screen Space nothing even looks focused. Only while this app is
    /// the active one: closed from the menu bar with someone else in front,
    /// there is nothing to hand back.
    func windowWillClose(_ notification: Notification) {
        if NSApp.isActive {
            Self.appUnderneath()?.activate(from: .current, options: [])
        }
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

/// The window itself, which differs from a plain one only in that Escape puts
/// it away.
///
/// AppKit sends `cancelOperation(_:)` up from the first responder, so this is
/// reached only when nothing closer wanted Escape — a number field mid-edit
/// takes it first to discard the edit. Closed through `performClose`, the path
/// the red light and ⌘W take, so `windowWillClose` does its bookkeeping.
private final class AppWindow: NSWindow {
    override func cancelOperation(_ sender: Any?) {
        performClose(nil)
    }
}

/// Where the window lands when it is carried over to another display.
///
/// It keeps its place relative to the screen it leaves — a window in the
/// top-left corner of one display arrives in the top-left corner of the other
/// — and its size, unless the new display is too small to hold it.
enum WindowRelocation {

    /// - Parameters:
    ///   - source: the visible frame of the display it is on, or `nil` when
    ///     it is on none any more (that display was unplugged), which
    ///     centres it.
    ///   - target: the visible frame of the display it is going to.
    static func frame(_ frame: NSRect, from source: NSRect?, onto target: NSRect) -> NSRect {
        let size = NSSize(width: min(frame.width, target.width),
                          height: min(frame.height, target.height))

        func place(_ origin: CGFloat, _ length: CGFloat, in from: (min: CGFloat, length: CGFloat)?,
                   onto to: (min: CGFloat, length: CGFloat), _ newLength: CGFloat) -> CGFloat {
            var fraction: CGFloat = 0.5
            if let from, from.length > length {
                fraction = min(1, max(0, (origin - from.min) / (from.length - length)))
            }
            return to.min + fraction * (to.length - newLength)
        }

        let x = place(frame.minX, frame.width, in: source.map { ($0.minX, $0.width) },
                      onto: (target.minX, target.width), size.width)
        let y = place(frame.minY, frame.height, in: source.map { ($0.minY, $0.height) },
                      onto: (target.minY, target.height), size.height)
        // Rounded, not `.integral`, which would grow the size by a point.
        return NSRect(origin: NSPoint(x: x.rounded(), y: y.rounded()), size: size)
    }

    static func area(_ rect: NSRect) -> CGFloat {
        rect.isNull ? 0 : rect.width * rect.height
    }
}
