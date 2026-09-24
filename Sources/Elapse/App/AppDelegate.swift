import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var environment: AppEnvironment?

    func applicationDidFinishLaunching(_ notification: Notification) {
        // The unit-test bundle is hosted by this app, so `make test` launches it
        // for real. Building the environment then would point a second instance
        // at the live state file and event log, and the log is what now decides
        // whether a session survives a restart — a stray start/stop pair in it is
        // not harmless. Tests construct whatever they need themselves.
        guard !Self.isRunningTests else { return }

        let environment = AppEnvironment()
        self.environment = environment
        environment.start()
    }

    /// Elapse has no Dock icon, so a second launch cannot create a second
    /// instance — Launch Services sends a reopen to the running process instead.
    ///
    /// This used to open Settings, on the theory that "to configure Elapse, open
    /// Elapse" is an affordance needing no ambient UI to discover. In use it
    /// answers the wrong question: ⌘Space, four letters and Return is how you ask
    /// *how long have I been at this*, not how you go and change a threshold.
    /// Settings keep the two routes that are actually reached for — the menu bar
    /// item and a right-click on the pill — and a reopen raises the pill for a few
    /// seconds instead.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        environment?.flashHUD()
        return true
    }

    /// The app menu's two items. ⌘, always lands on Settings, from either page.
    @objc func showSettingsWindow(_ sender: Any?) {
        environment?.showWindow(.settings)
    }

    @objc func showHistoryWindow(_ sender: Any?) {
        environment?.showWindow(.history)
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment?.stop()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
