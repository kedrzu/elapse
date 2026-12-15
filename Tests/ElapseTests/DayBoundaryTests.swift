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

    /// Both DST nights, every quarter hour through the small hours: an instant
    /// belongs to the day whose local 4:00 it follows, and that day's start is
    /// never after the instant. Shifting by four absolute hours got one hour of
    /// each night wrong — 4:00–4:59 in March, 3:00–3:59 in October.
    @Test("Around both DST nights every instant lands in the day it belongs to",
          arguments: [(2026, 3, 29), (2026, 10, 25)])
    func daylightSavingNights(_ night: (Int, Int, Int)) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(identifier: "Europe/Warsaw")!
        let midnight = Date.local(night.0, night.1, night.2, 0, 0)
        let d = boundary(midnight)

        for quarter in 0..<32 {
            let instant = midnight.addingTimeInterval(Double(quarter) * 900)
            let local = calendar.dateComponents([.year, .month, .day, .hour], from: instant)
            let day = local.hour! < 4 ? calendar.date(byAdding: .day, value: -1, to: instant)! : instant
            let parts = calendar.dateComponents([.year, .month, .day], from: day)
            let expected = String(format: "%04d-%02d-%02d", parts.year!, parts.month!, parts.day!)

            #expect(d.dayKey(for: instant) == expected, "\(instant)")
            let start = d.startOfLogicalDay(containing: instant)
            #expect(start <= instant, "\(instant)")
            #expect(calendar.component(.hour, from: start) == 4, "\(instant)")
            #expect(d.dayKey(for: start) == expected, "\(instant)")
        }
    }
}
