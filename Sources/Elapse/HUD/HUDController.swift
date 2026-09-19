import AppKit

/// Owns the pill: when it shows, how it feels to the mouse, and where it lives.
@MainActor
final class HUDController: NSObject, HUDPanelDelegate {

    // MARK: Tuning

    /// How long the pointer must rest on the pill before it can be grabbed.
    ///
    /// This is the whole trick. A pointer merely *travelling across* the pill
    /// never makes it interactive, so a click on its way somewhere else is never
    /// swallowed — and if the switch ever lands a frame late, the click falls
    /// through to the app below, which is where the user was aiming anyway.
    private let dwellDuration: TimeInterval = 0.18
    /// Grace after the pointer leaves, so a slightly sloppy re-entry does not
    /// have to re-earn the dwell.
    private let exitGrace: TimeInterval = 0.4
    private let hoverPollInterval: TimeInterval = 0.1
    /// How long the pill lingers after the window or menu that summoned it
    /// closes. Long enough that shutting Settings and glancing at the corner
    /// still finds something there; short enough that it reads as a peek rather
    /// than as a new rule about when the pill shows up.
    private let peekGrace: TimeInterval = 3
    private let wakeAlphaBoost: Double = 0.15
    /// The pill's alpha, in every state it has. Window alpha dims the *text* as
    /// much as the glass, so it is a poor lever for anything but "present" —
    /// at 0.7 the numbers wash out against their own backing. One value, then,
    /// and the hover boost on top of it.
    private let baseAlpha: Double = 0.95

    // MARK: State

    private let content = HUDContentView()
    private var panel: HUDPanel!
    private var placement: HUDPlacement
    private let settings: Settings

    private var isVisible = false
    private var presentation: HUDPresentation = .hidden
    private var hiddenUntilNextSession = false

    private var peek = HUDPeek()
    private var peekTimer: DispatchSourceTimer?
    /// The last thing the engine said, kept so the pill can be re-derived without
    /// it. A peek changes the *rule*, not the numbers, and with the HUD hidden
    /// the engine has nothing new to say for fifteen seconds at a time.
    private var lastSnapshot = EngineSnapshot()
    private var lastFormatter = TimeFormatter()

    private var hoverTimer: DispatchSourceTimer?
    private var insideSince: Double?
    private var outsideSince: Double?
    private var isInteractive = false
    /// Set when the HUD appears with the pointer already on top of it, so the
    /// 45-minute arrival cannot turn into an accidental grab.
    private var dwellSuppressed = false

    private var dragMouseStart: NSPoint?
    private var dragFrameStart: NSRect?

    var onRequestSettings: (() -> Void)?
    var onRequestResetSession: (() -> Void)?
    var onRequestQuit: (() -> Void)?

