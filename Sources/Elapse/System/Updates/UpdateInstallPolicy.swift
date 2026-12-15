import Foundation

/// When a downloaded update may install itself.
///
/// Installing means relaunching, and a relaunch in the middle of a session costs
/// a restart the user did not ask for while they are counting on the counter.
/// During a real break the session is already over — the engine closed it when
/// the break began — so nothing is lost but a pill nobody is looking at. That is
/// the only moment an update installs on its own; otherwise it waits, and if no
/// break comes first, Sparkle installs it at quit.
///
/// The install itself is Sparkle's block, which quits the app with an ordinary
/// terminate, so the restart takes the same path as any quit:
/// `applicationWillTerminate` → `appStopped` in the event log → a state write.
struct UpdateInstallPolicy {

    /// The block that installs and relaunches, while an update is waiting.
    private var pendingInstall: (() -> Void)?

    /// An update is ready. If the user is already on a break it goes now: the
    /// engine only reports *changes*, so a break that began before the download
    /// finished would otherwise never be announced to us.
    mutating func updateReady(install: @escaping () -> Void, currentState: ActivityState) {
        pendingInstall = install
        activityChanged(currentState)
    }

    /// Called with every engine snapshot. Installs at most once: the snapshot
    /// changes every second during a break, and a relaunch already under way
    /// needs no second request.
    mutating func activityChanged(_ state: ActivityState) {
        guard state == .realBreak else { return }
        fire()
    }

    /// The user asked for it — no break required.
    mutating func installNow() {
        fire()
    }

    private mutating func fire() {
        guard let install = pendingInstall else { return }
        pendingInstall = nil
        install()
    }
}
