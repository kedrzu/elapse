import AppKit

@MainActor
protocol HUDPanelDelegate: AnyObject {
    func hudPanelDidBeginDrag(_ panel: HUDPanel, at point: NSPoint)
    func hudPanelDidDrag(_ panel: HUDPanel, to point: NSPoint)
    func hudPanelDidEndDrag(_ panel: HUDPanel)
    func hudPanelDidRightClick(_ panel: HUDPanel, with event: NSEvent)
}

/// The floating pill.
///
/// Never becomes key, never becomes main, never activates the app. It sits at
/// status-bar level, joins every Space including other apps' fullscreen Spaces,
/// and stays put through Mission Control.
@MainActor
final class HUDPanel: NSPanel {

    weak var hudDelegate: (any HUDPanelDelegate)?

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    init(contentView content: NSView) {
        super.init(contentRect: NSRect(origin: .zero, size: content.fittingSize),
                   styleMask: [.borderless, .nonactivatingPanel],
                   backing: .buffered,
                   defer: false)

        isFloatingPanel = true
        becomesKeyOnlyIfNeeded = true
        worksWhenModal = true
        // Essential: we are never the active application, so the default
        // hide-on-deactivate behaviour would make the HUD invisible forever.
        hidesOnDeactivate = false
        // NSPanel defaults to true; we only ever orderOut.
        isReleasedWhenClosed = false
        isOpaque = false
        backgroundColor = .clear
        hasShadow = true
        animationBehavior = .none
        // Pinned to the dark appearance rather than following the system.
        //
        // The pill floats over arbitrary content: a white editor at 10:00 and a
        // black terminal at 10:01. Following the system appearance means that in
        // Light mode `labelColor` is near-black while the glass samples whatever
        // is behind it — over a dark-themed window that is dark text on a dark
        // backing, which is unreadable. White on a dark translucent capsule is
        // legible over effectively any background, which is why every OSD on
        // every platform looks like this.
        appearance = NSAppearance(named: .darkAqua)
        ignoresMouseEvents = true
        isMovableByWindowBackground = false
        // Keep the pill out of screen recordings and screenshots.
        sharingType = .none

        // Level 25. `.floating` (3) sits *below* the Dock (20) and menu bar
        // (24); `.popUpMenu` (101) would draw over open menus; `.screenSaver`
        // (1000) would draw over notification banners and Control Center and
        // read as a bug.
        level = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.statusWindow)))
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]

        let host = HUDHostView(frame: NSRect(origin: .zero, size: content.fittingSize))
        host.panel = self
        host.embed(content)
        self.contentView = host
    }

    /// `orderFront(_:)` is deferred until the app next activates — which for an
    /// accessory app that never activates means never. This is the single most
    /// common way a HUD like this silently fails to appear.
    func present() {
        orderFrontRegardless()
    }

    var glassHost: HUDHostView? { contentView as? HUDHostView }
}

/// Hosts the glass and forwards the mouse sequence to the controller.
///
/// The drag is handled by hand rather than with `isMovableByWindowBackground`:
/// AppKit's own documentation directs apps that want snapping or pinning to
/// take over the mouseDown/mouseDragged/mouseUp sequence themselves.
@MainActor
final class HUDHostView: NSView {

    weak var panel: HUDPanel?
    private var dragOrigin: NSPoint?
    private var didDrag = false