    init(settings: Settings) {
        self.settings = settings
        self.placement = settings.placement ?? .default(for: NSScreen.main)
        super.init()

        panel = HUDPanel(contentView: content)
        panel.hudDelegate = self
        panel.alphaValue = 0
        resizeToFit(animated: false)

        NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.reanchor() }
            }

        // Reduce Transparency and Increase Contrast can be switched on while the
        // app is running, and both change what the pill is made of. Without this
        // the setting only takes effect at the next launch, which is a strange
        // thing for an accessibility control to do.
        NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.accessibilityDisplayOptionsDidChangeNotification,
            object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.refreshMaterial() }
            }
    }

    // MARK: Content

    func apply(_ snapshot: EngineSnapshot, formatter: TimeFormatter) {
        lastSnapshot = snapshot
        lastFormatter = formatter

        // The latch holds through a break as well: the break belongs to the
        // session the user asked to be left alone about. It lifts when the
        // engine itself has nothing left to say. A peek outranks both it and
        // the threshold — see `HUDPeek`.
        let target = peek.presentation(for: snapshot.presentation,
                                       latched: hiddenUntilNextSession,
                                       at: now)
        if snapshot.presentation == .hidden { hiddenUntilNextSession = false }

        // Nothing is rebuilt on the way out. The pill takes most of a second
        // to fade, and swapping its contents mid-fade is a visible flicker at
        // the one moment nothing should be drawing the eye.
        if let model = builder.build(snapshot, presentation: target, formatter: formatter) {
            render(model)
        }

        setPresentation(target)
    }

    /// Re-derive the pill from the last snapshot the engine handed over.
    ///
    /// `apply` is the engine's way in. This is the way in for everything that
    /// changes the rule rather than the numbers, and which therefore has no
    /// snapshot of its own to offer — during a break the counters are frozen and
    /// `onChange` may not fire for minutes.
    private func refresh() { apply(lastSnapshot, formatter: lastFormatter) }

    /// The composition, wired to the two settings.
    private var builder: HUDModel {
        HUDModel(scale: CGFloat(settings.fontSize),
                 showsTodayTotal: settings.showTodayTotal)
    }

    private func render(_ model: HUDContentView.Model) {
        if content.update(model) { resizeToFit(animated: isVisible) }
    }

    // MARK: Visibility

    private func setPresentation(_ new: HUDPresentation) {
        guard new != presentation else { return }
        presentation = new

        // Nothing in between: every visible state wears the same alpha, so a
        // session turning into a break and back is a change of *content*, which
        // `apply` has already rendered.
        if new == .hidden {
            hide()
        } else {
            show()
        }
    }

    /// The wake boost is folded in here so hovering is the only thing that ever
    /// moves the pill's alpha while it is on screen.
    private var displayAlpha: Double {
        min(1.0, baseAlpha + (isInteractive ? wakeAlphaBoost : 0))
    }

    private func show() {
        guard !isVisible else { return }
        isVisible = true
        dwellSuppressed = pointerIsInside()

        let target = placement.frame(for: panel.frame.size)
        panel.alphaValue = 0
        let reduceMotion = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
        panel.setFrameOrigin(reduceMotion ? target.origin
                                          : NSPoint(x: target.origin.x, y: target.origin.y - 2))
        panel.present()

        NSAnimationContext.runAnimationGroup { ctx in
            // 1.2 seconds, not a quarter of one. A fast fade is a pop: it
            // captures the eye and breaks concentration, which is precisely the
            // failure this product exists to avoid. Over 1.2s with a 2pt drift
            // the pill materialises instead of arriving.
            ctx.duration = reduceMotion ? 0.4 : 1.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = displayAlpha
            if !reduceMotion { panel.animator().setFrameOrigin(target.origin) }
        }
        startHoverPolling()
    }

    private func hide() {
        guard isVisible else { return }
        isVisible = false
        stopHoverPolling()
        setInteractive(false)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = NSWorkspace.shared.accessibilityDisplayShouldReduceMotion ? 0.3 : 0.9
            ctx.timingFunction = CAMediaTimingFunction(name: .easeIn)
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.panel.orderOut(nil) }
        })
    }

    /// Menu action: stand down until the current session ends.
    func hideUntilNextSession() {
        hiddenUntilNextSession = true
        // An explicit dismissal outranks a peek. The window that summoned the
        // pill may still be open, but the user has just answered the question it
        // was asking on its behalf.
        peek.releaseAll()
        armPeekTimer()
        setPresentation(.hidden)
    }

    // MARK: Peek

    /// Fired when a peek begins or ends, so the composition root can re-decide
    /// how often to tick. Deliberately not "something changed": by the time this
    /// runs the pill has already been redrawn.
    var onPeekChanged: (() -> Void)?

    /// Whether another surface is holding the pill on screen right now.
    var isPeeking: Bool { peek.isActive(at: now) }

    /// The settings window opened or closed; the menu popped up or went away.
    func setPeek(_ reason: HUDPeek.Reason, held: Bool) {
        let wasActive = peek.isActive(at: now)
        if held {
            peek.hold(reason)
        } else {
            peek.release(reason, at: now, grace: peekGrace)
        }
        armPeekTimer()
        refresh()
        // Letting go of the last hold is not the end of the peek — the grace is
        // still running and the pill is still on screen. That notification comes
        // from `peekDidExpire`.
        if peek.isActive(at: now) != wasActive { onPeekChanged?() }
    }

    /// One-shot, because the peek has exactly one deadline: the moment the grace
    /// runs out. While anything is still holding it there is nothing to wait for.
    private func armPeekTimer() {
        peekTimer?.cancel()
        peekTimer = nil
        guard let remaining = peek.secondsUntilEnd(at: now) else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + remaining, leeway: .milliseconds(100))
        t.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.peekDidExpire() }
        }
        peekTimer = t
        t.resume()
    }

    private func peekDidExpire() {
        peekTimer = nil
        // A timer is allowed to land a hair before its own deadline. Re-arm
        // rather than take down a pill that is still being held to.
        guard !peek.isActive(at: now) else { return armPeekTimer() }
        refresh()
        onPeekChanged?()
    }

    /// Wall time, the same reading `pollHover` takes. A three-second grace has
    /// nothing to fear from a clock step, and the engine's monotonic arithmetic
    /// is none of this file's business.
    private var now: Double { Date().timeIntervalSinceReferenceDate }

    // MARK: Hover

    private func startHoverPolling() {
        guard hoverTimer == nil else { return }
        let t = DispatchSource.makeTimerSource(queue: .main)
        t.schedule(deadline: .now() + hoverPollInterval,
                   repeating: hoverPollInterval,
                   leeway: .milliseconds(50))
        t.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.pollHover() }
        }
        hoverTimer = t
        t.resume()
    }

    private func stopHoverPolling() {
        hoverTimer?.cancel()
        hoverTimer = nil
        insideSince = nil
        outsideSince = nil
    }

    private func pointerIsInside() -> Bool {
        panel.frame.insetBy(dx: -3, dy: -3).contains(NSEvent.mouseLocation)
    }

    /// `NSEvent.mouseLocation` is a plain class property: no monitor, no
    /// entitlement, no Accessibility prompt. (Monitoring *keys* would need one;
    /// mouse position does not.) Polling it is deterministic and needs no
    /// fallback for the case where the window receives no events at all —
    /// which, while click-through, it does not.
    private func pollHover() {
        let now = Date().timeIntervalSinceReferenceDate
        let inside = pointerIsInside()

        guard inside else {
            insideSince = nil
            dwellSuppressed = false
            guard isInteractive else { return }
            if dragMouseStart != nil { return }   // never disarm mid-drag
            if outsideSince == nil { outsideSince = now }
            if now - (outsideSince ?? now) >= exitGrace { setInteractive(false) }
            return
        }

        outsideSince = nil
        guard !isInteractive, !dwellSuppressed else { return }
        if insideSince == nil { insideSince = now }
        if now - (insideSince ?? now) >= dwellDuration { setInteractive(true) }
    }

    private func setInteractive(_ active: Bool) {
        guard active != isInteractive else { return }
        isInteractive = active
        panel.ignoresMouseEvents = !active
        insideSince = nil
        outsideSince = nil

        // Cursor feedback from an app that is never active and never key is not
        // guaranteed — AppKit normally honours cursor rects only for the active
        // app's key window. Push/pop usually works anyway; if it ever flickers
        // on device, delete these two lines. The alpha wake is the real
        // affordance and stands on its own.
        if active { NSCursor.openHand.push() } else { NSCursor.pop() }

        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = active ? 0.16 : 0.24
            ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
            panel.animator().alphaValue = displayAlpha
        }
    }

    // MARK: Geometry

    private func resizeToFit(animated: Bool) {
        let size = content.fittingSize
        let frame = placement.frame(for: size)
        guard frame != panel.frame else { return }
        // Grown from the stored anchor, so the edge — or the midline — the user
        // parked the pill against is the one thing a resize cannot move.
        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.35
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().setFrame(frame, display: true)
            }
        } else {
            panel.setFrame(frame, display: false)
        }
    }

    /// A display was added, removed or reconfigured. Re-resolve the anchor; if
    /// the stored screen is gone, `HUDPlacement.screen` falls back to the main
    /// one while keeping the same anchor and offsets.
    private func reanchor() {
        panel.setFrame(placement.frame(for: panel.frame.size), display: true)
    }

    func resetPosition() {
        placement = .default(for: NSScreen.main)
        settings.placement = placement
        reanchor()
    }

    // MARK: HUDPanelDelegate

    func hudPanelDidBeginDrag(_ panel: HUDPanel, at point: NSPoint) {
        dragMouseStart = point
        dragFrameStart = panel.frame
        NSCursor.closedHand.set()
    }

    func hudPanelDidDrag(_ panel: HUDPanel, to point: NSPoint) {
        guard let start = dragMouseStart, let frame0 = dragFrameStart else { return }
        var frame = frame0
        frame.origin.x += point.x - start.x
        frame.origin.y += point.y - start.y

        let screen = NSScreen.screens.first { $0.frame.contains(point) } ?? NSScreen.main
        if let screen {
            frame = HUDPlacement.snap(frame, on: screen)
        }
        // Set directly, not through the animator: animating a drag feels laggy.
        panel.setFrameOrigin(frame.origin)
    }

    func hudPanelDidEndDrag(_ panel: HUDPanel) {
        dragMouseStart = nil
        dragFrameStart = nil
        if isInteractive { NSCursor.openHand.set() }
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(panel.frame) })
                ?? NSScreen.main else { return }
        placement = HUDPlacement.from(frame: panel.frame, on: screen)
        settings.placement = placement
    }

    func hudPanelDidRightClick(_ panel: HUDPanel, with event: NSEvent) {
        let menu = NSMenu()
        let header = NSMenuItem(title: content.accessibilityValue() as? String ?? "Elapse",
                                action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        menu.addItem(withTitle: "Hide Until Next Session",
                     action: #selector(menuHide), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reset Session",
                     action: #selector(menuResetSession), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Reset Position",
                     action: #selector(menuResetPosition), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: "Settings…",
                     action: #selector(menuSettings), keyEquivalent: "").target = self
        menu.addItem(withTitle: "Quit Elapse",
                     action: #selector(menuQuit), keyEquivalent: "").target = self
        menu.popUp(positioning: nil, at: event.locationInWindow, in: panel.contentView)
    }

    @objc private func menuHide() { hideUntilNextSession() }
    @objc private func menuResetSession() { onRequestResetSession?() }
    @objc private func menuResetPosition() { resetPosition() }
    @objc private func menuSettings() { onRequestSettings?() }
    @objc private func menuQuit() { onRequestQuit?() }

    /// Called when the reduce-effects setting changes, and when the system's
    /// own accessibility display options do.
    func refreshMaterial() {
        panel.glassHost?.refreshMaterial()
        content.invalidateSymbols()
        resizeToFit(animated: false)
    }
}
