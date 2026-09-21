import Testing
import Foundation
@testable import Elapse

/// What the engine writes to the journal, and when.
///
/// The counters say how much; these say what happened. They are what lets a
/// session keep its identity across a restart of the app, so the timestamps
/// matter as much as the sequence: an event is stamped with the instant it
/// describes, never the instant the tick noticed it.
@Suite("Session events")
@MainActor
struct SessionEventTests {

    private let start = Date.local(2026, 9, 17, 10, 0)

    @Test("A session announces itself on the first second credited to it")
    func workBeginsASession() {
        let h = Harness()
        #expect(h.events.kinds.isEmpty)

        h.work(600)
        #expect(h.events.kinds == [.sessionStarted])
        // Stamped where the work began, not where the tick landed.
        #expect(h.events.first(.sessionStarted)?.at == start)
        #expect(h.engine.sessionStartedWall == start)
    }

    /// The log records what happened, not what was drawn — so a pause the app
    /// never looked at has to leave the same pair behind as one watched live.
    /// It used to leave nothing, which made the log quietly disagree with itself
    /// depending on where the ticks happened to land.
    @Test("A pause spanned by a single late tick is logged too")
    func aPauseSpannedByOneLateTickIsLoggedToo() {
        let h = Harness()
        h.work(600)
        h.step(255, idleAfter: 5)       // 250s of silence, ended 5s ago

        #expect(h.events.kinds == [.sessionStarted, .breakStarted, .breakEnded])
        // Anchored to the input the silence began at, and it ran four minutes.
        #expect(h.events.first(.breakStarted)?.at == start.addingTimeInterval(600))
        #expect(h.events.first(.breakEnded)?.seconds == 250)
    }

    /// The break is declared first because it *happened* first: the counter
    /// freezes at two minutes of silence while the session is still alive, and
    /// only three minutes later does the silence prove to have been a break.
    @Test("A break, then its session's end, then the return")
    func aBreakIsLoggedInTheOrderItHappens() {
        let h = Harness()
        h.work(600)
        h.step(120, idleAfter: 120)     // the counter freezes
        h.step(180, idleAfter: 300)     // the silence becomes a break
        h.observe(idleAfter: 0)         // back at the keyboard
        h.step(60, idleAfter: 0)        // and working again

        #expect(h.events.kinds == [.sessionStarted, .breakStarted,
                                   .sessionEnded, .breakEnded, .sessionStarted])

        // The session is rolled back to the last real input, and its event says
        // so: 600 seconds of work, none of the grace that followed.
        let ended = h.events.first(.sessionEnded)
        #expect(ended?.seconds == 600)
        #expect(ended?.reason == "break")
        #expect(ended?.at == start.addingTimeInterval(600))
        // The break is anchored to that same input, and ran five minutes.
        #expect(h.events.first(.breakStarted)?.at == start.addingTimeInterval(600))
        #expect(h.events.first(.breakEnded)?.seconds == 300)
    }

    /// An absence resolved inside a single `tick()` — a machine that slept
    /// through lunch — has to produce the same record as one watched minute by
    /// minute, because no observer of live transitions was there to see it.
    @Test("A break spanned by one late tick is logged in full")
    func aBreakInsideOneWindowIsLoggedInFull() {
        let h = Harness()
        h.work(600)
        h.skip(1000)
        h.observe(idleAfter: 5)

        // Here the end of the session and the start of the break are booked
        // together, by the tick that discovered both; the order is the order
        // they happened in.
        #expect(h.events.kinds == [.sessionStarted, .sessionEnded,
                                   .breakStarted, .sessionStarted, .breakEnded])
        #expect(h.events.all(.sessionEnded).first?.seconds == 600)
        #expect(h.events.first(.breakEnded)?.seconds == 995)
        // The new session is five seconds old — the age of the input that ended
        // the break — not a thousand.
        #expect(h.events.all(.sessionStarted).last?.at == start.addingTimeInterval(1595))
    }

    @Test("A reset by hand ends the session without claiming a break")
    func resetEndsTheSessionOnly() {
        let h = Harness()
        h.work(600)
        h.engine.resetSession()

        #expect(h.events.kinds == [.sessionStarted, .sessionEnded])
        #expect(h.events.first(.sessionEnded)?.reason == "manual")
        #expect(h.events.first(.sessionEnded)?.seconds == 600)
        #expect(h.engine.sessionStartedWall == nil)
    }

    @Test("Resetting with no session running logs nothing")
    func resetWithoutASessionIsSilent() {
        let h = Harness()
        h.engine.resetSession()
        #expect(h.events.kinds.isEmpty)
    }

    @Test("The session's start is cleared when the session ends and set again when it resumes")
    func theAnchorTracksTheSession() {
        let h = Harness()
        h.work(600)
        #expect(h.engine.sessionStartedWall == start)

        h.step(120, idleAfter: 120)
        h.step(180, idleAfter: 300)
        #expect(h.engine.sessionStartedWall == nil)

        h.observe(idleAfter: 0)
        h.step(60, idleAfter: 0)
        #expect(h.engine.sessionStartedWall == start.addingTimeInterval(900))
    }

    @Test("A restored session keeps the start it was given")
    func aRestoredSessionKeepsItsAnchor() {
        let anchor = start.addingTimeInterval(-1800)
        let h = Harness(restoring: Counters(dayKey: "2026-09-17", continuousWorkSeconds: 1800),
                        sessionStartedWall: anchor)
        #expect(h.engine.sessionStartedWall == anchor)
        // Carrying on does not re-announce a session that was already running.
        h.work(60)
        #expect(h.events.kinds.isEmpty)
    }

    /// A state file written before the anchor existed still has a counter, and
    /// the counter always implied a start.
    @Test("A restored session with no stored start gets one reconstructed")
    func aRestoredSessionWithoutAnAnchorGetsOne() {
        let h = Harness(restoring: Counters(dayKey: "2026-09-17", continuousWorkSeconds: 1800))
        #expect(h.engine.sessionStartedWall == start.addingTimeInterval(-1800))
    }

    @Test("Rolling into a new day is recorded")
    func dayRollIsLogged() {
        let h = Harness(wall: .local(2026, 9, 17, 3, 59))
        h.work(120)
        #expect(h.events.kinds.contains(.dayRolled))
    }
}
