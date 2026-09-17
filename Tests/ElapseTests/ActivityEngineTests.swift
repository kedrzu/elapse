import Testing
import Foundation
@testable import Elapse

@Suite("Activity engine")
@MainActor
struct ActivityEngineTests {

    // MARK: State machine

    @Test("Idle just under the pause threshold is still active")
    func activeBelowPause() {
        let h = Harness()
        h.step(119, idleAfter: 119)
        #expect(h.snapshot.state == .active)
        #expect(h.counters.continuousWorkSeconds == 119)
    }

    @Test("Crossing the pause threshold freezes the counter but keeps the session")
    func shortIdleFreezesCounter() {
        let h = Harness()
        h.step(119, idleAfter: 119)
        h.step(2, idleAfter: 121)
        #expect(h.snapshot.state == .shortIdle)
        #expect(h.counters.continuousWorkSeconds == 120)   // frozen at the grace limit
    }

    @Test("A real break resets the session but leaves the daily total alone")
    func realBreakResetsSessionOnly() {
        let h = Harness()
        h.step(119, idleAfter: 119)
        h.step(2, idleAfter: 121)
        h.step(180, idleAfter: 301)

        #expect(h.snapshot.state == .realBreak)
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.longestSessionToday == 120)
        #expect(h.counters.todayActiveSeconds == 120)      // untouched by the break
    }

    @Test("Returning within the break threshold resumes the same session")
    func shortIdleDoesNotResetSession() {
        let h = Harness()
        h.step(119, idleAfter: 119)
        h.step(2, idleAfter: 121)
        h.step(129, idleAfter: 250)      // still short idle
        h.step(1, idleAfter: 0)          // an input arrives
        #expect(h.snapshot.state == .active)
        #expect(h.counters.continuousWorkSeconds == 120)
        #expect(h.counters.breaksToday == 0)

        h.step(10, idleAfter: 0)
        #expect(h.counters.continuousWorkSeconds == 130)
    }

    @Test("A new session after a break starts from zero, dated to the first input")
    func newSessionStartsFromZero() {
        let h = Harness()
        h.work(600)
        h.step(400, idleAfter: 400)      // long enough to end the session
        #expect(h.counters.continuousWorkSeconds == 0)

        h.step(15, idleAfter: 15)        // came back 15 seconds ago
        #expect(abs(h.counters.continuousWorkSeconds - 15) < 1e-6)
    }

    @Test("One late tick spanning a whole break splits credit between the sessions")
    func lateTickSplitsAcrossBreak() {
        let h = Harness()
        h.work(600)
        // 400 seconds later, the last input was one second ago: a break began
        // and ended entirely inside this window.
        h.step(400, idleAfter: 1)

        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.longestSessionToday == 720)          // 600 + 120 of grace
        #expect(abs(h.counters.continuousWorkSeconds - 1) < 1e-6)
        #expect(abs(h.counters.todayActiveSeconds - 721) < 1e-6)
    }

    // MARK: Intensity

    @Test("The HUD stays hidden until the whisper threshold, then steps up")
    func intensityProgression() {
        let h = Harness()
        #expect(h.snapshot.intensity == .hidden)
        h.work(2399)
        #expect(h.snapshot.intensity == .hidden)
        h.work(1)
        #expect(h.snapshot.intensity == .whisper)
        h.work(300)
        #expect(h.snapshot.intensity == .normal)
        #expect(h.snapshot.shouldShowHUD)
        h.work(900)
        #expect(h.snapshot.intensity == .elevated)
        h.work(900)
        #expect(h.snapshot.intensity == .insistent)
    }

    // MARK: Absence

    @Test("A long sleep credits nothing and ends the session")
    func longSleepEndsSession() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(3600)
        h.engine.setAbsence(.systemSleep, false)

        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.todayActiveSeconds == 600)   // the sleep credited nothing
    }

    @Test("A short sleep credits nothing but keeps the session")
    func shortSleepKeepsSession() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(30)
        h.engine.setAbsence(.systemSleep, false)

        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.breaksToday == 0)
        #expect(h.counters.todayActiveSeconds == 600)
    }

    @Test("A locked screen ends the session without touching the daily total")
    func lockedScreenEndsSession() {
        let h = Harness()
        h.work(600)
        h.session.locked = true
        h.engine.tick()                  // notices the lock, credits nothing extra
        h.step(600, idleAfter: 0)        // password typing at the login window

        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.todayActiveSeconds == 600)
    }

    /// The regression test that matters most: the HID idle counter is
    /// system-wide, so another user typing on the same Mac reads as zero idle.
    /// Without the console guard, their work would be billed to us.
    @Test("Another user's typing is never credited to us")
    func fastUserSwitchingCreditsNothing() {
        let h = Harness()
        h.work(600)
        h.session.onConsole = false
        h.engine.tick()

        for _ in 0..<10 { h.step(60, idleAfter: 0) }    // idle 0 the whole time

        #expect(h.counters.todayActiveSeconds == 600)
        #expect(h.counters.continuousWorkSeconds == 0)

        h.session.onConsole = true
        h.engine.tick()
        #expect(h.counters.todayActiveSeconds == 600)
    }

    @Test("Resetting by hand clears the session without counting a break")
    func manualResetIsNotABreak() {
        let h = Harness()
        h.work(600)
        h.engine.resetSession()
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.breaksToday == 0)
        #expect(h.counters.longestSessionToday == 600)
    }

    // MARK: Day boundary

    @Test("A window straddling 4am splits the daily total and leaves the session alone")
    func dayRollover() {
        let h = Harness(wall: .local(2026, 9, 17, 3, 59, 50))
        #expect(h.counters.dayKey == "2026-09-16")

        h.step(20, idleAfter: 0)         // now 04:00:10

        #expect(h.counters.dayKey == "2026-09-17")
        #expect(abs(h.counters.todayActiveSeconds - 10) < 1e-6)   // only the part after 4am
        #expect(abs(h.counters.continuousWorkSeconds - 20) < 1e-6) // one session throughout
    }

    @Test("Working right up to 4am keeps the whole total on the old day")
    func beforeRollover() {
        let h = Harness(wall: .local(2026, 9, 17, 3, 0))
        h.work(600)
        #expect(h.counters.dayKey == "2026-09-16")
        #expect(h.counters.todayActiveSeconds == 600)
    }

    // MARK: Scheduling

    @Test("With nothing to show, the tick rate drops to once every fifteen seconds")
    func idleTickRateIsLazy() {
        let h = Harness()
        h.work(600)
        #expect(h.engine.suggestedInterval == 15)
    }

    @Test("The last wake before the HUD appears is timed to the exact second")
    func wakeIsPredicted() {
        let h = Harness()
        h.work(2395)                                  // five seconds short of whisper
        #expect(abs(h.engine.suggestedInterval - 5) < 1e-6)

        h.work(305)                                   // HUD is up now
        #expect(h.engine.suggestedInterval == 1)
    }
}
