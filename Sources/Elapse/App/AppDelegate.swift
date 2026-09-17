import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {

    private var environment: AppEnvironment?

    func applicationDidFinishLaunching(_ notification: Notification) {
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
}
