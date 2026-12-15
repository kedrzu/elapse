import AppKit

/// Owns the pill: when it shows, how it feels to the mouse, and where it lives.
@MainActor
final class HUDController: NSObject, HUDPanelDelegate, NSMenuDelegate {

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
    /// How long a glance asked for by hand lasts.
    ///
    /// Longer than `peekGrace`, because this is the whole event rather than its
    /// tail: the user pressed ⌘Space, typed four letters and is now looking for
    /// the number. Short enough that it still reads as a glance — the pill goes
    /// away on its own and nothing has to be dismissed.
    private let flashDuration: TimeInterval = 4
    private let wakeAlphaBoost: Double = 0.15
    /// How long the pill takes to rearrange itself between states.
    ///
    /// Below about a quarter of a second a rearrangement of five elements over
    /// fifty points reads as a jump cut rather than as movement; much past half
    /// a second the eye starts *tracking* it, which is the one currency this
    /// app refuses to spend. A state change happens a handful of times a day,
    /// so it can afford to be legible.
    private let contentDuration: CFTimeInterval = 0.45
    /// How long the pill takes to arrive, and to leave. One number, and both
    /// the fade and the slide run on it.
    ///
    /// **This reverses the slow fade of §11.** That design gave the fade 1.2 s
    /// so the pill would "materialise rather than arrive", and put the slide on
    /// a separate, shorter curve. In use the two read as two events rather than
    /// one: on the way in the pill finished moving and then went on brightening
    /// at a standstill, and on the way out it slid, stopped, and only then
    /// faded the rest of the way. A movement whose parts finish at different
    /// times has no single gesture to read, and the result was reported —
    /// correctly — as wooden.
    ///
    /// So: one duration, one curve, one animation group, both properties. At
    /// 200 ms the arrival is over before it can become something to watch,
    /// which turns out to serve the original intent better than a long fade
    /// did — the pill stops asking for attention by being *brief*, not by
    /// being slow.
    private let presentationDuration: TimeInterval = 0.2

    /// How far the pill travels on its way in — one body-length.
    ///
    /// The first attempt used the resting inset, twelve points, and that was a
    /// guess that failed for a reason worth keeping: **there is no distance in
    /// twelve points for an eye to read a curve out of.** An ease-out only
    /// exists as a *change* of speed, and a change of speed needs room. Twelve
    /// points of it is indistinguishable from a jump, from a linear crawl, and
    /// from nothing at all — which is exactly how it was reported.
    ///
    /// The pill's height is the one dimension of it that never changes in any
    /// state, so "one body-length" is a unit this design already owns, and it
    /// is enough travel to read as arriving from somewhere.
    private var slideDistance: CGFloat { content.fittingSize.height }

    /// Beyond one body-length from every edge there is no edge to have come
    /// from, so the pill only fades. The same number as the travel, and that
    /// is the whole rule: if you are near enough to an edge to have come from
    /// it, you are within the distance you would cover getting here.
    private var edgeThreshold: CGFloat { slideDistance }

    /// Entering decelerates, leaving accelerates — the standard reading of
    /// something arriving versus something dismissed. Both properties of a
    /// presentation share one of these, which is what makes the fade and the
    /// slide one gesture instead of two.
    ///
    /// Not the named `.easeOut`: at (0, 0, 0.58, 1) it is too mild to register
    /// as a curve. Measured over 0.6 s it puts 28 % of the travel in the first
    /// sixth of the duration, against 48 % for this one — and the difference
    /// between those two is the difference between motion that has a shape and
    /// motion that reads as linear.
    private static let decelerate = CAMediaTimingFunction(controlPoints: 0, 0, 0.2, 1)
    private static let accelerate = CAMediaTimingFunction(controlPoints: 0.4, 0, 1, 1)
    /// The pill's alpha, in every state it has. Window alpha dims the *text* as
    /// much as the glass, so it is a poor lever for anything but "present" —
    /// at 0.7 the numbers wash out against their own backing. One value, then,
    /// and the hover boost on top of it.
    private let baseAlpha: Double = 0.95

