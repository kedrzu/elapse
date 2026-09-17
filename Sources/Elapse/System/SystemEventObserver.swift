import AppKit
import Foundation

/// Translates the system's notifications into absence transitions.
///
/// Anything that tells us the user cannot possibly be working goes through
/// `ActivityEngine.setAbsence`, so the engine never has to reason about an
/// interval it could not observe.
@MainActor
final class SystemEventObserver {

    private let engine: ActivityEngine
    private let scheduler: TickScheduler
    private let onFlushNeeded: () -> Void
    private var tokens: [any NSObjectProtocol] = []

    init(engine: ActivityEngine, scheduler: TickScheduler, onFlushNeeded: @escaping () -> Void) {
        self.engine = engine
        self.scheduler = scheduler
        self.onFlushNeeded = onFlushNeeded
    }

    func start() {
        let workspace = NSWorkspace.shared.notificationCenter

        observe(workspace, NSWorkspace.willSleepNotification) { [weak self] in
            self?.engine.setAbsence(.systemSleep, true)
            self?.onFlushNeeded()
        }
        observe(workspace, NSWorkspace.didWakeNotification) { [weak self] in
            self?.engine.setAbsence(.systemSleep, false)
            self?.scheduler.kick()
        }

        // A dark screen means nobody is working. Plain idle logic would catch
        // this within five minutes anyway; handling it explicitly makes the
        // first five minutes correct too, in the conservative direction.
        observe(workspace, NSWorkspace.screensDidSleepNotification) { [weak self] in
            self?.engine.setAbsence(.displaySleep, true)
            self?.onFlushNeeded()
        }
        observe(workspace, NSWorkspace.screensDidWakeNotification) { [weak self] in
            self?.engine.setAbsence(.displaySleep, false)
            self?.scheduler.kick()
        }

        // Not optional: the idle counter is system-wide, so without this the
        // other user's typing would be credited to us.
        observe(workspace, NSWorkspace.sessionDidResignActiveNotification) { [weak self] in
            self?.engine.setAbsence(.userSwitched, true)
            self?.onFlushNeeded()
        }
        observe(workspace, NSWorkspace.sessionDidBecomeActiveNotification) { [weak self] in
            self?.engine.setAbsence(.userSwitched, false)
            self?.scheduler.kick()
        }

        observe(workspace, NSWorkspace.willPowerOffNotification) { [weak self] in
            self?.onFlushNeeded()
        }

        // Screen lock: these are undocumented and have moved around between
        // releases, so they are only a nudge to tick now. The session
        // dictionary, polled every tick, remains the source of truth.
        let distributed = DistributedNotificationCenter.default()
        for name in ["com.apple.screenIsLocked", "com.apple.screenIsUnlocked"] {
            observe(distributed, Notification.Name(name)) { [weak self] in
                self?.scheduler.kick()
            }
        }

        // Clock and timezone steps cannot corrupt the counters — those are
        // monotonic — but they can move the day boundary, so re-evaluate.
        for name in [Notification.Name.NSSystemClockDidChange,
                     Notification.Name.NSSystemTimeZoneDidChange] {
            observe(NotificationCenter.default, name) { [weak self] in
                self?.scheduler.kick()
            }
        }
    }

    func stop() {
        for token in tokens {
            NotificationCenter.default.removeObserver(token)
            NSWorkspace.shared.notificationCenter.removeObserver(token)
            DistributedNotificationCenter.default().removeObserver(token)
        }
        tokens.removeAll()
    }

    private func observe(_ center: NotificationCenter, _ name: Notification.Name,
                         _ handler: @escaping @MainActor () -> Void) {
        let token = center.addObserver(forName: name, object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { handler() }
        }
        tokens.append(token)
    }
}
