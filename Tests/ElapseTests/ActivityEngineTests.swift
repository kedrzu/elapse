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

    /// The grace is a kindness to a session still running, not a bonus to the
    /// length it is remembered by: once the silence has proved to be a break,
    /// the session is rolled back to the last real input.
    @Test("A real break rolls the session back to the last input, in the day's total too")
    func realBreakTrimsTheGrace() {
        let h = Harness()
        h.work(600)
        h.step(119, idleAfter: 119)
        h.step(2, idleAfter: 121)
        #expect(h.counters.continuousWorkSeconds == 720)   // 600 of work, 120 of grace

        h.step(180, idleAfter: 301)

        #expect(h.snapshot.state == .realBreak)
        #expect(h.counters.continuousWorkSeconds == 0)
        #expect(h.counters.breaksToday == 1)
        #expect(h.counters.longestSessionToday == 600)
        #expect(h.counters.todayActiveSeconds == 600)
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
        #expect(h.counters.longestSessionToday == 600)          // the grace is trimmed off
        #expect(abs(h.counters.continuousWorkSeconds - 1) < 1e-6)
        #expect(abs(h.counters.todayActiveSeconds - 601) < 1e-6)
    }

    // MARK: Visibility

    /// One state, not a ladder: what the pill says changes every second, what
    /// it *is* never changes for as long as the session runs.
    @Test("The HUD stays hidden until the threshold, then arrives whole and stays")
    func theHUDArrivesOnceAndDoesNotEscalate() {
        let h = Harness()
        #expect(h.presentation == .hidden)
        h.work(2699)
        #expect(h.presentation == .hidden)
        h.work(1)
        #expect(h.presentation == .session)
        #expect(h.snapshot.shouldShowHUD)
        h.work(1800)                                   // past the old elevated and insistent
        #expect(h.presentation == .session)
    }

    /// The settings minimum. While the HUD arrived early, this threshold made
    /// `hudShow - 5 min` clamp to zero, so a session of zero seconds already
    /// counted as visible and the pill never left the screen — including during
    /// breaks, when the counter is zero too.
    @Test("A five-minute threshold does not pin the HUD on screen")
    func aFiveMinuteSettingDoesNotPinTheHUDOnScreen() {
        var t = Thresholds()
        t.hudShow = 300
        let h = Harness(thresholds: t)
        #expect(!h.snapshot.shouldShowHUD)
        h.work(299)
        #expect(!h.snapshot.shouldShowHUD)
        h.work(1)
        #expect(h.presentation == .session)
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

    /// The trim is not a flat two minutes: an absence freezes the counter where
    /// it stands, so only the grace it had actually credited by then comes back
    /// off. Trimming the whole period here would steal a minute of real work.
    @Test("An absence trims only the grace it had credited before it froze")
    func absenceTrimsOnlyTheGraceItCredited() {
        let h = Harness()
        h.work(600)
        h.step(60, idleAfter: 60)                     // a minute of grace, still counting
        #expect(h.counters.continuousWorkSeconds == 660)

        h.engine.setAbsence(.systemSleep, true)       // the lid comes down
        h.skip(400)
        h.idle.idle = 460
        h.engine.tick()

        #expect(h.counters.breaksToday == 1)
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

    /// A pause found after the fact is as frozen as a summary: nothing on it
    /// moves, so the only thing left to time is its exit.
    @Test("A pause discovered after the fact asks for a tick at its deadline")
    func aMissedPauseAsksForATickAtItsDeadline() {
        let h = Harness()
        h.work(600)
        h.step(255, idleAfter: 5)
        #expect(h.engine.suggestedInterval == 1)
    }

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

    /// The cap is for one hazard only: a wake notification that never arrives
    /// leaves the absence standing with no reason behind it, and the pill sits
    /// there showing a clock that has stopped. Keep waking, so it unfreezes.
    @Test("An absence with no reason still standing keeps waking")
    func absenceWithoutAStandingReasonKeepsWaking() {
        let h = Harness()
        h.work(2700)
        h.engine.setAbsence(.systemSleep, true)
        h.engine.setAbsence(.systemSleep, false)   // the wake lands; no input follows
        h.engine.tick()

        #expect(h.snapshot.shouldShowHUD)
        #expect(h.engine.suggestedInterval == 60)
    }

    /// The other half of the same predicate: with the screen actually off there
    /// is no frozen clock for anyone to see, and a lid shut overnight would
    /// spend six hundred wakeups proving it.
    @Test("A break behind a dark screen stays lazy")
    func darkScreenAbsenceStaysLazy() {
        let h = Harness()
        h.work(2700)
        h.engine.setAbsence(.displaySleep, true)
        h.engine.tick()

        #expect(h.engine.suggestedInterval == 300)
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
        h.work(2695)                                  // five seconds short of the threshold
        #expect(abs(h.engine.suggestedInterval - 5) < 1e-6)

        h.work(5)                                     // HUD is up now
        #expect(h.engine.suggestedInterval == 1)
    }

    /// The pill that survives a pause is a live counter like any other, so it
    /// has to be redrawn every second while it is still on screen.
    @Test("The pill left over from a pause asks for second ticks")
    func aResumedSessionAsksForSecondTicks() {
        let h = Harness()
        h.work(600)
        h.step(120, idleAfter: 120)
        h.step(1, idleAfter: 0)

        #expect(h.presentation == .session)
        #expect(h.engine.suggestedInterval == 1)
    }

    // MARK: Break display

    /// Shown after a ten-minute session, which never came near the threshold:
    /// "how long have I been up?" is a question a short session raises just as
    /// often as a long one.
    @Test("A break appears the moment the counter freezes, session or no session")
    func aBreakAppearsWhenTheCounterFreezes() {
        let h = Harness()
        h.work(600)
        #expect(!h.snapshot.shouldShowHUD)

        h.step(120, idleAfter: 120)
        #expect(h.presentation == .onBreak(.paused))
        #expect(abs(h.snapshot.breakSeconds - 120) < 1e-6)
        #expect(h.snapshot.continuousWorkSeconds > 0)     // the session is still alive
    }

    @Test("Past the break threshold the session closes but the counter stays on screen")
    func aRealBreakKeepsTheCounterOnScreen() {
        let h = Harness()
        h.work(600)
        h.step(120, idleAfter: 120)
        h.step(180, idleAfter: 300)

        #expect(h.presentation == .onBreak(.away))
        #expect(abs(h.snapshot.breakSeconds - 300) < 1e-6)
        #expect(h.snapshot.continuousWorkSeconds == 0)
        // The interrupted session, trimmed of the grace it was still counting.
        #expect(abs(h.snapshot.sessionBeforeBreak - 600) < 1e-6)

        h.step(60, idleAfter: 360)
        #expect(h.presentation == .onBreak(.away))
        #expect(abs(h.snapshot.breakSeconds - 360) < 1e-6)
    }

    @Test("A break on a quiet keyboard ticks every second")
    func aLiveBreakTicksEverySecond() {
        let h = Harness()
        h.work(600)
        h.step(300, idleAfter: 300)
        #expect(h.engine.suggestedInterval == 1)
    }

    @Test("With seconds switched off the break counter wakes on the minute")
    func aLiveBreakWakesOnTheMinute() {
        let h = Harness()
        h.engine.displayGranularity = 60
        h.work(600)
        h.step(300, idleAfter: 300)
        h.step(5, idleAfter: 305)
        #expect(abs(h.engine.suggestedInterval - 55) < 1e-6)
    }

    @Test("A break behind a dark screen does not tick")
    func aBreakBehindADarkScreenDoesNotTick() {
        let h = Harness()
        h.work(2700)
        h.engine.setAbsence(.displaySleep, true)
        h.skip(400)
        h.observe(idleAfter: 400)

        #expect(h.presentation == .onBreak(.screenOff))
        #expect(h.engine.suggestedInterval == 60)
    }

    @Test("The summary lingers after the user returns, then goes")
    func theSummaryLingersAfterTheUserReturns() {
        let h = Harness()
        h.work(600)
        h.step(300, idleAfter: 300)
        h.step(1, idleAfter: 0)

        #expect(h.presentation == .onBreak(.returned))
        // Frozen at the instant of the input that ended it — 300s of silence
        // plus the second it took to come back — not still growing while they type.
        #expect(abs(h.snapshot.breakSeconds - 301) < 1e-6)
        #expect(abs(h.snapshot.continuousWorkSeconds - 0) < 1e-6)

        h.step(8, idleAfter: 0)
        #expect(h.presentation == .hidden)
        #expect(h.snapshot.breakSeconds == 0)
    }

    /// The bug this behaviour was written for: the pill used to answer a moved
    /// mouse with the word "PRZERWA", a footprint and eight seconds of a break
    /// that never happened — while the counter behind it was already running.
    @Test("Coming back from a pause says PRACA again, not PRZERWA")
    func returningFromAPauseGoesBackToWorkAtOnce() {
        let h = Harness()
        h.work(600)
        h.step(120, idleAfter: 120)
        #expect(h.presentation == .onBreak(.paused))

        h.step(1, idleAfter: 0)
        #expect(h.presentation == .session)
        #expect(h.snapshot.breakSeconds == 0)
        #expect(h.snapshot.sessionBeforeBreak == 0)
        // The session never died, and the two minutes of silence stay credited.
        #expect(abs(h.snapshot.continuousWorkSeconds - 720) < 1e-6)
        #expect(h.counters.breaksToday == 0)
    }

    @Test("The resumed pill goes after a short linger, not the break's eight seconds")
    func theResumePillGoesAfterTheShortLinger() {
        let h = Harness()
        h.work(600)
        h.step(120, idleAfter: 120)
        h.step(1, idleAfter: 0)

        h.step(3, idleAfter: 0)
        #expect(h.presentation == .session)

        h.step(1, idleAfter: 0)
        #expect(h.presentation == .hidden)
    }

    /// A session that had already earned its pill keeps it when the resume
    /// linger runs out — the linger only ever adds time, never takes it away.
    @Test("A session past its threshold keeps its pill through a pause")
    func aVisibleSessionKeepsItsPillThroughAPause() {
        let h = Harness()
        h.work(3600)
        h.step(120, idleAfter: 120)
        h.step(1, idleAfter: 0)
        #expect(h.presentation == .session)

        h.step(5, idleAfter: 0)
        #expect(h.presentation == .session)
    }

    @Test("A pause that grew into a real break still shows its summary")
    func aPauseThatGrowsIntoARealBreakStillShowsItsSummary() {
        let h = Harness()
        h.work(600)
        h.step(120, idleAfter: 120)
        h.step(181, idleAfter: 301)
        #expect(h.presentation == .onBreak(.away))

        h.step(1, idleAfter: 0)
        #expect(h.presentation == .onBreak(.returned))
        #expect(abs(h.snapshot.breakSeconds - 302) < 1e-6)
        #expect(abs(h.snapshot.sessionBeforeBreak - 600) < 1e-6)

        // Still the full eight seconds: there is a number to read here.
        h.step(7, idleAfter: 0)
        #expect(h.presentation == .onBreak(.returned))
        h.step(1, idleAfter: 0)
        #expect(h.presentation == .hidden)
    }

    /// The test says the rule is "did the session survive", not "was it idle":
    /// a screen that slept for two minutes killed nothing either.
    @Test("A screen that slept briefly returns to work, not to a summary")
    func aScreenThatSleptBrieflyReturnsToWorkNotToASummary() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.displaySleep, true)
        h.skip(130)
        h.observe(idleAfter: 130)
        #expect(h.presentation == .onBreak(.screenOff))

        h.engine.setAbsence(.displaySleep, false)
        h.observe(idleAfter: 0)
        #expect(h.presentation == .session)
        #expect(abs(h.snapshot.continuousWorkSeconds - 600) < 1e-6)
        #expect(h.counters.breaksToday == 0)
    }

    /// Nothing was closed here either — there was nothing to close. The silence
    /// is still the only thing worth saying, so it keeps its summary.
    @Test("A break with no session behind it is still a summary")
    func aBreakWithNoSessionBehindItIsStillASummary() {
        let h = Harness(idle: 600)
        #expect(h.presentation == .onBreak(.away))

        h.step(1, idleAfter: 0)
        #expect(h.presentation == .onBreak(.returned))
        #expect(abs(h.snapshot.breakSeconds - 601) < 1e-6)
        #expect(h.snapshot.sessionBeforeBreak == 0)
    }

    /// The case the whole design exists for. The absence is resolved, booked and
    /// closed inside a single `tick()`, so anything watching for a *transition*
    /// out of a break would see nothing at all — exactly when "you were away
    /// nine hours" is worth saying.
    @Test("An absence nobody ticked through is still shown on the first keypress")
    func anOvernightAbsenceIsShownOnReturn() {
        let h = Harness()
        h.work(2700)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(10 * 3600)
        h.observe(idleAfter: 0)

        #expect(h.presentation == .onBreak(.returned))
        #expect(abs(h.snapshot.breakSeconds - 10 * 3600) < 1e-6)
        #expect(abs(h.snapshot.sessionBeforeBreak - 2700) < 1e-6)
    }

    @Test("One late tick across a break shows the summary, not a live counter")
    func aLateTickShowsTheSummary() {
        let h = Harness()
        h.work(2700)
        h.step(400, idleAfter: 1)

        #expect(h.presentation == .onBreak(.returned))
        #expect(abs(h.snapshot.breakSeconds - 399) < 1e-6)
        #expect(abs(h.snapshot.sessionBeforeBreak - 2700) < 1e-6)
    }

    @Test("A reset by hand is not a break and leaves no summary")
    func aManualResetShowsNoBreak() {
        let h = Harness()
        h.work(2700)
        h.engine.resetSession()

        #expect(h.presentation == .hidden)
        #expect(h.counters.breaksToday == 0)
    }

    // MARK: Breaks nobody ticked through

    /// The silence lasted four minutes and the app looked at it exactly never:
    /// one tick before it, one tick after. `advance` will not call it a break —
    /// the gap is under the threshold — and by the time `publish` runs, the
    /// marker has already stepped over it and sees nothing but a fresh input.
    @Test("A pause that fell between two ticks is still shown")
    func aPauseBetweenTwoTicksIsStillShown() {
        let h = Harness()
        h.work(600)
        h.step(255, idleAfter: 5)       // 250s of silence, ended 5s ago

        #expect(h.presentation == .onBreak(.paused))
        #expect(abs(h.snapshot.breakSeconds - 250) < 1e-6)
        // The session as it stood when the silence fell: 600 of work and the
        // two minutes of grace behind it — the same number a pause watched live
        // puts on screen.
        #expect(abs(h.snapshot.sessionBeforeBreak - 720) < 1e-6)
        #expect(abs(h.counters.continuousWorkSeconds - 725) < 1e-6)
        #expect(h.counters.breaksToday == 0)
    }

    /// The trap in giving a break a first-frame anchor: read it directly and a
    /// pause discovered late says PAUZA for one frame, acquires the anchor, and
    /// in the next frame decides it was on screen all along — turning into the
    /// work pill in front of the user. `breakSeenLive` is asked once, at the
    /// return, while the answer is still true.
    @Test("A pause nobody saw keeps its own word instead of flipping to work")
    func aPauseNobodySawDoesNotFlipToWork() {
        let h = Harness()
        h.work(600)
        h.step(255, idleAfter: 5)
        #expect(h.presentation == .onBreak(.paused))

        h.step(1, idleAfter: 0)
        #expect(h.presentation == .onBreak(.paused))
        #expect(abs(h.snapshot.breakSeconds - 250) < 1e-6)
    }

    /// Eight seconds, not the pause's four: the four exist because a pill coming
    /// back to PRACA has nothing new to say. This one does — it is the only
    /// mention those four minutes will ever get.
    @Test("A pause nobody saw gets the full linger, counted from its first frame")
    func aPauseNobodySawGetsTheFullLinger() {
        let h = Harness()
        h.work(600)
        h.step(255, idleAfter: 5)

        h.step(7, idleAfter: 0)
        #expect(h.presentation == .onBreak(.paused))
        h.step(1, idleAfter: 0)
        #expect(h.presentation == .hidden)
    }

    /// The linger used to run from the instant of the input that ended the break
    /// — always in the past — so a tick seven seconds late left one second of an
    /// eight-second summary, under a fade that takes a fifth of that.
    @Test("The summary's clock starts at its first frame, not at the return")
    func theSummaryClockStartsAtTheFirstFrameNotAtTheReturn() {
        let h = Harness()
        h.work(2700)
        h.step(400, idleAfter: 7)
        #expect(h.presentation == .onBreak(.returned))

        // Seven seconds in: the old rule would have taken it off screen here.
        h.step(7, idleAfter: 0)
        #expect(h.presentation == .onBreak(.returned))
        h.step(1, idleAfter: 0)
        #expect(h.presentation == .hidden)
    }

    /// Thirty seconds is nothing unusual — behind a dark screen the engine asks
    /// for one wakeup a minute. Under the old rule anything past eight seconds
    /// wiped the break before a single frame of it was published.
    @Test("A very late tick still shows the break it almost missed")
    func aVeryLateTickStillShowsTheBreakItAlmostMissed() {
        let h = Harness()
        h.work(2700)
        h.step(400, idleAfter: 30)

        #expect(h.presentation == .onBreak(.returned))
        #expect(abs(h.snapshot.breakSeconds - 370) < 1e-6)
        #expect(abs(h.snapshot.sessionBeforeBreak - 2700) < 1e-6)
    }

    /// The boundary of the guarantee. The user came back, typed once, and has
    /// been quiet again for over three minutes — so the summary is no longer
    /// about the present, and the silence happening *now* is. The break is still
    /// booked; only the pill defers.
    @Test("A summary staler than the silence happening now gives way to it")
    func aStaleSummaryGivesWayToTheSilenceHappeningNow() {
        let h = Harness()
        h.work(2700)
        h.step(500, idleAfter: 200)

        #expect(h.presentation == .onBreak(.paused))
        #expect(abs(h.snapshot.breakSeconds - 200) < 1e-6)
        #expect(h.counters.breaksToday == 1)
    }

    /// The other road into the same hole, and the likelier one in daily use: a
    /// screen that sleeps after a minute of idling, so the silence is already
    /// under way when the counter freezes and `publish` never sees it cross the
    /// threshold. `resolveAbsenceIfPossible` only ever called a silence a break
    /// past `realBreak`; between the two thresholds it said nothing at all.
    @Test("A sleep shorter than a break is still shown on the way back")
    func aSleepShorterThanABreakIsStillShownOnReturn() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(200)                     // asleep, and nothing ticks
        h.observe(idleAfter: 0)

        #expect(h.presentation == .onBreak(.paused))
        #expect(abs(h.snapshot.breakSeconds - 200) < 1e-6)
        #expect(abs(h.snapshot.sessionBeforeBreak - 600) < 1e-6)
        #expect(abs(h.counters.continuousWorkSeconds - 600) < 1e-6)
        #expect(h.counters.breaksToday == 0)
    }

    /// And the threshold still means what it says: a screen that blinked is not
    /// a pause, however the silence was spent.
    @Test("A sleep below the pause threshold still shows nothing")
    func aSleepBelowThePauseThresholdShowsNothing() {
        let h = Harness()
        h.work(600)
        h.engine.setAbsence(.systemSleep, true)
        h.skip(90)
        h.observe(idleAfter: 0)

        #expect(h.presentation == .hidden)
        #expect(h.events.all(.breakStarted).isEmpty)
    }

    /// The pill a long session had already earned comes back when the summary
    /// leaves, exactly as it does after a pause watched live.
    @Test("A missed pause hands a visible session its pill back")
    func aMissedPauseOnAVisibleSessionGivesThePillBack() {
        let h = Harness()
        h.work(3600)
        h.step(255, idleAfter: 5)
        #expect(h.presentation == .onBreak(.paused))

        h.step(8, idleAfter: 0)
        #expect(h.presentation == .session)
    }
}
