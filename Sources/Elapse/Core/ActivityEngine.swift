import Foundation

/// The counters that outlive a launch.
struct Counters: Sendable, Equatable {
    var dayKey: String = ""
    var todayActiveSeconds: TimeInterval = 0
    var longestSessionToday: TimeInterval = 0
    var breaksToday: Int = 0
    var continuousWorkSeconds: TimeInterval = 0
}

/// Reasons the user is known to be away, independent of idle time.
///
/// Idle time alone cannot tell "standing at the login window" from "working" —
/// typing a password is an input event like any other — so these are tracked
/// separately and any one of them is enough to stop counting.
enum AbsenceReason: String, Sendable, CaseIterable {
    case systemSleep
    case displaySleep
    case screenLocked
    /// Another user is in front of the machine. The idle counter is system-wide,
    /// so without this their typing would be credited to us.
    case userSwitched
}

@MainActor
final class ActivityEngine {

    // MARK: Seams

    private let clock: any MonotonicClock
    private let idleSource: any IdleTimeSource
    private let sessionState: any SessionStateSource
    private let wallClock: any WallClock

    var thresholds: Thresholds {
        didSet { day.dayStartHour = thresholds.dayStartHour; publish() }
    }
    private var day: DayBoundary

    // MARK: State

    /// Monotonic time of the previous observation.
    private var tPrev: Double
    /// Instant of the last input, as observed at `tPrev`.
    private var lPrev: Double
    /// When presence was lost, monotonic. `nil` means the user is here.
    private var absentSince: Double?
    private var absenceReasons: Set<AbsenceReason> = []

    private var counters: Counters

    private(set) var snapshot = EngineSnapshot()
    /// Called whenever the snapshot changes in a way the UI would notice.
    var onChange: ((EngineSnapshot) -> Void)?
    /// Called when something happened that should be written to disk promptly.
    var onSignificantChange: (() -> Void)?

    // MARK: Init

    init(clock: any MonotonicClock,
         idleSource: any IdleTimeSource,
         sessionState: any SessionStateSource,
         wallClock: any WallClock,
         thresholds: Thresholds = .default,
         restoring restored: Counters? = nil) {
        self.clock = clock
        self.idleSource = idleSource
        self.sessionState = sessionState
        self.wallClock = wallClock
        self.thresholds = thresholds
        self.day = DayBoundary(dayStartHour: thresholds.dayStartHour, wallClock: wallClock)

        let now = clock.nowSeconds()
        self.tPrev = now
        self.lPrev = now - idleSource.idleSeconds()

        var c = restored ?? Counters()
        let todayKey = day.dayKey(for: wallClock.now())
        if c.dayKey.isEmpty || day.isLaterDay(todayKey, than: c.dayKey) {
            c = Counters(dayKey: todayKey, continuousWorkSeconds: c.continuousWorkSeconds)
        }
        c.dayKey = todayKey
        self.counters = c

        publish()
    }

    // MARK: Public surface

    var currentCounters: Counters { counters }

    /// How long until the next tick is worth taking.
    ///
    /// The trick that makes the idle-state interval free: the session counter
    /// grows at most 1:1 with wall time, so the earliest the HUD could possibly
    /// need to appear is `hudWhisper - continuous` from now. Sleeping until then
    /// costs nothing in accuracy and takes the app down to a handful of wakeups
    /// per minute while it has nothing to say.
    var suggestedInterval: TimeInterval {
        let base: TimeInterval
        switch snapshot.state {
        case .active:    base = snapshot.shouldShowHUD ? 1 : 15
        case .shortIdle: base = 5
        case .realBreak: base = 15
        }
        guard !snapshot.shouldShowHUD, snapshot.state == .active else { return base }
        let untilVisible = thresholds.hudWhisper - counters.continuousWorkSeconds
        return min(base, max(0.25, untilVisible))
    }

    func tick() {
        let now = clock.nowSeconds()
        syncPolledPresence(now: now)

        if let since = absentSince {
            if now - since >= thresholds.realBreak { endSessionIfAny() }
            publish(idleOverride: now - since)
            return
        }

        advance(now: now, lNow: now - idleSource.idleSeconds())
        publish()
    }

    /// Called by the system-event observer for the things notifications tell us
    /// about: sleep, display sleep, session switching.
    func setAbsence(_ reason: AbsenceReason, _ absent: Bool) {
        let now = clock.nowSeconds()
        if absent {
            guard !absenceReasons.contains(reason) else { return }
            let wasPresent = absenceReasons.isEmpty
            absenceReasons.insert(reason)
            if wasPresent {
                // Credit everything up to this instant, then freeze. Any interval
                // we cannot observe is handled here rather than by a delta.
                advance(now: now, lNow: now - idleSource.idleSeconds())
                absentSince = now
                onSignificantChange?()
            }
            publish()
        } else {
            guard absenceReasons.contains(reason) else { return }
            absenceReasons.remove(reason)
            guard absenceReasons.isEmpty, let since = absentSince else { publish(); return }
            let away = now - since
            absentSince = nil
            // Re-seed rather than trusting a delta across the gap: after a wake,
            // the first idle reading may be anything at all.
            tPrev = now
            lPrev = now - idleSource.idleSeconds()
            if away >= thresholds.realBreak { endSessionIfAny() }
            rollDayIfNeeded()
            onSignificantChange?()
            publish()
        }
    }

