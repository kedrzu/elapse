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
    /// instance — Launch Services sends a reopen to the running process
    /// instead. Opening Settings here makes the affordance "to configure Elapse,
    /// open Elapse", which needs no ambient UI to discover.
    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        environment?.showSettings()
        return true
    }

    func applicationWillTerminate(_ notification: Notification) {
        environment?.stop()
    }

    func applicationSupportsSecureRestorableState(_ app: NSApplication) -> Bool { true }

    private static var isRunningTests: Bool {
        ProcessInfo.processInfo.environment["XCTestConfigurationFilePath"] != nil
    }
}
