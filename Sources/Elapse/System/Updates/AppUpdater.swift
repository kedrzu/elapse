import AppKit
import Sparkle

/// Sparkle, held to Elapse's terms. The only file that imports it.
///
/// Checks and downloads run unattended (`SUEnableAutomaticChecks`,
/// `SUAutomaticallyUpdate` in Info.plist). What this type adds is *when* the
/// result lands: never in front of the user and never mid-session.
///
/// - A scheduled check never opens a window — the delegate claims the showing
///   of scheduled updates and then shows nothing; `status` carries the news.
///   A check the user asked for keeps Sparkle's standard window.
/// - A downloaded update installs in the next real break (`UpdateInstallPolicy`),
///   on request, or at quit. Sparkle's installer quits the app with a normal
///   terminate, so the restart goes through `applicationWillTerminate` like any
///   other quit; nothing here kills or exits the process itself.
@MainActor
final class AppUpdater: NSObject {

    private(set) var status: UpdateStatus = .idle(lastChecked: nil) {
        didSet { if status != oldValue { onStatusChange?(status) } }
    }

    var onStatusChange: ((UpdateStatus) -> Void)?

    /// `false` when `UpdaterStartPolicy` kept the updater off; the UI can say so
    /// rather than offer a button that does nothing.
    var isEnabled: Bool { controller != nil }

    private var controller: SPUStandardUpdaterController?
    private var installPolicy = UpdateInstallPolicy()
    private let currentState: () -> ActivityState

    /// - Parameter currentState: the engine's state now, for an update that
    ///   arrives during a break already under way.
    init(start: Bool, currentState: @escaping () -> ActivityState) {
        self.currentState = currentState
        super.init()
        // Not even constructed when it may not start: an idle controller still
        // reads defaults and owns a user driver, and there is nothing to gain.
        guard start else { return }
        controller = SPUStandardUpdaterController(startingUpdater: true,
                                                  updaterDelegate: self,
                                                  userDriverDelegate: self)
    }

    /// Fed every engine snapshot's state.
    func activityChanged(_ state: ActivityState) {
        installPolicy.activityChanged(state)
    }

    /// A check the user asked for: Sparkle's own window, with its progress and
    /// its answer.
    func checkForUpdates() {
        controller?.checkForUpdates(nil)
    }

    /// Install the waiting update and relaunch, without waiting for a break.
    func installNow() {
        installPolicy.installNow()
    }
}

// MARK: - SPUUpdaterDelegate

extension AppUpdater: SPUUpdaterDelegate {

    /// The one call made before every check, scheduled or not — so the one
    /// place a check is known to have started.
    func updater(_ updater: SPUUpdater, mayPerform updateCheck: SPUUpdateCheck) throws {
        if case .ready = status { return }
        status = .checking
    }

    func updaterDidNotFindUpdate(_ updater: SPUUpdater, error: any Error) {
        status = .idle(lastChecked: Date())
    }

    func updater(_ updater: SPUUpdater,
                 willInstallUpdateOnQuit item: SUAppcastItem,
                 immediateInstallationBlock immediateInstallHandler: @escaping () -> Void) -> Bool {
        status = .ready(version: item.displayVersionString)
        installPolicy.updateReady(install: immediateInstallHandler, currentState: currentState())
        return true
    }

    func updater(_ updater: SPUUpdater, didAbortWithError error: any Error) {
        status = Self.isNoUpdate(error) ? .idle(lastChecked: Date()) : .failed
    }

    func updater(_ updater: SPUUpdater,
                 didFinishUpdateCycleFor updateCheck: SPUUpdateCheck,
                 error: (any Error)?) {
        // Only settles a cycle nothing else has: `.ready` outlives the cycle
        // until the install, and an error was already reported by the abort.
        guard status == .checking else { return }
        if let error, !Self.isNoUpdate(error) {
            status = .failed
        } else {
            status = .idle(lastChecked: Date())
        }
    }

    /// Sparkle reports "you are up to date" as an error.
    private static func isNoUpdate(_ error: any Error) -> Bool {
        let error = error as NSError
        return error.domain == SUSparkleErrorDomain && error.code == Int(SUError.noUpdateError.rawValue)
    }
}

// MARK: - SPUStandardUserDriverDelegate

/// Gentle reminders, in their gentlest form: the delegate takes over showing
/// scheduled updates and shows nothing, since an automatic download is already
/// on its way and installs in a break. Both answers are constants, so they need
/// no isolation — Sparkle's protocol declares none.
extension AppUpdater: SPUStandardUserDriverDelegate {

    nonisolated var supportsGentleScheduledUpdateReminders: Bool { true }

    nonisolated func standardUserDriverShouldHandleShowingScheduledUpdate(
        _ update: SUAppcastItem,
        andInImmediateFocus immediateFocus: Bool
    ) -> Bool {
        false
    }
}
