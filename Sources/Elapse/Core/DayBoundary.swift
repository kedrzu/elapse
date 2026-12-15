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
        var parts = logicalDate(of: date)
        parts.hour = dayStartHour
        parts.minute = 0
        parts.second = 0
        return cal.date(from: parts) ?? cal.startOfDay(for: date)
    }

    /// A sortable `yyyy-MM-dd` key. Stored as a string rather than a `Date` so a
    /// timezone change cannot silently move a stored boundary.
    func dayKey(for date: Date) -> String {
        let parts = logicalDate(of: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    /// The calendar date whose logical day contains `date`: its own local date,
    /// or the one before while the local clock still reads earlier than
    /// `dayStartHour`. Read off the local clock rather than by stepping back
    /// `dayStartHour` absolute hours, which on a DST night lands in the wrong
    /// date for one hour (04:00–04:59 in spring, 03:00–03:59 in autumn).
    private func logicalDate(of date: Date) -> DateComponents {
        let cal = calendar
        let day = cal.component(.hour, from: date) < dayStartHour
            ? cal.date(byAdding: .day, value: -1, to: date) ?? date
            : date
        return cal.dateComponents([.year, .month, .day], from: day)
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
