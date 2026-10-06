import Foundation

// The five places the engine touches the outside world. Everything below this
// line is injectable, which is what keeps Core free of AppKit and testable as
// plain arithmetic.

/// A clock that only ever moves forward, immune to NTP steps and manual clock
/// changes.
protocol MonotonicClock: Sendable {
    func nowSeconds() -> Double
}

/// Seconds since the last hardware input, system-wide.
protocol IdleTimeSource: Sendable {
    func idleSeconds() -> TimeInterval
}

/// Whether this login session is the one in front of the human right now.
protocol SessionStateSource: Sendable {
    var isScreenLocked: Bool { get }
    var isOnConsole: Bool { get }
}

/// The application in front of the user, by bundle identifier. `nil` when the
/// system cannot say — which the engine reads as "nothing to exclude".
protocol FrontmostAppSource: Sendable {
    var frontmostBundleID: String? { get }
}

/// Calendar time. Used for bucketing days and for timestamps — never for
/// measuring an interval.
protocol WallClock: Sendable {
    func now() -> Date
    var timeZone: TimeZone { get }
}

/// `CLOCK_MONOTONIC_RAW` on Darwin increments while the system is asleep, which
/// is exactly what we want: a three-hour sleep must *look* like three hours so
/// the break logic fires. `CLOCK_UPTIME_RAW` (what `SuspendingClock` uses) stops
/// during sleep and would resume yesterday evening's counter in the morning.
struct SystemMonotonicClock: MonotonicClock {
    func nowSeconds() -> Double {
        Double(clock_gettime_nsec_np(CLOCK_MONOTONIC_RAW)) / 1_000_000_000
    }
}

struct SystemWallClock: WallClock {
    func now() -> Date { Date() }
    var timeZone: TimeZone { TimeZone.current }
}