    // MARK: State

    private let content = HUDContentView()
    /// The day's output, beside the pill in the same window.
    private let capsule = OutputCapsuleView()
    /// The last summary the poller published; nil while the integration is off.
    private var lastOutput: DailyOutputSummary?
    /// When a poll last succeeded, and whether the last one failed — what the
    /// capsule's age and grey are worked out from, against `wallClock`.
    private var outputLastSuccess: Date?
    private var outputFailing = false
    private let wallClock: any WallClock
    /// Readable from outside so a test can take the pill off screen the way
    /// AppKit can — behind this class's back. See `reassertIfStranded`.
    private(set) var panel: HUDPanel!
    private var placement: HUDPlacement
    private let settings: Settings

    private var isVisible = false
    private var presentation: HUDPresentation = .hidden

    /// Exactly one thing may move the window at a time. Two animations on one
    /// frame is how a pill snaps.
    private enum FrameOwner { case idle, presentation, transition, drag }
    private var frameOwner: FrameOwner = .idle
    private var transition: HUDTransition!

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

    /// A click on the pill: the window, on whichever page it showed last.
    var onRequestOpenWindow: (() -> Void)?
    var onRequestHistory: (() -> Void)?
    var onRequestSettings: (() -> Void)?
    var onRequestResetSession: (() -> Void)?
    var onRequestQuit: (() -> Void)?

    init(settings: Settings, wallClock: any WallClock = SystemWallClock()) {
        self.settings = settings
        self.wallClock = wallClock
        self.placement = settings.placement ?? .default(for: NSScreen.main)
        super.init()

        panel = HUDPanel(contentView: content, capsule: capsule)
        panel.hudDelegate = self
        panel.alphaValue = 0
        resizeToFit()

        // The two animations own different properties and never the same one:
        // this drives geometry and drawing, `show`/`hide`/hover drive alpha.
        // They overlap freely, and with a 1.2 s fade they will.
        transition = HUDTransition(view: content)
        transition.onTick = { [weak self] progress in self?.tick(progress) }
        transition.onFinish = { [weak self] in self?.transitionDidFinish() }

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
        // Settings reach the capsule this way too: the text size, the switch,
        // the lines.
        updateCapsule()

        // The latch holds through a break as well: the break belongs to the
        // session the user asked to be left alone about. It lifts when the
        // engine itself has nothing left to say. A peek outranks both it and
        // the threshold — see `HUDPeek`.
        let target = peek.presentation(for: snapshot.presentation,
                                       latched: hiddenUntilNextSession,
                                       excluded: snapshot.excludedAppRunning,
                                       at: now)
        if snapshot.presentation == .hidden { hiddenUntilNextSession = false }

        // Nothing is rebuilt on the way out. The pill takes most of a second
        // to fade, and swapping its contents mid-fade is a visible flicker at
        // the one moment nothing should be drawing the eye.
        if let model = builder.build(snapshot, presentation: target, formatter: formatter) {
            render(model)
        }

        setPresentation(target)
        reassertIfStranded()
    }

    /// The day's output as the poller last published it; nil while the
    /// integration is off. `lastSuccess` nil and not `failing` is a first poll
    /// still in flight.
    func applyOutput(_ summary: DailyOutputSummary?, lastSuccess: Date? = nil, failing: Bool = false) {
        lastOutput = summary
        outputLastSuccess = lastSuccess
        outputFailing = failing
        updateCapsule()
    }

    /// Called on every engine tick, so the age of stale numbers moves on — and
    /// fresh ones go grey — without waiting for a poll. Costs nothing on most
    /// ticks: the age in the model is rounded to what its text shows, so an
    /// unchanged model leaves the view and the window alone.
    func refreshOutputAge() {
        updateCapsule()
    }

