import Testing
import Foundation
@testable import Elapse

/// An excluded app in front is a break in progress: the counter stops at the
/// switch, input inside it proves nothing, and it ends a session by the same
/// threshold a quiet keyboard does.
@Suite("Excluded applications")
@MainActor
struct ExcludedAppTests {

    private let excluded = "com.example.Player"
    private let work = "com.example.Editor"

    private func harness() -> Harness {
        let h = Harness()
        h.engine.excludedBundleIDs = [excluded]
        h.frontmost.bundleID = work
        return h
    }

    /// Typing away inside the excluded app, a minute at a time.
    private func stayInExcluded(_ h: Harness, _ seconds: Double) {
        h.frontmost.bundleID = excluded
        h.observe(idleAfter: 0)                   // the switch itself
        h.work(seconds)
    }

    private func comeBack(_ h: Harness) {
        h.frontmost.bundleID = work
        h.step(1, idleAfter: 0)
    }

    @Test("A short visit credits nothing and keeps the session")
    func shortVisitKeepsSession() {
        let h = harness()
        h.work(600)
        stayInExcluded(h, 180)
        #expect(h.counters.continuousWorkSeconds == 600)

        comeBack(h)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.todayActiveSeconds == 600)
        #expect(h.counters.breaksToday == 0)
        #expect(h.events.all(.sessionEnded).isEmpty)
    }

    @Test("A visit as long as a break ends the session, however busy the keyboard")
    func longVisitEndsSession() {
        let h = harness()
        h.work(600)
        stayInExcluded(h, 360)
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.longestSessionToday == 600)
        #expect(h.counters.breaksToday == 1)

        comeBack(h)
        h.work(60)
        #expect(h.counters.continuousWorkSeconds == 60)
        #expect(h.counters.todayActiveSeconds == 660)
        #expect(h.events.all(.sessionEnded).count == 1)
    }

    /// The user is looking straight at the screen, so the pill speaks of a
    /// pause and then a break, never of a dark screen.
    @Test("The pill reads as a pause, then as a break")
    func presentationIsPauseThenBreak() {
        let h = harness()
        h.work(600)
        stayInExcluded(h, 60)
        #expect(h.snapshot.state == .shortIdle)

        h.work(60)
        #expect(h.presentation == .onBreak(.paused))

        h.work(181)
        #expect(h.presentation == .onBreak(.away))
        #expect(h.snapshot.state == .realBreak)
    }

    @Test("Any other app in front, or none known, counts as usual")
    func otherAppsCount() {
        let h = harness()
        h.work(300)
        h.frontmost.bundleID = "com.example.Other"
        h.work(300)
        h.frontmost.bundleID = nil
        h.work(300)
        #expect(h.counters.continuousWorkSeconds == 900)
    }

    @Test("Taking the app off the list lets the next input count again")
    func removingFromListResumes() {
        let h = harness()
        h.work(600)
        stayInExcluded(h, 60)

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
