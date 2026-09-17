import Foundation

/// Where the user is, as far as Elapse can tell from idle time alone.
enum ActivityState: String, Sendable {
    /// Input recently enough that we count this as working.
    case active
    /// Quiet, but not long enough to call it a break. The counter freezes; the
    /// session survives. Two minutes of reading a document is not a break.
    case shortIdle
    /// Quiet long enough to assume the user left. The session resets.
    case realBreak
}

/// How loudly the HUD is currently speaking. Derived purely from how long the
/// current session has run — there is no alarm state and never will be.
enum HUDIntensity: Int, Sendable, Comparable {
    case hidden
    /// Just below the threshold: barely visible, session time only.
    case whisper
    case normal
    case elevated
    /// Past 75 minutes. Adds a slow "breath", nothing more.
    case insistent

    static func < (a: HUDIntensity, b: HUDIntensity) -> Bool { a.rawValue < b.rawValue }

    /// Window alpha dims the *text* as much as the glass, so it is a poor
    /// lever for subtlety — at 0.7 the numbers wash out against their own
    /// backing. Past the whisper tier the pill stays essentially opaque and the
    /// progression is carried by weight and size instead.
    var alpha: Double {
        switch self {
        case .hidden:    return 0.0
        case .whisper:   return 0.50
        case .normal:    return 0.95
        case .elevated:  return 0.98
        case .insistent: return 1.00
        }
    }
}

/// Every tunable in one value so the engine can be driven with scaled-down
/// thresholds in tests and under `ELAPSE_FAST`.
struct Thresholds: Sendable, Equatable {
    /// Idle beyond this freezes the counter (but keeps the session).
    var pause: TimeInterval = 120
    /// Idle beyond this ends the session.
    var realBreak: TimeInterval = 300
    /// Session length at which the HUD becomes readable.
    var hudShow: TimeInterval = 45 * 60
    /// Session length at which the HUD first becomes faintly present, so that
    /// reaching `hudShow` is an arrival rather than an event.
    var hudWhisper: TimeInterval = 40 * 60
    var elevated: TimeInterval = 60 * 60
    var insistent: TimeInterval = 75 * 60
    /// The hour at which the daily total rolls over. 4am, not midnight, so a
    /// session that runs past midnight does not zero the day mid-work.
    var dayStartHour: Int = 4

    static let `default` = Thresholds()

    /// Shrinks every duration by `factor` so a full session cycle can be walked
    /// through by hand in a minute. Used by `ELAPSE_FAST=1`.
    func accelerated(by factor: Double) -> Thresholds {
        guard factor > 1 else { return self }
        var t = self
        t.pause /= factor
        t.realBreak /= factor
        t.hudShow /= factor
        t.hudWhisper /= factor
        t.elevated /= factor
        t.insistent /= factor
        return t
    }

    func intensity(forSession seconds: TimeInterval) -> HUDIntensity {
        if seconds >= insistent { return .insistent }
        if seconds >= elevated  { return .elevated }
        if seconds >= hudShow   { return .normal }
        if seconds >= hudWhisper { return .whisper }
        return .hidden
    }
}

/// What the UI is allowed to know. Deliberately a value type: the HUD renders
/// from a snapshot and never reaches into the engine.
struct EngineSnapshot: Sendable, Equatable {
    var state: ActivityState = .active
    var continuousWorkSeconds: TimeInterval = 0
    var todayActiveSeconds: TimeInterval = 0
    var longestSessionToday: TimeInterval = 0
    var breaksToday: Int = 0
    var intensity: HUDIntensity = .hidden

    var shouldShowHUD: Bool { intensity > .hidden }
}