    private var glass: NSView?
    /// Carries the state colour. Separate from the glass on purpose — see
    /// `setTint(_:animated:)`.
    private var tintWrapper: NSView?
    private var tint: NSColor?
    private(set) var content: NSView?

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    func embed(_ view: NSView) {
        glass?.removeFromSuperview()
        content = view
        let radius = HUDHostView.cornerRadius(for: bounds.size)

        // The state colour goes *inside* the material rather than on it. The
        // glass only guarantees z-order for its `contentView`, so this is the
        // one place a tint can sit and still be behind the numbers — and a
        // layer's `backgroundColor` is animatable, which `tintColor` is not.
        let wrapper = NSView(frame: bounds)
        wrapper.wantsLayer = true
        wrapper.layer?.cornerRadius = radius
        wrapper.layer?.cornerCurve = .continuous
        wrapper.layer?.backgroundColor = (tint ?? .clear).cgColor
        view.frame = wrapper.bounds
        view.autoresizingMask = [.width, .height]
        wrapper.addSubview(view)
        tintWrapper = wrapper

        let container: NSView
        if Settings.shared.reduceEffects || NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            // Reduce-transparency users get a solid capsule. This is also the
            // low-power path if Liquid Glass ever measures badly.
            let plain = NSView(frame: bounds)
            plain.wantsLayer = true
            plain.layer?.backgroundColor = HUDPalette.plainBackground.cgColor
            plain.layer?.cornerRadius = radius
            plain.layer?.cornerCurve = .continuous
            plain.layer?.borderWidth = HUDPalette.plainBorderWidth
            plain.layer?.borderColor = HUDPalette.plainBorder.cgColor
            wrapper.autoresizingMask = [.width, .height]
            plain.addSubview(wrapper)
            container = plain
        } else {
            let effect = NSGlassEffectView(frame: bounds)
            // `.regular`, not `.clear`: clear glass leans on the content behind
            // it for contrast, and we float over a white editor at 10:00 and a
            // black terminal at 10:01. Regular carries its own legibility.
            effect.style = .regular
            effect.cornerRadius = radius
            // `tintColor` stays nil even now that the pill carries colour: it is
            // not in the animatable set, so a tier change would snap rather than
            // ramp — and an instant colour change across the largest coloured
            // area on screen is the motion attractor this whole product avoids.
            // The wrapper's layer does the same job and can be animated.
            effect.tintColor = nil
            // The header is explicit that only `contentView` is guaranteed to
            // sit inside the glass; arbitrary subviews have undefined z-order.
            effect.contentView = wrapper
            container = effect
        }

        container.frame = bounds
        container.autoresizingMask = [.width, .height]
        addSubview(container)
        glass = container
    }

    /// Colours the pill for the state it is in.
    ///
    /// The principle this replaces — "no tint, ever, because a colour turns a
    /// readout into a status indicator" — was re-examined for the break state
    /// and deliberately set aside: a break genuinely *is* a different state, and
    /// telling it apart from a running session at a glance is the whole point.
    /// The limits it leaves behind still hold: at or below 0.12 alpha, never on
    /// the tier the pill arrives at, and always on a ramp.
    func setTint(_ color: NSColor?, animated: Bool) {
        tint = color
        guard let layer = tintWrapper?.layer else { return }
        let target = (color ?? .clear).cgColor
        if animated, let from = layer.backgroundColor, from != target {
            let ramp = CABasicAnimation(keyPath: "backgroundColor")
            ramp.fromValue = from
            ramp.toValue = target
            ramp.duration = 0.6
            ramp.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
            layer.add(ramp, forKey: "tint")
        }
        layer.backgroundColor = target
    }

    func refreshMaterial() {
        guard let content else { return }
        embed(content)
    }

    /// A capsule while the pill is a single line, a rounded rect once the two
    /// numbers are stacked — a half-height radius on a tall pill reads as a
    /// lozenge, not as macOS.
    static func cornerRadius(for size: NSSize) -> CGFloat {
        min(size.height / 2, size.width / 2, 24)
    }

    override func layout() {
        super.layout()
        glass?.frame = bounds
        let radius = HUDHostView.cornerRadius(for: bounds.size)
        if let glass = glass as? NSGlassEffectView {
            glass.cornerRadius = radius
        } else {
            glass?.layer?.cornerRadius = radius
        }
        tintWrapper?.layer?.cornerRadius = radius
    }

    // MARK: Mouse

    override func mouseDown(with event: NSEvent) {
        guard let panel else { return }
        didDrag = false
        dragOrigin = NSEvent.mouseLocation
        panel.hudDelegate?.hudPanelDidBeginDrag(panel, at: NSEvent.mouseLocation)
    }

    override func mouseDragged(with event: NSEvent) {
        guard let panel, let start = dragOrigin else { return }
        let now = NSEvent.mouseLocation
        if !didDrag {
            // A three-point threshold, so a press that turns out to be a click
            // never nudges the pill.
            guard hypot(now.x - start.x, now.y - start.y) > 3 else { return }
            didDrag = true
        }
        panel.hudDelegate?.hudPanelDidDrag(panel, to: now)
    }

    override func mouseUp(with event: NSEvent) {
        guard let panel else { return }
        dragOrigin = nil
        // A click that was not a drag does nothing, deliberately. Any click
        // action would force the user to build a mental model of the HUD, which
        // is exactly what this app promises they will never have to do.
        if didDrag { panel.hudDelegate?.hudPanelDidEndDrag(panel) }
        didDrag = false
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let panel else { return }
        panel.hudDelegate?.hudPanelDidRightClick(panel, with: event)
    }
}
