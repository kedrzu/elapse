import AppKit
import QuartzCore

/// The clock behind the pill's transitions: one display link, one `t`.
///
/// Split from both the view and the controller for two reasons. The schedule
/// can be driven by feeding it timestamps — no display link, no window, no run
/// loop — which is the same trick `HUDPeek` plays with wall time. And
/// `make hud-preview` compiles the view and the interpolator into a bundle-less
/// command-line tool; it has no business also compiling a display link.
///
/// The one hard guarantee: `onFinish` fires exactly once per `begin`, on every
/// path out. The pill must end up where it was going even if not a single
/// frame is ever delivered.
@MainActor
final class HUDTransition {

    /// Fires every frame with **linear** progress, 0…1. The easing lives with
    /// the renderer: the clock knows about time, the render state knows about
    /// feel, and keeping them apart is what lets the curve be changed in one
    /// place without touching anything that schedules.
    var onTick: ((CGFloat) -> Void)?
    var onFinish: (() -> Void)?

    var isRunning: Bool { link != nil }

    /// The arithmetic on its own: no clock, no view, no run loop, so a test can
    /// drive it with invented time. The same split `HUDPeek` makes.
    struct Schedule: Equatable, Sendable {
        let duration: CFTimeInterval
        private(set) var startedAt: CFTimeInterval?

        init(duration: CFTimeInterval) { self.duration = duration }

        /// Linear progress for a frame due at `timestamp`.
        ///
        /// The first call defines t = 0 against the display's own clock rather
        /// than against whenever `begin` happened to run. Progress is a
        /// function of elapsed time and never of how many frames have been
        /// delivered, so a dropped frame shortens the animation instead of
        /// stretching it — the difference between a hitch and a limp.
        mutating func progress(at timestamp: CFTimeInterval) -> CGFloat {
            guard duration > 0 else { return 1 }
            let start = startedAt ?? timestamp
            startedAt = start
            return CGFloat(min(max((timestamp - start) / duration, 0), 1))
        }
    }

    private weak var view: NSView?
    private var link: CADisplayLink?
    /// Belt and braces. A display link attached to an occluded window, a window
    /// on a sleeping display, or a link that is simply never serviced would
    /// otherwise strand the pill mid-transition — a half-drawn HUD that stays
    /// half-drawn is far worse than one that never animated at all.
    private var watchdog: DispatchSourceTimer?
    private var schedule: Schedule?

    init(view: NSView) {
        self.view = view
    }

    func begin(duration: CFTimeInterval) {
        // Tears down the previous clock *without* finishing it: a re-target is
        // a continuation, and settling the old transition here would snap the
        // pill to a state it is no longer heading for.
        stopClock()

        guard duration > 0, let view, view.window != nil else {
            // Nothing to animate on. Hand the caller its ending immediately.
            onFinish?()
            return
        }

        schedule = Schedule(duration: duration)

        let link = view.displayLink(target: self, selector: #selector(step(_:)))
        link.preferredFrameRateRange = CAFrameRateRange(minimum: 30, maximum: 120, preferred: 60)
        // `.common`, so a transition that starts while the pill's own context
        // menu is tracking does not freeze for the duration of the menu.
        link.add(to: .main, forMode: .common)
        self.link = link

        let watchdog = DispatchSource.makeTimerSource(queue: .main)
        watchdog.schedule(deadline: .now() + duration + 0.2, leeway: .milliseconds(50))
        watchdog.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.finish() }
        }
        self.watchdog = watchdog
        watchdog.resume()
    }

    /// Ends the transition now, invoking `onFinish` if one was running.
    func cancel() {
        guard link != nil || watchdog != nil else { return }
        finish()
    }

    func tick(at timestamp: CFTimeInterval) {
        guard var schedule else { return finish() }
        let progress = schedule.progress(at: timestamp)
        self.schedule = schedule
        onTick?(progress)
        if progress >= 1 { finish() }
    }

    /// `targetTimestamp` rather than `timestamp`: it is when the frame will
    /// actually be *shown*, so what lands on screen is in phase with the clock
    /// that drew it.
    @objc private func step(_ link: CADisplayLink) {
        tick(at: link.targetTimestamp)
    }

    private func stopClock() {
        link?.invalidate()
        link = nil
        watchdog?.cancel()
        watchdog = nil
        schedule = nil
    }

    private func finish() {
        stopClock()
        onFinish?()
    }
}