    /// What the capsule shows: nothing unless the integration is on and has a
    /// summary to show.
    static func capsuleModel(_ summary: DailyOutputSummary?, enabled: Bool,
                             showLines: Bool, scale: CGFloat,
                             stale: OutputStaleness? = nil) -> OutputCapsuleModel? {
        guard enabled, let summary else { return nil }
        let today = summary.today
        return OutputCapsuleModel(landed: today.landed, landedNorm: summary.landedNorm,
                                  stacks: today.stacks, stacksNorm: summary.stacksNorm,
                                  openedPRs: today.openedPRs,
                                  added: today.landedAdded, deleted: today.landedDeleted,
                                  landedWithoutSize: today.landedWithoutSize,
                                  showLines: showLines, stale: stale, scale: scale)
    }

    /// A capsule that changed width resizes the window only when nothing else
    /// owns the frame: a transition reads the new width on its next tick, the
    /// entrance resizes when it lets go, and a drag when it ends.
    private func updateCapsule() {
        let model = HUDController.capsuleModel(lastOutput,
                                               enabled: settings.githubEnabled,
                                               showLines: settings.githubShowLines,
                                               scale: CGFloat(settings.fontSize),
                                               stale: OutputCapsule.staleness(lastSuccess: outputLastSuccess,
                                                                              failing: outputFailing,
                                                                              now: wallClock.now()))
        guard capsule.retarget(model) else { return }
        if frameOwner == .idle { resizeToFit() }
    }

    /// Re-derive the pill from the last snapshot the engine handed over.
    ///
    /// `apply` is the engine's way in. This is the way in for everything that
    /// changes the rule rather than the numbers, and which therefore has no
    /// snapshot of its own to offer — during a break the counters are frozen and
    /// `onChange` may not fire for minutes.
    private func refresh() { apply(lastSnapshot, formatter: lastFormatter) }

    /// The composition. One setting reaches it: everything in the pill is a
    /// ratio of the counter's size.
    private var builder: HUDModel {
        HUDModel(scale: CGFloat(settings.fontSize))
    }

    private func render(_ model: HUDContentView.Model) {
        // `false` is the once-a-second path: the view has already scheduled the
        // only redraw this needs, and no window is touched at all.
        guard content.retarget(model) else { return }
        guard canInterpolate else {
            content.settle()
            resizeToFit()
            return
        }
        frameOwner = .transition
        transition.begin(duration: contentDuration)
    }

    /// Whether the change that was just armed may animate.
    ///
    /// Hidden: nobody is looking. Someone else owns the frame: a second
    /// animation on it is a guaranteed snap — during the entrance the pill is
    /// still under 60 % alpha and arriving, and during a drag the user has a
    /// pointer on a window that must not move by itself. A scale change: a size
    /// slider that lags its own thumb feels broken. Reduce Motion, and the
    /// app's own reduce-effects switch, because motion is an effect.
    private var canInterpolate: Bool {
        isVisible
            && frameOwner == .idle
            && !content.lastChangeMovedScale
            && !prefersReducedMotion
    }

    private var prefersReducedMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// One tick, one commit: the size the content will be drawn at and the size
    /// of the window it is drawn into are decided together and painted once.
    /// Anything less and the two disagree for a frame, which is the single
    /// failure mode `HUDContentView` is arranged to prevent.
    private func tick(_ progress: CGFloat) {
        // Implicit layer actions off for the whole frame. `NSGlassEffectView`'s
        // corner radius and the wrapper's each install their own quarter-second
        // animation when set, so without this the clip visibly trails the
        // window it is supposed to be clipping.
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        defer { CATransaction.commit() }

        let size = panelSize(pill: content.advance(to: HUDEasing.easeInOut(progress)))
        // Grown from the stored anchor, exactly as `resizeToFit` does, and set
        // directly rather than through `animator()`.
        panel.setFrame(placement.frame(for: size), display: false)
        panel.displayIfNeeded()
    }

