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

/// Why a break is on screen — which is also how it is drawn, and how often it
/// needs a wakeup.
enum BreakKind: Sendable, Equatable {
    /// Silence past `pause`. The counter stands still but the session is alive.
    case paused
    /// Silence past `realBreak` with the screen on. The session is closed, and
    /// somebody may well be looking at the pill, so the counter ticks.
    case away
    /// Display sleep, system sleep, a locked screen, another user's session:
    /// nobody can see the pill, so it need not tick at all.
    case screenOff
    /// The user is back. The number is frozen and the pill is on its way out —
    /// the one moment it is worth reading.
    case returned
}

/// What the pill is saying. The single place display policy is decided; the HUD
/// switches on this value and never re-derives it from a counter.
///
/// It has to be a decision rather than a derivation because `endSessionIfAny`
/// zeroes `continuousWorkSeconds` at the exact instant a break becomes worth
/// showing. Anything downstream that asked the counter would watch the pill
/// vanish precisely when it had something to say.
enum HUDPresentation: Sendable, Equatable {
    case hidden
    /// Sitting, past the threshold. One state, not a ladder: the pill looks and
    /// behaves the same at forty-five minutes and at two hours, because how long
    /// it has been is what the number is for. Nothing appears before the
    /// threshold either — a pill that fades in early, greyed out and missing
    /// half its content, does not read as tact but as a bug, and it spends the
    /// one moment of attention this app may ask for on a number nobody asked to
    /// see yet. The arrival *is* the event.
    case session
    case onBreak(BreakKind)

    /// Whether a number on screen is moving under its own steam. Nothing else
    /// holds App Nap off during a break — the activity state is `.realBreak`,
    /// which is exactly when the assertion is normally released.
    var breakTicks: Bool {
        if case .onBreak(let kind) = self { return kind != .screenOff }
        return false
    }

    var isBreak: Bool {
        if case .onBreak = self { return true }
        return false
    }
}

/// Every tunable in one value so the engine can be driven with scaled-down
/// thresholds in tests and under `ELAPSE_FAST`.
struct Thresholds: Sendable, Equatable {
    /// Idle beyond this freezes the counter (but keeps the session).
    var pause: TimeInterval = 120
    /// Idle beyond this ends the session.
    var realBreak: TimeInterval = 300
    /// Session length at which the HUD appears, fully formed.
    var hudShow: TimeInterval = 45 * 60
    /// How long the break summary stays up after the user comes back.
    ///
    /// Deliberately absent from `accelerated(by:)`: this is reading time for a
    /// human, not a threshold of work, and 0.13s under `ELAPSE_FAST` would be
    /// impossible to check by hand — which is the one thing the flag is for.
    var breakLinger: TimeInterval = 8
    /// How long the session pill stays up after a pause the user simply came
    /// back from.
    ///
    /// Shorter than `breakLinger` because there is nothing to read: the pill has
    /// already gone back to saying what it says all day, and these seconds exist
    /// only so it does not vanish in the same frame the keyboard was touched.
    /// Excluded from `accelerated(by:)` for the same reason as `breakLinger`.
    var resumeLinger: TimeInterval = 4
    /// How long after the user came back a break is still worth showing.
    ///
    /// The boundary of the guarantee that every break reaches the screen. The
    /// guarantee is *every break gets its seconds*, not *every break gets them
    /// whenever we happen to notice it*: a summary is worth reading while the
    /// return it describes is the last thing that happened, and a pill
    /// announcing a break from a quarter of an hour ago is lying about the
    /// present. That judgement was already being made — in `endBreakDisplay`,
    /// where the boundary was the linger itself, eight seconds, which is
    /// shorter than the tick cadence behind a dark screen and so threw away
    /// breaks the app had simply been too lazy to look at.
    ///
    /// Excluded from `accelerated(by:)` for the same reason as both lingers:
    /// human attention, not a threshold of work. Two seconds under
    /// `ELAPSE_FAST` would make this boundary cut away precisely the behaviour
    /// the flag exists to let you watch.
    var breakRecall: TimeInterval = 120
    /// The hour at which the daily total rolls over. 4am, not midnight, so a
    /// session that runs past midnight does not zero the day mid-work.
    var dayStartHour: Int = 4

    /// `realBreak`, but for deciding whether a session survives a relaunch.
    ///
    /// A separate value because it answers a different question. `realBreak`
    /// asks "has the user been silent long enough to call it a break", which is
    /// behaviour worth walking through in a minute under `ELAPSE_FAST`.
    /// `recoveryBreak` asks "may the session on disk be trusted", and shrinking
    /// *that* by sixty makes the dev loop destroy the state it is meant to be
    /// exercising: a rebuild takes tens of seconds, five seconds of tolerance
    /// cannot survive it.
    var recoveryBreak: TimeInterval = 300
    /// How long a gap after a deliberate quit still counts as the same session.
    ///
    /// Wider than `recoveryBreak` because a clean shutdown is evidence in its
    /// own right: the app was told to stop, wrote a final snapshot, and the time
    /// since is a rebuild or an update rather than an unobserved absence. The
    /// gap itself is still credited by the ordinary arithmetic, which gives a
    /// blind interval at most `pause` — so a wider window buys continuity, not
    /// invented work.
    var cleanRestartWindow: TimeInterval = 600

    static let `default` = Thresholds()

    /// Shrinks every duration by `factor` so a full session cycle can be walked
    /// through by hand in a minute. Used by `ELAPSE_FAST=1`.
    ///
    /// `breakLinger`, `resumeLinger`, `breakRecall`, `recoveryBreak` and
    /// `cleanRestartWindow` are deliberately left alone — see each for why.
    func accelerated(by factor: Double) -> Thresholds {
        guard factor > 1 else { return self }
        var t = self
        t.pause /= factor
        t.realBreak /= factor
        t.hudShow /= factor
        return t
    }

    /// Whether a session this long has earned the pill.
    func showsHUD(forSession seconds: TimeInterval) -> Bool { seconds >= hudShow }
}

/// What the UI is allowed to know. Deliberately a value type: the HUD renders
/// from a snapshot and never reaches into the engine.
struct EngineSnapshot: Sendable, Equatable {
    var state: ActivityState = .active
    var continuousWorkSeconds: TimeInterval = 0
    var todayActiveSeconds: TimeInterval = 0
    var longestSessionToday: TimeInterval = 0
    var breaksToday: Int = 0
    /// Seconds since the last real input before the break on display, frozen at
    /// the moment the user came back. Zero when there is no break to show.
    var breakSeconds: TimeInterval = 0
    /// The session that break interrupted, trimmed to the last real input — the
    /// same number `longestSessionToday` was given. Zero when there is no break.
    var sessionBeforeBreak: TimeInterval = 0
    var presentation: HUDPresentation = .hidden
    /// An excluded app is running, and the pill stays off screen whatever
    /// `presentation` says. Kept apart rather than folded into `.hidden`: the
    /// menu bar goes on counting the break, and the HUD's latch must not read
    /// a film as the end of the session it was asked to keep quiet about.
    var excludedAppRunning = false

    var shouldShowHUD: Bool { presentation != .hidden }
}
