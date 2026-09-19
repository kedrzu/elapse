import AppKit
import Testing
@testable import Elapse

/// The clock, driven with invented time.
///
/// `HUDTransition.Schedule` is the whole of the arithmetic — no display link,
/// no window, no run loop — which is what makes the timing testable at all.
/// The class around it is tested for the one thing that must never fail: the
/// pill ends up where it was going even if not a single frame is ever
/// delivered.
@Suite("HUD transition")
@MainActor
struct HUDTransitionTests {

    // MARK: The schedule

    @Test("Progress starts at the first frame and ends exactly at one")
    func theScheduleHitsItsEndpoints() {
        var schedule = HUDTransition.Schedule(duration: 0.45)
        // The first call defines t = 0, whenever it happens to arrive.
        #expect(schedule.progress(at: 1_000) == 0)
        #expect(schedule.progress(at: 1_000.45) == 1)
    }

    @Test("Progress is monotonic and clamped at both ends")
    func theScheduleIsMonotonicAndClamped() {
        var schedule = HUDTransition.Schedule(duration: 1)
        _ = schedule.progress(at: 500)

        var previous: CGFloat = 0
        for step in 1...10 {
            let value = schedule.progress(at: 500 + Double(step) / 10)
            #expect(value >= previous)
            previous = value
        }
        #expect(previous == 1)
        #expect(schedule.progress(at: 900) == 1)
        // A timestamp behind the start — a clock step — reads as the beginning,
        // never as a negative position.
        #expect(schedule.progress(at: 100) == 0)
    }

    /// Progress is a function of elapsed time, never of how many frames have
    /// been delivered. A dropped frame shortens the animation rather than
    /// stretching it, which is the difference between a hitch and a limp.
    @Test("A dropped frame does not stretch the animation")
    func aDroppedFrameDoesNotStretchTheAnimation() {
        var dense = HUDTransition.Schedule(duration: 0.4)
        var sparse = HUDTransition.Schedule(duration: 0.4)

        _ = dense.progress(at: 0)
        _ = sparse.progress(at: 0)
        for step in 1...24 { _ = dense.progress(at: Double(step) / 60) }

        #expect(dense.progress(at: 0.2) == sparse.progress(at: 0.2))
        #expect(dense.progress(at: 0.4) == 1)
        #expect(sparse.progress(at: 0.4) == 1)
    }

    @Test("A zero duration is already over")
    func aZeroDurationIsAlreadyOver() {
        var schedule = HUDTransition.Schedule(duration: 0)
        #expect(schedule.progress(at: 12) == 1)
    }

    // MARK: Finishing, exactly once

    private func detached() -> HUDTransition {
        // No window, so no display link can be attached — which is precisely
        // the degradation path worth pinning.
        HUDTransition(view: NSView(frame: NSRect(x: 0, y: 0, width: 10, height: 10)))
    }

    @Test("With nowhere to animate, the caller gets its ending immediately")
    func beginningWithoutAWindowFinishesAtOnce() {
        let transition = detached()
        var finishes = 0
        var ticks = 0
        transition.onFinish = { finishes += 1 }
        transition.onTick = { _ in ticks += 1 }

        transition.begin(duration: 0.45)
        #expect(finishes == 1)
        #expect(ticks == 0)
        #expect(!transition.isRunning)
    }

    @Test("Cancelling a transition that is not running does nothing")
    func cancellingIdleDoesNothing() {
        let transition = detached()
        var finishes = 0
        transition.onFinish = { finishes += 1 }

        transition.cancel()
        transition.cancel()
        #expect(finishes == 0)

        transition.begin(duration: 0.45)   // finishes at once: nowhere to run
        transition.cancel()
        #expect(finishes == 1)
    }

    @Test("A zero duration never starts a clock")
    func aZeroDurationNeverStartsAClock() {
        let transition = detached()
        var finishes = 0
        transition.onFinish = { finishes += 1 }
        transition.begin(duration: 0)
        #expect(finishes == 1)
        #expect(!transition.isRunning)
    }
}