    /// Unconditional, and not reliant on the last frame having arrived: the
    /// watchdog and `cancel()` come through here too.
    private func transitionDidFinish() {
        content.settle()
        panel.setFrame(placement.frame(for: fittingSize), display: true)
        if frameOwner == .transition { frameOwner = .idle }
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

    /// The direction the pill travels on its way in — and, reversed, on its way
    /// out. Empty when it is parked too far from every edge for a slide to mean
    /// anything, in which case the fade carries the whole arrival.
    private func slideOffset(for frame: NSRect) -> NSSize {
        guard !prefersReducedMotion else { return .zero }
        return HUDPlacement.entryOffset(for: frame,
                                        in: placement.screen?.visibleFrame ?? frame,
                                        distance: slideDistance,
                                        threshold: edgeThreshold)
    }

    private func show() {
        guard !isVisible else { return }
        // Any rearrangement in flight lands now, so the geometry the entrance
        // is computed from is the geometry the pill actually has.
        transition.cancel()
        isVisible = true
        dwellSuppressed = pointerIsInside()
        frameOwner = .presentation

        let target = placement.frame(for: fittingSize)
        let offset = slideOffset(for: target)

        panel.alphaValue = 0
        panel.setFrame(target.offsetBy(dx: offset.width, dy: offset.height), display: false)
        panel.present()

        // One group, both properties: same start, same duration, same curve.
        // Two groups is what made this read as two events — see
        // `presentationDuration`.
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = presentationDuration
            ctx.timingFunction = HUDController.decelerate
            panel.animator().alphaValue = displayAlpha
            // `setFrame(_:display:)`, never `setFrameOrigin(_:)`.
            //
            // `frame` is an animatable window property; `frameOrigin` is not,
            // and the animator proxy does not complain — it silently drops the
            // call, leaving the window parked at its starting offset until
            // something else resets the frame. Measured, not guessed: through
            // the proxy, `setFrameOrigin` held y at 412 for the full duration
            // while `setFrame` walked it 412 → 400. The two-point drift this
            // replaced went through the origin too, which is why nobody ever
            // saw it move.
            if offset != .zero { panel.animator().setFrame(target, display: true) }
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated { self?.releaseFrame() }
        })
        startHoverPolling()
    }

    /// The entrance is over. Anything that changed while it ran was applied
    /// instantly rather than animated, so the window may be a few points out.
    private func releaseFrame() {
        guard frameOwner == .presentation else { return }
        frameOwner = .idle
        guard isVisible else { return }
        resizeToFit()
    }

    private func hide() {
        guard isVisible else { return }
        // Zero grace, and before `setInteractive`: there is about to be no pill
        // for the pointer to be on, and the release inside `setInteractive`
        // would start a three-second peek that the next tick reads as "show",
        // putting the pill back the instant it finished leaving.
        peek.release(.hover, at: now, grace: 0)
        transition.cancel()
        isVisible = false
        stopHoverPolling()
        setInteractive(false)
        frameOwner = .presentation

        let resting = placement.frame(for: fittingSize)
        let offset = slideOffset(for: resting)

        // One group again, mirroring `show`: the pill dims and leaves as a
        // single movement, and both halves are finished at the same instant.
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = presentationDuration
            ctx.timingFunction = HUDController.accelerate
            panel.animator().alphaValue = 0
            if offset != .zero {
                panel.animator().setFrame(resting.offsetBy(dx: offset.width, dy: offset.height),
                                          display: true)
            }
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.isVisible else { return }
                self.panel.orderOut(nil)
                // Back to the resting frame. The next `show` — and any
                // `reanchor` in between — must start from a clean origin, not
                // from one body-length into a departure.
                self.panel.setFrame(self.placement.frame(for: self.fittingSize),
                                    display: false)
                self.frameOwner = .idle
            }
        })
    }

    /// Put the pill back if it is meant to be on screen and is not.
    ///
    /// `show` and `hide` are guarded by `isVisible`, which is what this class
    /// last *decided*, not what the window is doing. When the two come apart
    /// the flag goes on saying "showing" for the rest of the run, and every way
    /// back in is disarmed by the same stale belief: the threshold has already
    /// fired and cannot fire twice, a peek finds the presentation unchanged,
    /// and `show` returns at its first line. Seen in use, twice, as a pill that
    /// went missing mid-session with the counters underneath it correct.
    ///
    /// There are two ways for them to come apart, and AppKit can only see one.
    ///
    /// **Ordered out behind our back.** `panel.isVisible` is false, and ordering
    /// it front again is the whole repair.
    ///
    /// **Ordered in, but nowhere.** The one actually caught on the live machine.
    /// With a single external display, the display going dark reads to macOS
    /// as the display going away, and every Space on it is torn down and
    /// rebuilt. A panel that was ordered out at the time — the pill between
    /// sessions, which is most of the day — comes back belonging to no Space at
    /// all. The next `orderFrontRegardless()` then succeeds as far as AppKit is
    /// concerned (`isVisible` true, alpha where it was put, frame tracking the
    /// content) while the window server draws it on none of them. So the
    /// window server is asked, not AppKit — see `windowServerShowsPanel`.
    ///
    /// That window cannot be talked back onto a Space it has forgotten, so it
    /// is replaced: a fresh panel joins every Space the way the first one did
    /// at launch. Not on first sight, because the window server reports an
    /// order-front a moment after AppKit does, and a pill that has just been
    /// presented would otherwise be rebuilt on its way in.
    ///
    /// Deliberately without the entrance, in both cases: the pill was already
    /// supposed to be there, and sliding it in would announce an arrival that
    /// is really a repair.
    private func reassertIfStranded() {
        guard isVisible else { strandedSince = nil; return }

        if !panel.isVisible {
            strandedSince = nil
            restoreInPlace()
            return
        }

        guard !windowServerShowsPanel(panel) else { strandedSince = nil; return }
        // No display, no Space for a new window to join either: it would be
        // born exactly as lost as the one it replaced. Wait for one to exist.
        guard !NSScreen.screens.isEmpty else { strandedSince = nil; return }
        guard let since = strandedSince else { strandedSince = now; return }
        guard now - since >= strandedGrace else { return }

        strandedSince = nil
        rebuildPanel()
        restoreInPlace()
    }

    /// How long the window server may disagree with AppKit before the panel is
    /// written off. Comfortably longer than an order-front takes to land, and
    /// short against a pill that is otherwise gone for the rest of the day.
    var strandedGrace: TimeInterval = 2
    private var strandedSince: Double?

    /// Whether the window server is actually drawing the panel on the current
    /// Space. Replaceable so a test can play the part of a window server that
    /// has lost the pill, which no public API can bring about on purpose.
    var windowServerShowsPanel: (NSWindow) -> Bool = { window in
        guard window.windowNumber > 0 else { return false }
        // The array holds raw window IDs, not objects — `CGWindowID`s smuggled
        // through pointer-sized slots. An array of `NSNumber` is accepted
        // without complaint and silently describes nothing.
        var id = UnsafeRawPointer(bitPattern: UInt(window.windowNumber))
        guard let ids = CFArrayCreate(nil, &id, 1, nil),
              let info = CGWindowListCreateDescriptionFromArray(ids) as? [[String: Any]]
        else { return false }
        return info.first?[kCGWindowIsOnscreen as String] as? Bool ?? false
    }

    private func restoreInPlace() {
        panel.setFrame(placement.frame(for: fittingSize), display: false)
        panel.alphaValue = displayAlpha
        panel.present()
    }

    /// A new window around the same content. The content view is moved rather
    /// than rebuilt, so the pill keeps its model and its layout, and nothing
    /// above this class learns that the window changed.
    private func rebuildPanel() {
        transition.cancel()
        let old = panel
        old?.hudDelegate = nil
        old?.orderOut(nil)
        panel = HUDPanel(contentView: content, capsule: capsule)
        panel.hudDelegate = self
        panel.ignoresMouseEvents = !isInteractive
        refreshMaterial()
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

    /// The settings window opened or closed; a menu popped up or went away.
    func setPeek(_ reason: HUDPeek.Reason, held: Bool) {
        holdPeek(reason, held)
        refresh()
    }

    /// Show the pill for a few seconds because the user asked for it in as many
    /// words — by launching Elapse while Elapse is already running.
    func flash() {
        let wasActive = peek.isActive(at: now)
        peek.flash(at: now, duration: flashDuration)
        armPeekTimer()
        refresh()
        if peek.isActive(at: now) != wasActive { onPeekChanged?() }
    }

    /// The peek state and its timer, and nothing else.
    ///
    /// Split out from `setPeek` for the hover hold, which is taken from inside
    /// `setInteractive` — itself reachable from `hide()`, which `refresh()` can
    /// call. Re-entering `apply` from there is a loop; and hover has nothing to
    /// re-derive anyway, since the only pill a pointer can rest on is one that is
    /// already on screen.
    private func holdPeek(_ reason: HUDPeek.Reason, _ held: Bool) {
        let wasActive = peek.isActive(at: now)
        if held {
            peek.hold(reason)
        } else {
            peek.release(reason, at: now, grace: peekGrace)
        }
        armPeekTimer()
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

        // A pill under the pointer does not leave. Hung on the dwell rather than
        // on bare position, so that `dwellSuppressed` — the pill arriving under a
        // pointer that happens to be parked there — cannot pin it up all day.
        holdPeek(.hover, active)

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

    /// The window's size for a pill of `pill`'s size: the pill alone, or the
    /// pill, the gap and the capsule. Every frame this class sets goes
    /// through here, so anchoring, the entrance, the drag and the hover all
    /// see one shape.
    private func panelSize(pill: NSSize) -> NSSize {
        OutputCapsule.panelSize(pill: pill, capsuleSpan: capsule.span)
    }

    /// Where the panel is *going*: the pill's target size plus the capsule.
    private var fittingSize: NSSize { panelSize(pill: content.fittingSize) }

    /// Always instant. There is exactly one authority for animated geometry in
    /// this class and it is `tick`; a second one is how a pill ends up being
    /// pulled toward two different frames at once.
    ///
    /// Grown from the stored anchor, so the edge — or the midline — the user
    /// parked the pill against is the one thing a resize cannot move.
    private func resizeToFit() {
        let frame = placement.frame(for: fittingSize)
        guard frame != panel.frame else { return }
        panel.setFrame(frame, display: true)
    }

    /// A display was added, removed or reconfigured. Re-resolve the anchor; if
    /// the stored screen is gone, `HUDPlacement.screen` falls back to the main
    /// one while keeping the same anchor and offsets.
    private func reanchor() {
        transition.cancel()
        panel.setFrame(placement.frame(for: fittingSize), display: true)
    }

    func resetPosition() {
        placement = .default(for: NSScreen.main)
        settings.placement = placement
        reanchor()
    }

    // MARK: HUDPanelDelegate

    func hudPanelDidBeginDrag(_ panel: HUDPanel, at point: NSPoint) {
        // Settle first, and hold the frame for the duration. A window that
        // animates itself out from under the pointer is simply wrong — and
        // `hudPanelDidEndDrag` reads `panel.frame` to derive the stored anchor,
        // so a slide in flight there would silently park the pill twelve points
        // away from where the user dropped it.
        transition.cancel()
        frameOwner = .drag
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
        endGesture()
        guard let screen = NSScreen.screens.first(where: { $0.frame.intersects(panel.frame) })
                ?? NSScreen.main else { return }
        placement = HUDPlacement.from(frame: panel.frame, on: screen)
        settings.placement = placement
        // The capsule changed under the drag; only now may the window follow.
        if panel.frame.size != fittingSize { resizeToFit() }
    }

    /// A press that never moved. Nothing to store — the pill has not gone
    /// anywhere — but the press began a drag as far as this class knows, and
    /// that has to be closed before anything else happens.
    func hudPanelDidClick(_ panel: HUDPanel) {
        endGesture()
        if panel.frame.size != fittingSize { resizeToFit() }
        onRequestOpenWindow?()
    }

    /// Everything `hudPanelDidBeginDrag` took, given back. Shared by a drag and
    /// a click because both start as the same press: left behind, a stale
    /// `dragMouseStart` stops `pollHover` from ever disarming the pill — and
    /// with it the hover hold that keeps the pill on screen — and a stale
    /// `.drag` owner blocks every transition after it.
    private func endGesture() {
        dragMouseStart = nil
        dragFrameStart = nil
        if frameOwner == .drag { frameOwner = .idle }
        if isInteractive { NSCursor.openHand.set() }
    }

    /// The same words as the menu bar item's menu, and the window's two pages
    /// first — the pill is as much a way into the app as the menu bar is.
    func hudPanelDidRightClick(_ panel: HUDPanel, with event: NSEvent) {
        let menu = NSMenu()
        menu.delegate = self
        let header = NSMenuItem(title: content.accessibilityValue() as? String ?? "Elapse",
                                action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)
        menu.addItem(.separator())
        menu.addItem(withTitle: MenuBarStrings.history,
                     action: #selector(menuHistory), keyEquivalent: "").target = self
        menu.addItem(withTitle: MenuBarStrings.settings,
                     action: #selector(menuSettings), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: MenuBarStrings.hideUntilNextSession,
                     action: #selector(menuHide), keyEquivalent: "").target = self
        menu.addItem(withTitle: MenuBarStrings.resetSession,
                     action: #selector(menuResetSession), keyEquivalent: "").target = self
        menu.addItem(withTitle: MenuBarStrings.resetPosition,
                     action: #selector(menuResetPosition), keyEquivalent: "").target = self
        menu.addItem(.separator())
        menu.addItem(withTitle: MenuBarStrings.quit,
                     action: #selector(menuQuit), keyEquivalent: "").target = self
        // Before `popUp`, not from `menuWillOpen`: the hold has to be down
        // before tracking starts, or a peek timer landing in between takes the
        // pill out from under an open menu — which is the bug this fixes.
        setPeek(.contextMenu, held: true)
        menu.popUp(positioning: nil, at: event.locationInWindow, in: panel.contentView)
    }

    /// The release, paired with the hold taken before `popUp`. A delegate rather
    /// than a line after it, because an item's action is not guaranteed to have
    /// run by the time tracking returns — and one of the items is "Hide Until
    /// Next Session", whose `releaseAll()` this must not undo. It cannot: the
    /// release of a reason nobody holds is a no-op.
    func menuDidClose(_ menu: NSMenu) {
        setPeek(.contextMenu, held: false)
    }

    @objc private func menuHide() { hideUntilNextSession() }
    @objc private func menuResetSession() { onRequestResetSession?() }
    @objc private func menuResetPosition() { resetPosition() }
    @objc private func menuHistory() { onRequestHistory?() }
    @objc private func menuSettings() { onRequestSettings?() }
    @objc private func menuQuit() { onRequestQuit?() }

    /// Called when the reduce-effects setting changes, and when the system's
    /// own accessibility display options do.
    func refreshMaterial() {
        transition.cancel()
        panel.glassHost?.refreshMaterial()
        content.invalidateSymbols()
        capsule.invalidateSymbols()
        resizeToFit()
    }
}
