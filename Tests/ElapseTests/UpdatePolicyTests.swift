import Testing
@testable import Elapse

/// The two rules that keep a self-updating app from costing a session: only the
/// shipping build updates itself, and it relaunches only when there is no
/// session left to interrupt.
@Suite("Update policies")
struct UpdatePolicyTests {

    // MARK: Start

    @Test("Only a Release build, outside tests and fast mode, runs the updater")
    func onlyTheShippingConfigurationStarts() {
        #expect(UpdaterStartPolicy.shouldStart(isRunningTests: false, isDebugBuild: false, isAccelerated: false))

        for tests in [false, true] {
            for debug in [false, true] {
                for fast in [false, true] where tests || debug || fast {
                    #expect(!UpdaterStartPolicy.shouldStart(isRunningTests: tests,
                                                           isDebugBuild: debug,
                                                           isAccelerated: fast),
                            "tests: \(tests), debug: \(debug), fast: \(fast)")
                }
            }
        }
    }

    /// The test host is a Debug build, so in this process both answers are no.
    @Test("This test process is a Debug build that may not update")
    @MainActor
    func thisProcessMayNotStart() {
        #expect(UpdaterStartPolicy.isDebugBuild)
        #expect(!UpdaterStartPolicy.shouldStart(isRunningTests: AppDelegate.isRunningTests,
                                                isDebugBuild: UpdaterStartPolicy.isDebugBuild,
                                                isAccelerated: StorageLocation.isAccelerated))
    }

    // MARK: Install

    /// Counts the installs a policy asks for.
    final class Installs {
        var count = 0
        func block() -> () -> Void { { self.count += 1 } }
    }

    @Test("A waiting update installs when a real break begins")
    func installsOnRealBreak() {
        var policy = UpdateInstallPolicy()
        let installs = Installs()
        policy.updateReady(install: installs.block(), currentState: .active)

        policy.activityChanged(.realBreak)

        #expect(installs.count == 1)
    }

    @Test("While the user works or only pauses, the update waits", arguments: [ActivityState.active, .shortIdle])
    func waitsOutsideABreak(state: ActivityState) {
        var policy = UpdateInstallPolicy()
        let installs = Installs()
        policy.updateReady(install: installs.block(), currentState: state)

        policy.activityChanged(state)
        policy.activityChanged(.active)
        policy.activityChanged(.shortIdle)

        #expect(installs.count == 0)
    }

    /// The engine reports changes only, so a break that started before the
    /// download finished is never announced again.
    @Test("An update arriving during a break installs at once")
    func installsAtOnceDuringABreak() {
        var policy = UpdateInstallPolicy()
        let installs = Installs()

        policy.updateReady(install: installs.block(), currentState: .realBreak)

        #expect(installs.count == 1)
    }

    @Test("With no update waiting, a break installs nothing")
    func nothingPendingNothingInstalled() {
        var policy = UpdateInstallPolicy()
        policy.activityChanged(.realBreak)
        policy.installNow()
        // The break and the request leave nothing behind: an update arriving
        // later, while the user works, still waits for its own break.
        let installs = Installs()
        policy.updateReady(install: installs.block(), currentState: .active)
        #expect(installs.count == 0)
    }

    /// A break's snapshot changes every second; the relaunch is asked for once.
    @Test("A break installs once, however many snapshots it produces")
    func installsOnlyOnce() {
        var policy = UpdateInstallPolicy()
        let installs = Installs()
        policy.updateReady(install: installs.block(), currentState: .active)

        policy.activityChanged(.realBreak)
        policy.activityChanged(.realBreak)
        policy.installNow()

        #expect(installs.count == 1)
    }

    @Test("Install now does not wait for a break")
    func installNowSkipsTheBreak() {
        var policy = UpdateInstallPolicy()
        let installs = Installs()
        policy.updateReady(install: installs.block(), currentState: .active)

        policy.installNow()

        #expect(installs.count == 1)
    }
}
