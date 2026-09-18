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

    /// Reasons that *begin* an absence but cannot hold one open by themselves.
    ///
    /// They arrive as notifications with no polled counterpart, so believing
    /// them indefinitely means one dropped `didWake` freezes the counter until
    /// the app is relaunched. Presence ends them instead — see
    /// `ActivityEngine.resolveAbsenceIfPossible`.
    static let soft: Set<AbsenceReason> = [.systemSleep, .displaySleep]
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
    /// The same instant on the wall clock, so a relaunch mid-absence can tell
    /// the gap was an absence rather than a missed window of work. Captured
    /// rather than reconstructed: a clock step in between would corrupt it.
    private var absentSinceWall: Date?
    private var absenceReasons: Set<AbsenceReason> = []
    /// Lock and console state are polled ground truth, so they hold an absence
    /// open on their own. The sleep reasons do not.
    private var hasHardAbsenceReason: Bool {
        !absenceReasons.subtracting(AbsenceReason.soft).isEmpty
    }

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

    /// When the current absence began, or `nil` if the user is here.
    var awaySinceWall: Date? { absentSinceWall }

    /// How long until the next tick is worth taking.
    ///
    /// The trick that makes the idle-state interval free: the session counter
    /// grows at most 1:1 with wall time, so the earliest the HUD could possibly
    /// need to appear is `hudWhisper - continuous` from now. Sleeping until then
    /// costs nothing in accuracy and takes the app down to a handful of wakeups
    /// per minute while it has nothing to say.
    var suggestedInterval: TimeInterval {
        if let since = absentSince {
            // The counter is frozen and nothing can change it until the absence
            // becomes a break, so ask for exactly one wakeup, at that instant.
            let remaining = since + thresholds.realBreak - clock.nowSeconds()
            guard remaining > 0 else { return 60 }
            // Unless the HUD is up, where a dropped wake notification would leave
            // a frozen clock on screen: cap the wait so it visibly unfreezes.
            return snapshot.shouldShowHUD ? max(0.25, min(remaining, 60))
                                          : max(0.25, remaining)
        }

        let base: TimeInterval
        switch snapshot.state {
        case .active:    base = snapshot.shouldShowHUD ? 1 : 15
        case .shortIdle: base = 5
        case .realBreak: base = 15
        }
        guard !snapshot.shouldShowHUD, snapshot.state == .active else { return base }
        let untilVisible = thresholds.hudWhisper - counters.continuousWorkSeconds
        // The menu bar carries a minute counter even while the HUD is hidden, so
        // the lazy cadence is clipped to the next whole minute of the session as
        // well. This buys accuracy without buying wakeups: it costs one tick to
        // land on a minute boundary, and fifteen divides sixty, so from there on
        // the rate is the same four wakeups a minute we were already taking.
        // `60 - 0` is 60, not 0, so a session sitting exactly on the boundary
        // asks for the full interval rather than spinning.
        let untilNextMinute = 60 - counters.continuousWorkSeconds.truncatingRemainder(dividingBy: 60)
        return min(base, max(0.25, untilVisible), max(0.25, untilNextMinute))
    }

    func tick() {
        let now = clock.nowSeconds()
        syncPolledPresence(now: now)

        if let since = absentSince, !resolveAbsenceIfPossible(now: now) {
            // Only call it a break while the absence is *unbroken*. An input
            // after it began means the user is demonstrably here and the signal
            // was spurious — a display that slept and woke on a cable change,
            // say; that case resolves itself above at the next reading, and a
            // genuinely idle user still loses the session through `advance`.
            // With a hard reason standing, though, input proves nothing: the
            // idle counter is system-wide, so it is a password at the login
            // window or the other user typing at their own desk.
            let unbroken = hasHardAbsenceReason || now - idleSource.idleSeconds() <= since
            if unbroken, now - since >= thresholds.realBreak { endSessionIfAny() }
            publish()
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
            absenceReasons.insert(reason)
            // Only the *first* reason starts the clock, and `absentSince` — not
            // the reason set — is what says whether one is already running.
            // macOS posts `screensDidSleep` and then `willSleep` for one shut
            // lid, and a dark wake produces further notification pairs; if any
            // of them restarted the clock, a machine that stirs every few
            // minutes would never accumulate five minutes and never take a
            // break.
            if absentSince == nil {
                // Credit everything up to this instant, then freeze. Any interval
                // we cannot observe is handled here rather than by a delta.
                advance(now: now, lNow: now - idleSource.idleSeconds())
                absentSince = now
                absentSinceWall = wallClock.now()
                onSignificantChange?()
            }
            publish()
        } else {
            guard absenceReasons.contains(reason) else { return }
            absenceReasons.remove(reason)
            resolveAbsenceIfPossible(now: now)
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

    /// Ends an absence, but only on proof that the user is back.
    ///
    /// The proof is an input observed *after* the absence began, with no hard
    /// reason still standing. Waiting for an input rather than for a wake
    /// notification is what makes this robust in both directions: a `didWake`
    /// that never arrives cannot freeze the counter forever, and a dark wake —
    /// which produces notifications but no input — cannot rewind the five
    /// minutes. It is also the same arithmetic the plain idle path uses, so a
    /// shut lid and a quiet keyboard are measured the same way.
    ///
    /// The console check is load-bearing: the idle counter is system-wide, so
    /// without it another user's typing at their own desk would end our absence.
    @discardableResult
    private func resolveAbsenceIfPossible(now: Double) -> Bool {
        guard let since = absentSince,
              !hasHardAbsenceReason,
              !sessionState.isScreenLocked,
              sessionState.isOnConsole else { return false }

        let lNow = now - idleSource.idleSeconds()
        guard lNow > since else { return false }

        let away = max(0, lNow - since)
        absentSince = nil
        absentSinceWall = nil
        absenceReasons.subtract(AbsenceReason.soft)
        // Re-seed rather than trusting a delta across the gap: after a wake,
        // the first idle reading may be anything at all.
        tPrev = now
        lPrev = lNow
        if away >= thresholds.realBreak { endSessionIfAny() }
        rollDayIfNeeded()
        onSignificantChange?()
        return true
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

    private func publish() {
        let now = clock.nowSeconds()
        let state: ActivityState
        if let since = absentSince {
            // An absence freezes the counter from its very first instant — the
            // two-minute grace is for someone reading at their desk, not for a
            // shut lid — but it is not a *break* until it has lasted as long as
            // one. Deliberately not routed through the idle ladder below, which
            // would report `.active` for the first two minutes.
            state = now - since >= thresholds.realBreak ? .realBreak : .shortIdle
        } else {
            let idle = max(0, now - lPrev)
            if idle < thresholds.pause {
                state = .active
            } else if idle < thresholds.realBreak {
                state = .shortIdle
            } else {
                state = .realBreak
            }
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
