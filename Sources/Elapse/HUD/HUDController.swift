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
    private let wakeAlphaBoost: Double = 0.15

    // MARK: State

    private let content = HUDContentView()
    private var panel: HUDPanel!
    private var placement: HUDPlacement
    private let settings: Settings

    private var isVisible = false
    private var presentation: HUDPresentation = .hidden
    private var hiddenUntilNextSession = false

    private var hoverTimer: DispatchSourceTimer?
    private var insideSince: Double?
    private var outsideSince: Double?
    private var isInteractive = false
    /// Set when the HUD appears with the pointer already on top of it, so the
    /// 45-minute arrival cannot turn into an accidental grab.
    private var dwellSuppressed = false

    private var dragMouseStart: NSPoint?
    private var dragFrameStart: NSRect?

    private var breathTimer: Timer?
    private var lastBreath: Date = .distantPast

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
        // The latch holds through a break as well: the break belongs to the
        // session the user asked to be left alone about. It lifts when the
        // engine itself has nothing left to say.
        let target: HUDPresentation = hiddenUntilNextSession ? .hidden : snapshot.presentation
        if snapshot.presentation == .hidden { hiddenUntilNextSession = false }

        // Nothing is rebuilt on the way out. The pill takes most of a second
        // to fade, and swapping its contents mid-fade is a visible flicker at
        // the one moment nothing should be drawing the eye.
        if let model = builder.build(snapshot, presentation: target, formatter: formatter) {
            render(model)
        }

        setPresentation(target)
    }

    /// The composition, wired to the two settings and the corner it lives in.
    private var builder: HUDModel {
        HUDModel(scale: CGFloat(settings.fontSize),
                 showsTodayTotal: settings.showTodayTotal,
                 mirrored: isMirrored)
    }

    /// A pill anchored to the right edge is pinned by that edge, so its
    /// contents run the other way: tile against the edge, columns reading
    /// inward. See `HUDPlacement.mirrored`.
    private var isMirrored: Bool { placement.mirrored }

    private func render(_ model: HUDContentView.Model) {
        if content.update(model) { resizeToFit(animated: isVisible) }
    }

    /// Flips the pill after a drag carried it across the screen's centre line.
    ///
    /// The model on screen is re-used rather than rebuilt from a snapshot: the
    /// engine has said nothing new, only the corner changed, and mirroring
    /// cannot change the pill's size — so this redraws in place and the window
    /// stays exactly where the user let go of it.
    private func remirror() {
        var model = content.model
        guard model.mirrored != isMirrored else { return }
        model.mirrored = isMirrored
        render(model)
    }

    // MARK: Visibility

    private func setPresentation(_ new: HUDPresentation) {
        guard new != presentation else { return }
        let wasVisible = isVisible
        presentation = new

        if new == .hidden {
            hide()
        } else if !wasVisible {
            show()
        } else {
            // Tier step. `alphaValue` is a window-server property, so this
            // forces no redraw at all.
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.6
                ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                panel.animator().alphaValue = displayAlpha
            }
        }
        updateBreathTimer()
    }

    /// The wake boost is folded in here so hovering never fights the tier.
    private var displayAlpha: Double {
        min(1.0, tierAlpha + (isInteractive ? wakeAlphaBoost : 0))
    }

    /// A break speaks at the same volume as a session that has just arrived: it
    /// is information, not escalation, and has no ramp of its own.
    private var tierAlpha: Double {
        switch presentation {
        case .hidden:            return HUDIntensity.hidden.alpha
        case .session(let tier): return tier.alpha
        case .onBreak:           return HUDIntensity.normal.alpha
        }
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
        setPresentation(.hidden)
    }

    // MARK: The breath

    private func updateBreathTimer() {
        breathTimer?.invalidate()
        breathTimer = nil
        guard case .session(.insistent) = presentation,
              !NSWorkspace.shared.accessibilityDisplayShouldReduceMotion else { return }
        // One slow alpha ramp every five minutes. No scale component: it is
        // meant to be felt peripherally, not seen.
        breathTimer = Timer.scheduledTimer(withTimeInterval: 300, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.breathe() }
        }
        breathTimer?.tolerance = 30
    }

    private func breathe() {
        guard isVisible, !isInteractive else { return }
        let base = displayAlpha
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 1.2
            ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            panel.animator().alphaValue = 1.0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                NSAnimationContext.runAnimationGroup { ctx in
                    ctx.duration = 1.2
                    ctx.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
                    self?.panel.animator().alphaValue = base
                }
            }
        })
    }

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
        remirror()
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
        remirror()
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
