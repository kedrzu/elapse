import Testing
import Foundation
@testable import Elapse

@Suite("Day boundary")
struct DayBoundaryTests {

    private func boundary(_ date: Date, hour: Int = 4) -> DayBoundary {
        DayBoundary(dayStartHour: hour, wallClock: FixedWallClock(date))
    }

    @Test("The day starts at 4am, so a session past midnight stays on one day")
    func fourAMBoundary() {
        let d = boundary(.local(2026, 9, 17, 3, 0))
        #expect(d.dayKey(for: .local(2026, 9, 17, 0, 30)) == "2026-09-16")
        #expect(d.dayKey(for: .local(2026, 9, 17, 3, 59, 59)) == "2026-09-16")
        #expect(d.dayKey(for: .local(2026, 9, 17, 4, 0)) == "2026-09-17")
        #expect(d.dayKey(for: .local(2026, 9, 17, 23, 30)) == "2026-09-17")
    }

    @Test("Midnight is still available for anyone who prefers it")
    func midnightBoundary() {
        let d = boundary(.local(2026, 9, 17, 3, 0), hour: 0)
        #expect(d.dayKey(for: .local(2026, 9, 17, 0, 30)) == "2026-09-17")
        #expect(d.dayKey(for: .local(2026, 9, 16, 23, 59)) == "2026-09-16")
    }

    @Test("The logical day begins at the configured hour")
    func startOfLogicalDay() {
        let d = boundary(.local(2026, 9, 17, 10, 0))
        #expect(d.startOfLogicalDay(containing: .local(2026, 9, 17, 10, 0))
                == .local(2026, 9, 17, 4, 0))
        #expect(d.startOfLogicalDay(containing: .local(2026, 9, 17, 1, 0))
                == .local(2026, 9, 16, 4, 0))
    }

    /// Flying west moves the local day backwards. A plain `!=` comparison would
    /// zero the daily total on landing; a strict ordering does not.
    @Test("A day that moves backwards does not count as a new day")
    func travellingWestDoesNotRollTheDay() {
        let d = boundary(.local(2026, 9, 17, 10, 0))
        #expect(d.isLaterDay("2026-09-18", than: "2026-09-17"))
        #expect(!d.isLaterDay("2026-09-16", than: "2026-09-17"))
        #expect(!d.isLaterDay("2026-09-17", than: "2026-09-17"))
    }

    /// Spring forward skips an hour of wall time. The counters are monotonic so
    /// they are immune; only the bucketing is exposed, and it must not break.
    @Test("A DST spring-forward does not disturb day bucketing")
    func daylightSaving() {
        // Europe/Warsaw springs forward at 02:00 on 2026-03-29.
        let d = boundary(.local(2026, 3, 29, 12, 0))
        #expect(d.dayKey(for: .local(2026, 3, 29, 1, 30)) == "2026-03-28")
        #expect(d.dayKey(for: .local(2026, 3, 29, 12, 0)) == "2026-03-29")
        #expect(d.startOfLogicalDay(containing: .local(2026, 3, 29, 12, 0))
                == .local(2026, 3, 29, 4, 0))
    }
}