    /// Ends the current session by hand (menu action). Does not count as a break.
    func resetSession() {
        counters.longestSessionToday = max(counters.longestSessionToday, counters.continuousWorkSeconds)
        counters.continuousWorkSeconds = 0
        let now = clock.nowSeconds()
        tPrev = now
        lPrev = now - idleSource.idleSeconds()
        onSignificantChange?()
        publish()
    }

    // MARK: Presence

    private func syncPolledPresence(now: Double) {
        // The session dictionary is the source of truth for lock and console
        // state; the distributed notifications are only a nudge to tick sooner.
        setAbsence(.screenLocked, sessionState.isScreenLocked)
        setAbsence(.userSwitched, !sessionState.isOnConsole)
    }

    // MARK: Accounting

    private func advance(now: Double, lNow rawLNow: Double) {
        guard now > tPrev else {
            tPrev = now
            lPrev = max(lPrev, rawLNow)
            return
        }
        // The last-input instant can only move forward. Clamping absorbs the
        // millisecond-scale jitter in the HID counter and guarantees `lPrev`
        // never walks backwards, which the credit maths relies on.
        let lNow = max(rawLNow, lPrev)
        let window = now - tPrev
        let pause = thresholds.pause

        let credit = ActivityAccounting.creditedSeconds(tPrev: tPrev, lPrev: lPrev,
                                                        tNow: now, lNow: lNow, pause: pause)
        let gap = ActivityAccounting.silentGap(lPrev: lPrev, lNow: lNow)

        if lNow > lPrev, gap >= thresholds.realBreak {
            // A break began *and ended* inside this window — the tick was late.
            // Split the credit either side of it.
            let graceTail = max(0, min(min(lPrev + pause, lNow), now) - tPrev)
            let fresh = max(0, credit - graceTail)
            counters.continuousWorkSeconds += graceTail
            endSessionIfAny()
            counters.continuousWorkSeconds += fresh
            onSignificantChange?()
        } else {
            counters.continuousWorkSeconds += credit
            if now - lNow >= thresholds.realBreak {
                endSessionIfAny()
            }
        }

        addToDay(credit, windowSeconds: window)

        tPrev = now
        lPrev = lNow
    }

    private func endSessionIfAny() {
        guard counters.continuousWorkSeconds > 0 else { return }
        counters.longestSessionToday = max(counters.longestSessionToday, counters.continuousWorkSeconds)
        counters.continuousWorkSeconds = 0
        counters.breaksToday += 1
        onSignificantChange?()
    }

    private func addToDay(_ credit: Double, windowSeconds: Double) {
        let wallNow = wallClock.now()
        let keyNow = day.dayKey(for: wallNow)
        let keyStart = windowSeconds > 0
            ? day.dayKey(for: wallNow.addingTimeInterval(-windowSeconds))
            : keyNow

        guard day.isLaterDay(keyNow, than: counters.dayKey) else {
            counters.todayActiveSeconds += credit
            return
        }

        // The day rolled. Only the part of this window that falls after the
        // boundary belongs to the new day; the session counter is untouched,
        // because 03:55 to 04:10 is one session however the days are bucketed.
        var after = credit
        if keyStart != keyNow, windowSeconds > 0 {
            let boundary = day.startOfLogicalDay(containing: wallNow)
            let fraction = min(1, max(0, wallNow.timeIntervalSince(boundary) / windowSeconds))
            after = credit * fraction
        }
        rollDay(to: keyNow)
        counters.todayActiveSeconds += after
    }

    private func rollDayIfNeeded() {
        let keyNow = day.dayKey(for: wallClock.now())
        if day.isLaterDay(keyNow, than: counters.dayKey) { rollDay(to: keyNow) }
    }

    /// A session in flight carries into the new day, so it seeds the new day's
    /// longest rather than being discarded.
    private func rollDay(to key: String) {
        counters.dayKey = key
        counters.todayActiveSeconds = 0
        counters.breaksToday = 0
        counters.longestSessionToday = counters.continuousWorkSeconds
        onSignificantChange?()
    }

    // MARK: Publishing

    private func publish(idleOverride: Double? = nil) {
        let idle = idleOverride ?? max(0, clock.nowSeconds() - lPrev)
        let state: ActivityState
        if absentSince != nil {
            state = .realBreak
        } else if idle < thresholds.pause {
            state = .active
        } else if idle < thresholds.realBreak {
            state = .shortIdle
        } else {
            state = .realBreak
        }

        let next = EngineSnapshot(
            state: state,
            continuousWorkSeconds: counters.continuousWorkSeconds,
            todayActiveSeconds: counters.todayActiveSeconds,
            longestSessionToday: counters.longestSessionToday,
            breaksToday: counters.breaksToday,
            intensity: thresholds.intensity(forSession: counters.continuousWorkSeconds)
        )
        guard next != snapshot else { return }
        snapshot = next
        onChange?(next)
    }
}
