import Testing
import Foundation
@testable import Elapse

/// An excluded app running is a pause from its launch and a break after the
/// pause threshold. Input while it runs proves nothing, the pill keeps off the
/// screen, and the break gets its summary once the app is quit.
@Suite("Excluded applications")
@MainActor
struct ExcludedAppTests {

    private let excluded = "com.example.Player"
    private let work = "com.example.Editor"

    private func harness() -> Harness {
        let h = Harness()
        h.engine.excludedBundleIDs = [excluded]
        h.running.bundleIDs = [work]
        return h
    }

    /// Typing away while the excluded app runs, a minute at a time.
    private func runExcluded(_ h: Harness, _ seconds: Double) {
        h.running.bundleIDs.insert(excluded)
        h.observe(idleAfter: 0)                   // the launch itself
        h.work(seconds)
    }

    private func quitExcluded(_ h: Harness) {
        h.running.bundleIDs.remove(excluded)
        h.step(1, idleAfter: 0)                   // ⌘Q
    }

    @Test("The counter stops at the launch, whatever the keyboard does")
    func counterStopsAtLaunch() {
        let h = harness()
        h.work(600)
        runExcluded(h, 90)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.snapshot.excludedAppRunning)
        #expect(h.snapshot.state == .shortIdle)
    }

    @Test("A run shorter than the pause threshold keeps the session and leaves nothing behind")
    func shortRunKeepsSession() {
        let h = harness()
        h.work(600)
        runExcluded(h, 90)

        quitExcluded(h)
        #expect(!h.snapshot.excludedAppRunning)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.todayActiveSeconds == 600)
        #expect(h.counters.breaksToday == 0)
        #expect(h.events.all(.sessionEnded).isEmpty)
        #expect(h.events.all(.breakStarted).isEmpty)
        #expect(!h.presentation.isBreak)

        h.work(60)
        #expect(h.counters.continuousWorkSeconds == 660)
    }

    /// The pause threshold, not the break one: the next episode started two
    /// minutes after the last must not leave a two-minute session between them.
    @Test("A run past the pause threshold ends the session")
    func longRunEndsSession() {
        let h = harness()
        h.work(600)
        runExcluded(h, 150)
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.longestSessionToday == 600)
        #expect(h.counters.breaksToday == 1)
        #expect(h.snapshot.state == .realBreak)

        quitExcluded(h)
        h.work(60)
        #expect(h.counters.continuousWorkSeconds == 60)
        #expect(h.counters.todayActiveSeconds == 660)
        #expect(h.events.all(.sessionEnded).count == 1)
    }

    /// The pill is the HUD's to hide; the presentation stays honest so the
    /// menu bar can go on counting the break.
    @Test("While it runs the break is published for the menu bar, flagged for the pill")
    func breakIsPublishedButFlagged() {
        let h = harness()
        h.work(3000)                              // the pill has been earned
        runExcluded(h, 0)
        #expect(h.snapshot.excludedAppRunning)
        #expect(h.presentation == .session)

        h.work(180)
        #expect(h.snapshot.excludedAppRunning)
        #expect(h.presentation == .onBreak(.away))
        #expect(h.snapshot.breakSeconds >= 180)
    }

    @Test("Quitting after a break shows how long it lasted, then gets out of the way")
    func quittingShowsTheBreak() {
        let h = harness()
        h.work(600)
        runExcluded(h, 1800)

        quitExcluded(h)
        #expect(h.presentation == .onBreak(.returned))
        #expect(h.snapshot.breakSeconds >= 1800)
        #expect(h.snapshot.sessionBeforeBreak == 600)

        h.work(Thresholds.default.breakLinger + 1, chunk: 1)
        #expect(!h.presentation.isBreak)
    }

    @Test("The log says the break was an excluded app's, and nothing more")
    func breakStartedCarriesTheReason() {
        let h = harness()
        h.work(600)
        runExcluded(h, 150)
        #expect(h.events.first(.breakStarted)?.reason == "excludedApp")

        let quiet = harness()
        quiet.work(600)
        quiet.step(400, idleAfter: 400)
        #expect(quiet.events.first(.breakStarted)?.reason == nil)
    }

    @Test("A minute cadence while only the menu bar is counting")
    func menuBarCadence() {
        let h = harness()
        h.engine.displayGranularity = 1
        h.work(600)
        runExcluded(h, 600)
        #expect(h.engine.suggestedInterval > 1)
    }

    @Test("Other apps running, or none at all, count as usual")
    func otherAppsCount() {
        let h = harness()
        h.work(300)
        h.running.bundleIDs = [work, "com.example.Other"]
        h.work(300)
        h.running.bundleIDs = []
        h.work(300)
        #expect(h.counters.continuousWorkSeconds == 900)
        #expect(!h.snapshot.excludedAppRunning)
    }

    @Test("Taking the app off the list lets the next input count again")
    func removingFromListResumes() {
        let h = harness()
        h.work(600)
        runExcluded(h, 60)

        h.engine.excludedBundleIDs = []
        h.step(1, idleAfter: 0)
        h.work(60)
        #expect(h.counters.continuousWorkSeconds == 660)
        #expect(h.counters.breaksToday == 0)
    }

    @Test("The list survives a round trip through the defaults")
    func settingsRoundTrip() {
        let suite = "dev.kedrzu.Elapse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }

        let settings = Settings(defaults: defaults)
        #expect(settings.excludedApps.isEmpty)

        settings.excludedApps = [ExcludedApp(bundleID: excluded, name: "Player")]
        #expect(Settings(defaults: defaults).excludedApps
                == [ExcludedApp(bundleID: excluded, name: "Player")])
        #expect(settings.excludedBundleIDs == [excluded])
    }
}
