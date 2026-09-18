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

    @Test("An absence freezes the counter but is not a break until the threshold")
    func absenceFreezesButDoesNotBreakBeforeThreshold() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.displaySleep, true)      // the lid comes down
        h.skip(299)
        h.idle.idle = 299                             // nothing was touched meanwhile
        h.engine.tick()

        #expect(h.snapshot.state == .shortIdle)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.breaksToday == 0)
    }

    @Test("An absence becomes a real break once it has run as long as one")
    func absenceBecomesRealBreakAtThreshold() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.displaySleep, true)
        h.skip(301)
        h.idle.idle = 301
        h.engine.tick()

        #expect(h.snapshot.state == .realBreak)
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.todayActiveSeconds == 600)   // the absence credited nothing
    }

    /// The two-minute grace is for someone reading at their desk. A shut lid
    /// proves they are not there, so the counter stops at that instant and the
    /// session must never come out at 720.
    @Test("An absence stops the counter at its own instant, with no grace tail after it")
    func absenceCreditsNoGraceTailPastItsStart() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.displaySleep, true)
        h.skip(400)
        h.idle.idle = 400
        h.engine.tick()

        #expect(h.counters.longestSessionToday == 600)
        #expect(h.counters.todayActiveSeconds == 600)
    }

    @Test("A lid shut for a moment keeps the session, whatever order the wakes arrive in")
    func shortLidCloseKeepsSession() {
        let h = Harness()
        h.work(600)
        // macOS posts both for one shut lid; neither may move the away clock.
        h.engine.setAbsence(.displaySleep, true)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(90)
        h.idle.idle = 90
        h.engine.setAbsence(.systemSleep, false)
        h.engine.setAbsence(.displaySleep, false)

        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.breaksToday == 0)

        h.observe(idleAfter: 0)                        // the user touches the keyboard
        #expect(h.snapshot.state == .active)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.breaksToday == 0)
    }

    /// The failure this design exists to prevent: `.systemSleep` has no polled
    /// ground truth, so believing it indefinitely means one dropped `didWake`
    /// freezes the counter until the app is relaunched.
    @Test("A wake notification that never arrives heals on the next input")
    func droppedWakeNotificationSelfHeals() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(90)
        // `setAbsence(.systemSleep, false)` never comes.
        h.observe(idleAfter: 0)

        #expect(h.snapshot.state == .active)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.breaksToday == 0)

        h.step(60, idleAfter: 0)
        #expect(h.counters.continuousWorkSeconds == 660)
    }

    /// A dark wake produces notifications but no input. If it restarted the away
    /// clock, a machine that stirs every few minutes would never take a break.
    @Test("Dark wakes do not rewind the away clock")
    func darkWakeDoesNotResetTheAwayClock() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)

        for _ in 0..<3 {
            h.skip(120)
            h.idle.idle += 120
            h.engine.setAbsence(.systemSleep, false)
            h.engine.setAbsence(.systemSleep, true)
            #expect(h.counters.breaksToday == 0)
        }

        h.engine.tick()                                 // 360 seconds away by now
        #expect(h.snapshot.state == .realBreak)
        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.longestSessionToday == 600)
    }

    /// Replugging an external display can post a sleep and a wake back to back.
    /// Without the "unbroken" guard that would kill the session of someone
    /// sitting right in front of the screen.
    @Test("A spurious display sleep while the user is there does not break the session")
    func spuriousDisplaySleepWhileReadingDoesNotBreakTheSession() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.displaySleep, true)
        h.skip(10)
        h.idle.idle = 0                                 // they typed right through it
        h.skip(20)
        h.observe(idleAfter: 20)                        // the wake notification never came

        #expect(h.snapshot.state == .active)
        #expect(h.counters.breaksToday == 0)

        h.step(60, idleAfter: 0)
        #expect(h.counters.continuousWorkSeconds == 660)
    }

    @Test("A screen locked during an absence holds it open until the unlock")
    func screenLockDuringAbsenceHoldsUntilUnlock() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.displaySleep, true)
        h.skip(60)
        h.session.locked = true
        h.observe(idleAfter: 0)                         // typing a password is input too

        #expect(h.snapshot.state == .shortIdle)
        #expect(h.counters.continuousWorkSeconds == 600)

        h.skip(30)
        h.session.locked = false
        h.observe(idleAfter: 0)

        #expect(h.snapshot.state == .active)
        #expect(h.counters.continuousWorkSeconds == 600)
        #expect(h.counters.breaksToday == 0)
    }

    /// Companion to `fastUserSwitchingCreditsNothing`: the console guard is what
    /// stops the other user's typing — idle reads zero system-wide — from
    /// standing in as proof that *we* are back.
    @Test("Another user's typing never resolves our absence")
    func otherUsersTypingDoesNotResolveAnAbsence() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.session.onConsole = false
        h.skip(60)
        h.observe(idleAfter: 0)

        #expect(h.snapshot.state == .shortIdle)
        #expect(h.counters.continuousWorkSeconds == 600)

        h.skip(300)
        h.observe(idleAfter: 0)

        #expect(h.snapshot.state == .realBreak)
        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.todayActiveSeconds == 600)
    }

    /// The overnight case, which the redesign makes the normal path: the machine
    /// is asleep at 23:05, so no tick books the break there. It is booked the
    /// next morning at resolution — and belongs to yesterday, so the new day
    /// must start clean rather than opening with a break nobody took.
    @Test("An absence across 4am leaves the break on the day it belongs to")
    func absenceAcrossFourAmKeepsTheBreakOffTheNewDay() {
        let h = Harness(wall: .local(2026, 9, 16, 23, 0))
        h.work(600)
        #expect(h.counters.dayKey == "2026-09-16")

        h.engine.setAbsence(.systemSleep, true)
        h.skip(10 * 3600)
        h.observe(idleAfter: 0)

        #expect(h.counters.dayKey == "2026-09-17")
        #expect(h.counters.todayActiveSeconds == 0)
        #expect(h.counters.breaksToday == 0)
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.longestSessionToday == 0)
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

    /// The whole point of the absence redesign: one wakeup, timed to the instant
    /// the absence becomes a break, instead of sixty polls that learn nothing.
    @Test("An absence asks for exactly one wakeup, at the break threshold")
    func absenceAsksForASingleWakeup() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(60)
        h.idle.idle = 60
        h.engine.tick()
        #expect(abs(h.engine.suggestedInterval - 240) < 1e-6)

        h.skip(300)
        h.idle.idle = 360
        h.engine.tick()
        #expect(h.engine.suggestedInterval == 60)      // the break is booked; nothing left to time
    }

    /// With the pill on screen a dropped wake notification would leave a frozen
    /// clock in the corner, so the wait is capped however far away the break is.
    @Test("The absence wakeup is capped while the HUD is up")
    func absenceWakeupIsCappedWhileTheHUDIsUp() {
        let h = Harness()
        h.work(2700)
        h.engine.setAbsence(.systemSleep, true)
        h.engine.tick()

        #expect(h.snapshot.shouldShowHUD)
        #expect(h.engine.suggestedInterval == 60)
    }

    /// Uptime deadlines stand still while the machine is asleep, so a long wait
    /// goes on the wall clock. Tested as the plain predicate it is — waiting out
    /// a real timer would test Dispatch, not us.
    @Test("Long waits are scheduled against the wall clock, short ones are not")
    func longWaitsUseWallDeadlines() {
        #expect(!TickScheduler.usesWallDeadline(for: 1))
        #expect(!TickScheduler.usesWallDeadline(for: 60))
        #expect(TickScheduler.usesWallDeadline(for: 300))
    }

    /// The menu bar shows minutes even while the HUD is hidden, so the lazy
    /// cadence is clipped to the minute boundary — but only when the boundary is
    /// nearer than the fifteen seconds we were going to sleep anyway, which is
    /// why this costs no extra wakeups once the two are in step.
    @Test("A hidden HUD still wakes on the minute for the menu bar counter")
    func minuteBoundaryIsHit() {
        let h = Harness()
        h.work(600)
        #expect(h.engine.suggestedInterval == 15)      // on a boundary: nothing to clip

        h.work(7)                                      // 607s in, 53s of minute left
        #expect(abs(h.engine.suggestedInterval - 15) < 1e-6)

        h.work(46)                                     // 653s in, 7s of minute left
        #expect(abs(h.engine.suggestedInterval - 7) < 1e-6)

        h.work(7)                                      // 660s: aligned again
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
