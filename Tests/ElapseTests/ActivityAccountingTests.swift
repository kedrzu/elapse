import Testing
import Foundation
@testable import Elapse

/// The credit maths, tested as plain arithmetic. No engine, no clock, no state.
@Suite("Activity accounting")
struct ActivityAccountingTests {

    let pause: Double = 120

    private func credit(_ tPrev: Double, _ lPrev: Double,
                        _ tNow: Double, _ lNow: Double) -> Double {
        ActivityAccounting.creditedSeconds(tPrev: tPrev, lPrev: lPrev,
                                           tNow: tNow, lNow: lNow, pause: pause)
    }

    @Test("A one-second tick while typing credits one second")
    func typing() {
        #expect(abs(credit(0, -0.2, 1, 0.9) - 1.0) < 1e-9)
    }

    @Test("Idle below the pause threshold still counts — reading is working")
    func graceIsCredited() {
        #expect(credit(0, 0, 60, 0) == 60)
    }

    @Test("The grace tail stops exactly at the pause threshold")
    func graceTailEnds() {
        #expect(credit(60, 0, 180, 0) == 60)     // credits up to t=120, then nothing
        #expect(credit(180, 0, 240, 0) == 0)     // frozen
    }

    @Test("A tick delayed past an absence credits the grace period only, not the absence")
    func delayedTickDoesNotOverCredit() {
        // The naive rule would add the whole 600 seconds here.
        #expect(credit(0, 0, 600, 0) == 120)
    }

    @Test("A late tick with one trailing input excludes the dead zone between them")
    func delayedTickWithTrailingInput() {
        // 120s of grace after the old input + 1s for the new one; the 279s of
        // silence in between is correctly discarded.
        #expect(abs(credit(0, 0, 400, 399) - 121) < 1e-9)
    }

    @Test("Credit is never negative and never exceeds the window")
    func bounded() {
        for tNow in stride(from: 0.5, through: 900, by: 7.5) {
            for lNow in stride(from: -300.0, through: 900, by: 37.0) {
                let c = credit(0, 0, tNow, lNow)
                #expect(c >= 0)
                #expect(c <= tNow + 1e-9)
            }
        }
    }

    @Test("A last-input instant that moves backwards is tolerated, not fatal")
    func backwardsCounter() {
        #expect(credit(100, 50, 101, 20) >= 0)
    }

    @Test("Zero and negative windows credit nothing")
    func degenerateWindows() {
        #expect(credit(100, 0, 100, 0) == 0)
        #expect(credit(100, 0, 99, 0) == 0)
    }

    @Test("Ten thousand millisecond ticks sum to the elapsed time without drift")
    func noDrift() {
        var total = 0.0
        var t = 0.0
        var l = 0.0
        for _ in 0..<10_000 {
            let next = t + 0.001
            l = next                      // typing continuously
            total += credit(t, l - 0.001, next, l)
            t = next
        }
        #expect(abs(total - 10.0) < 1e-6)
    }

    @Test("The silent gap is the distance between the two known inputs")
    func silentGap() {
        #expect(ActivityAccounting.silentGap(lPrev: 10, lNow: 400) == 390)
        #expect(ActivityAccounting.silentGap(lPrev: 400, lNow: 10) == 0)
    }
}
