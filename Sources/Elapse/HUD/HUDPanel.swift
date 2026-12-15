import AppKit

@MainActor
protocol HUDPanelDelegate: AnyObject {
    func hudPanelDidBeginDrag(_ panel: HUDPanel, at point: NSPoint)
    func hudPanelDidDrag(_ panel: HUDPanel, to point: NSPoint)
    func hudPanelDidEndDrag(_ panel: HUDPanel)
    func hudPanelDidClick(_ panel: HUDPanel)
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

    /// `capsule` sits to the pill's right in the same window, so the two can
    /// never be on screen apart.
    init(contentView content: NSView, capsule: OutputCapsuleView? = nil) {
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
        host.embed(content, capsule: capsule)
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
    /// Holds the content inside the material. The glass only guarantees z-order
    /// for its `contentView`, so this wrapper is the one place the numbers can
    /// sit and be certain of landing on top of it.
    private var wrapper: NSView?
    private(set) var content: NSView?

    /// The day's-output capsule, in a shape of its own to the pill's right.
    private(set) var capsule: OutputCapsuleView?
    private var capsuleGlass: NSView?
    private var capsuleWrapper: NSView?

    override var isOpaque: Bool { false }
    override var acceptsFirstResponder: Bool { false }

    func embed(_ view: NSView, capsule: OutputCapsuleView? = nil) {
        glass?.removeFromSuperview()
        capsuleGlass?.removeFromSuperview()
        content = view
        self.capsule = capsule

        (glass, wrapper) = shape(around: view, radius: cornerRadius)
        if let capsule {
            (capsuleGlass, capsuleWrapper) = shape(around: capsule, radius: capsule.cornerRadius)
        } else {
            (capsuleGlass, capsuleWrapper) = (nil, nil)
        }
        positionShapes()
    }

    /// One rounded piece of material with `view` on top of it.
    private func shape(around view: NSView, radius: CGFloat) -> (NSView, NSView) {
        let wrapper = NSView(frame: bounds)
        wrapper.wantsLayer = true
        wrapper.layer?.cornerRadius = radius
        wrapper.layer?.cornerCurve = .continuous
        view.frame = wrapper.bounds
        view.autoresizingMask = [.width, .height]
        wrapper.addSubview(view)
        // On both material paths, not just the plain one: the glass sizes its
        // own `contentView`, which was fine when a resize happened once every
        // few minutes and is not something to rely on now that a transition
        // resizes the window every frame.
        wrapper.autoresizingMask = [.width, .height]

        let container: NSView
        if NSWorkspace.shared.accessibilityDisplayShouldReduceTransparency {
            // Reduce-transparency users get a solid capsule.
            let plain = NSView(frame: bounds)
            plain.wantsLayer = true
            plain.layer?.backgroundColor = HUDPalette.plainBackground.cgColor
            plain.layer?.cornerRadius = radius
            plain.layer?.cornerCurve = .continuous
            // No border here: `HUDContentView` strokes the pill's edge itself,
            // and it does so on both material paths, so the panel keeps one
            // outline rather than two that disagree by half a point.
            plain.addSubview(wrapper)
            container = plain
        } else {
            let effect = NSGlassEffectView(frame: bounds)
            // `.regular`, not `.clear`: clear glass leans on the content behind
            // it for contrast, and we float over a white editor at 10:00 and a
            // black terminal at 10:01. Regular carries its own legibility.
            effect.style = .regular
            effect.cornerRadius = radius
            // The glass stays the same neutral dark in every state. The state's
            // colour lives on the status tile, its glyph and the one number it
            // belongs to — colouring the largest surface on screen as well made
            // the pill read as a muddy grey smear over a light backdrop instead
            // of raising its voice.
            effect.tintColor = nil
            // The header is explicit that only `contentView` is guaranteed to
            // sit inside the glass; arbitrary subviews have undefined z-order.
            effect.contentView = wrapper
            container = effect
        }

        // Placed by `positionShapes`, not by autoresizing: the pill takes what
        // the capsule leaves.
        container.autoresizingMask = []
        addSubview(container)
        return (container, wrapper)
    }

    func refreshMaterial() {
        guard let content else { return }
        embed(content, capsule: capsule)
    }

    /// Deferred to `HUDContentView`, which derives it from the same scale as
    /// everything else it draws. Three copies of a rounded-rect radius is how a
    /// clip ends up a point off the outline it is supposed to follow.
    ///
    /// Read from the *live* render state rather than recomputed from the
    /// model's scale: mid-transition the content already knows the answer, and
    /// deriving it a second time from a size the window has not finished
    /// reaching is how a clip ends up trailing its own outline.
    private var cornerRadius: CGFloat {
        (content as? HUDContentView)?.currentCornerRadius
            ?? HUDContentView.cornerRadius(scale: 20, size: bounds.size)
    }

    /// The capsule is pinned to the right edge at its own width and the pill
    /// fills the rest, so while the pill's width animates the capsule rides on
    /// its right edge. Without a capsule the pill is the whole bounds, exactly
    /// as before there was one.
    private func positionShapes() {
        let span = capsule?.span ?? 0
        glass?.frame = NSRect(x: 0, y: 0, width: max(0, bounds.width - span), height: bounds.height)
        setRadius(cornerRadius, of: glass, wrapper: wrapper)

        let showsCapsule = span > 0
        capsuleGlass?.isHidden = !showsCapsule
        if let capsule, showsCapsule {
            let width = capsule.fittingSize.width
            let frame = NSRect(x: bounds.width - width, y: 0, width: width, height: bounds.height)
            if capsuleGlass?.frame.size != frame.size { capsule.needsDisplay = true }
            capsuleGlass?.frame = frame
            setRadius(capsule.cornerRadius, of: capsuleGlass, wrapper: capsuleWrapper)
        }
    }

    private func setRadius(_ radius: CGFloat, of container: NSView?, wrapper: NSView?) {
        if let glass = container as? NSGlassEffectView {
            glass.cornerRadius = radius
        } else {
            container?.layer?.cornerRadius = radius
        }
        wrapper?.layer?.cornerRadius = radius
    }

    /// Synchronous with every `setFrame`, so a transition frame never paints
    /// the shapes at the previous frame's widths.
    override func resizeSubviews(withOldSize oldSize: NSSize) {
        super.resizeSubviews(withOldSize: oldSize)
        positionShapes()
    }

    override func layout() {
        super.layout()
        positionShapes()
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
        // A press that never moved is a click, and a click opens the app — the
        // way touching a notification banner does. It used to do nothing, on
        // the grounds that any click action was a mental model to build; but
        // "click the thing to open its app" is one every user already holds,
        // and the dwell still keeps a click on its way elsewhere from landing
        // here at all.
        //
        // Either way the gesture is reported as over. A click used to end
        // silently, which left the controller believing a drag was still in
        // progress: the pill could not be disarmed and stayed pinned up.
        if didDrag {
            panel.hudDelegate?.hudPanelDidEndDrag(panel)
        } else {
            panel.hudDelegate?.hudPanelDidClick(panel)
        }
        didDrag = false
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let panel else { return }
        panel.hudDelegate?.hudPanelDidRightClick(panel, with: event)
    }
}
