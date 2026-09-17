import Foundation

/// Buckets wall-clock instants into logical days.
///
/// The day starts at 4am rather than midnight, so a session that runs past
/// midnight does not have the daily total zeroed underneath it mid-work.
struct DayBoundary: Sendable {
    var dayStartHour: Int
    var wallClock: any WallClock

    init(dayStartHour: Int, wallClock: any WallClock) {
        self.dayStartHour = dayStartHour
        self.wallClock = wallClock
    }

    private var calendar: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = wallClock.timeZone
        return c
    }

    /// The instant a given date's logical day began.
    ///
    /// Built from date components rather than by adding `dayStartHour * 3600`
    /// to midnight. On a spring-forward day the local day is 23 hours long, so
    /// adding four *absolute* hours to midnight lands at 05:00, not 04:00.
    func startOfLogicalDay(containing date: Date) -> Date {
        let cal = calendar
        let shifted = date.addingTimeInterval(-Double(dayStartHour) * 3600)
        var parts = cal.dateComponents([.year, .month, .day], from: shifted)
        parts.hour = dayStartHour
        parts.minute = 0
        parts.second = 0
        return cal.date(from: parts) ?? cal.startOfDay(for: shifted)
    }

    /// A sortable `yyyy-MM-dd` key. Stored as a string rather than a `Date` so a
    /// timezone change cannot silently move a stored boundary.
    func dayKey(for date: Date) -> String {
        let cal = calendar
        let shifted = date.addingTimeInterval(-Double(dayStartHour) * 3600)
        let parts = cal.dateComponents([.year, .month, .day], from: shifted)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// Whether `new` is a *later* day than `stored`.
    ///
    /// Deliberately a strict ordering rather than an inequality: flying west
    /// can move the local day backwards, and a plain `!=` would zero the daily
    /// total on landing.
    func isLaterDay(_ new: String, than stored: String) -> Bool {
        new > stored
    }
}
