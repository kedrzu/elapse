import Foundation

/// A self-rescheduling one-shot timer.
///
/// One-shot rather than repeating because the interval changes constantly: the
/// engine wants a tick a second while the HUD is up and one every fifteen while
/// it has nothing to say. Leeway is generous on purpose — letting the kernel
/// coalesce our wakeups with everyone else's is the largest single battery win
/// available to a background app that ticks all day.
@MainActor
final class TickScheduler {

    private var timer: DispatchSourceTimer?
    private let interval: () -> TimeInterval
    private let onTick: () -> Void

    init(interval: @escaping () -> TimeInterval, onTick: @escaping () -> Void) {
        self.interval = interval
        self.onTick = onTick
    }

    func start() {
        guard timer == nil else { return }
        schedule(after: 0)
    }

    func stop() {
        timer?.cancel()
        timer = nil
    }

    /// Tick immediately and reschedule. Used when a notification tells us
    /// something changed and waiting out the current interval would feel slow.
    func kick() {
        guard timer != nil else { return }
        fire()
    }

    /// Re-arm at the current interval without ticking. Used when something has
    /// changed what the *next* wakeup should be but there is nothing to
    /// recompute now — going to sleep with a one-second timer armed, say.
    func reschedule() {
        guard timer != nil else { return }
        schedule(after: interval())
    }

    /// Long waits go on the wall clock so that sleeping for an hour does not
    /// postpone them by an hour: `DispatchTime` deadlines are uptime-based and
    /// stand still while the machine is asleep. This is a latency choice and
    /// nothing more — wall deadlines are no more immune to an NTP step than
    /// uptime ones, so correctness stays where it belongs, in the engine's
    /// monotonic arithmetic.
    static func usesWallDeadline(for delay: TimeInterval) -> Bool { delay > 60 }

    private func fire() {
        onTick()
        schedule(after: interval())
    }

    private func schedule(after delay: TimeInterval) {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: .main)
        let d = max(0, delay)
        let leeway = DispatchTimeInterval.milliseconds(Int(min(15.0, max(0.1, d * 0.2)) * 1000))
        if TickScheduler.usesWallDeadline(for: d) {
            t.schedule(wallDeadline: .now() + d, leeway: leeway)
        } else {
            t.schedule(deadline: .now() + d, leeway: leeway)
        }
        t.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.fire() }
        }
        timer = t
        t.resume()
    }
}
