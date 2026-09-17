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

    private func fire() {
        onTick()
        schedule(after: interval())
    }

    private func schedule(after delay: TimeInterval) {
        timer?.cancel()
        let t = DispatchSource.makeTimerSource(queue: .main)
        let leeway = min(5.0, max(0.1, delay * 0.2))
        t.schedule(deadline: .now() + max(0, delay), leeway: .milliseconds(Int(leeway * 1000)))
        t.setEventHandler { [weak self] in
            MainActor.assumeIsolated { self?.fire() }
        }
        timer = t
        t.resume()
    }
}
