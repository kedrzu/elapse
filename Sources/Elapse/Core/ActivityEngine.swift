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
    /// An application the user has marked as not-work is running. Hard, like
    /// the lock: it is polled every tick, so it cannot go stale — and input
    /// while it stands is exactly the input that must not count.
    case excludedApp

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
    private let runningApps: any RunningAppsSource
    private let wallClock: any WallClock

    /// Applications whose running is a break, by bundle identifier. Set from
    /// outside, like `displayGranularity`; picked up at the next tick.
    var excludedBundleIDs: Set<String> = []

    var thresholds: Thresholds {
        didSet { day.dayStartHour = thresholds.dayStartHour; publish() }
    }
    private var day: DayBoundary

    // MARK: State

    /// Monotonic time of the previous observation.
    private var tPrev: Double
    /// Instant of the last input, as observed at `tPrev`.
    private var lPrev: Double
    /// The same instant on the wall clock. Kept in step with `lPrev` so the
    /// day-boundary check in `trimToday` — and the on-disk snapshot — can ask
    /// which logical day the last input belonged to.
    private(set) var lastInputWall: Date
    /// When presence was lost, monotonic. `nil` means the user is here.
    private var absentSince: Double?
    /// The same instant on the wall clock, so a relaunch mid-absence can tell
    /// the gap was an absence rather than a missed window of work. Captured
    /// rather than reconstructed: a clock step in between would corrupt it.
    private var absentSinceWall: Date?
    private var absenceReasons: Set<AbsenceReason> = []
    /// Grace already credited when the counter froze for an absence. A shut lid
    /// stops the clock where it stands, so this is usually *less* than the full
    /// grace period — and trimming the full period would steal real work.
    private var graceAtFreeze: TimeInterval = 0
    /// Lock and console state are polled ground truth, so they hold an absence
    /// open on their own. The sleep reasons do not.
    private var hasHardAbsenceReason: Bool {
        !absenceReasons.subtracting(AbsenceReason.soft).isEmpty
    }
    /// An excluded app is running: the user is somewhere they asked not to be
    /// counted, and the pill keeps off the screen until they leave.
    private var excludedAppRunning: Bool { absenceReasons.contains(.excludedApp) }
    /// How long the current absence lasts before it is a break.
    ///
    /// An excluded app gets the pause threshold rather than the break one. The
    /// user is not away from the desk, they have chosen to stop working — and a
    /// second episode started two minutes after the first would otherwise leave
    /// a session of two minutes behind it. The pause is still there as a
    /// debounce: opening the player for a moment does not cost the session.
    private var absenceBreakThreshold: TimeInterval {
        excludedAppRunning ? thresholds.pause : thresholds.realBreak
    }

    private var counters: Counters

    /// When the session in flight began, on the wall clock. `nil` when there is
    /// no session.
    ///
    /// Nothing in the accounting needs this — the counter is the truth and it is
    /// built from monotonic deltas. It exists so a session has an identity that
    /// survives the app not running, which a counter alone cannot give it.
    private(set) var sessionStartedWall: Date?

    // MARK: Break display
    //
    // A break is worth putting on screen, and the counter it would be measured
    // against is zeroed at the very instant it becomes worth putting on screen.
    // These values are what survives `endSessionIfAny`.

    /// The last real input before the break on display, monotonic. `nil` means
    /// there is no break to show.
    private var breakSince: Double?
    /// When the user came back, monotonic. Set while `breakSince` still stands,
    /// which is what freezes the number and starts the linger.
    private var breakEndedAt: Double?
    /// The interrupted session, trimmed to the last real input.
    private var sessionBeforeBreak: TimeInterval = 0
    /// Whether the break on display took its session with it.
    ///
    /// A pause and a real break are the same three values above right up to the
    /// moment the user comes back, and then they are opposite events: one has a
    /// number worth reading, the other is simply over. Nothing already here can
    /// tell them apart — `beginBreakDisplay` seeds `sessionBeforeBreak` from the
    /// live counter for a plain pause too, and the counter itself starts growing
    /// again inside the very tick that notices the return.
    private var breakClosedSession = false
    /// When the break on display was first published, monotonic.
    ///
    /// The third anchor, and the only one that measures screen time rather than
    /// the time of an event. The linger runs from the later of two instants —
    /// the return and the first frame — and that is the whole guarantee: a tick
    /// arriving a minute after the user came back finds the linger already spent
    /// in the past, and the break still gets its eight seconds, because they are
    /// counted from the frame it appeared in.
    ///
    /// *Published*, not *painted*: `HUDController`'s `hiddenUntilNextSession`
    /// latch can still swallow it, and `Core` has no business knowing that latch
    /// exists. A deliberate approximation — the latch is the user asking in as
    /// many words to be left alone, and that request outranks the guarantee.
    private var breakShownAt: Double?
    /// Whether the pill had said anything about this break before the user came
    /// back.
    ///
    /// Frozen at the moment of return rather than derived from `breakShownAt`,
    /// which keeps moving: a break discovered *after* the fact acquires a first
    /// frame one tick later, and a predicate reading the anchor directly would
    /// flip from "nobody saw it" to "it was on screen all along" between two
    /// frames — turning the pause pill into the work pill in front of the user.
    private var breakSeenLive = false

    /// A second of slack, because `now - idleSeconds()` is two clocks subtracted
    /// from one another and drifts by milliseconds between readings. Without it
    /// that drift would read as "the user is back" and freeze a live counter.
    private let inputEpsilon: TimeInterval = 1

    /// Nobody can see the screen: it is asleep, locked, or showing another
    /// user's session. Not the same thing as "absent" — a dropped `didWake`
    /// leaves an absence standing with no reason behind it, and in that case the
    /// screen is demonstrably on. So it is with an excluded app running — the
    /// pill is kept off it for a different reason, `excludedAppRunning`, and the
    /// menu bar still counts the break.
    private var screenIsOff: Bool { !absenceReasons.subtracting([.excludedApp]).isEmpty }

    /// The finest unit the HUD is currently showing, in seconds: 1 when the user
    /// wants seconds, 60 when they do not. The break counter is the only readout
    /// whose cadence nothing else already pins, which is the whole reason the
    /// engine has to know this. A scalar rather than a `TimeFormatter`, because
    /// `Core` owning a type from `HUD` inverts the layering this project is
    /// built on.
    var displayGranularity: TimeInterval = 1

    private(set) var snapshot = EngineSnapshot()
    /// Called whenever the snapshot changes in a way the UI would notice.
    var onChange: ((EngineSnapshot) -> Void)?
    /// Called when something happened that should be written to disk promptly.
    var onSignificantChange: (() -> Void)?
    /// Called for anything that belongs in the durable event log. Rare by
    /// construction — a handful of calls an hour — so the sink may write
    /// straight through.
    var onEvent: ((SessionEvent) -> Void)?

    // MARK: Init

    init(clock: any MonotonicClock,
         idleSource: any IdleTimeSource,
         sessionState: any SessionStateSource,
         runningApps: any RunningAppsSource,
         wallClock: any WallClock,
         thresholds: Thresholds = .default,
         restoring restored: Counters? = nil,
         sessionStartedWall restoredStart: Date? = nil) {
        self.clock = clock
        self.idleSource = idleSource
        self.sessionState = sessionState
        self.runningApps = runningApps
        self.wallClock = wallClock
        self.thresholds = thresholds
        self.day = DayBoundary(dayStartHour: thresholds.dayStartHour, wallClock: wallClock)

        let now = clock.nowSeconds()
        let idle = idleSource.idleSeconds()
        self.tPrev = now
        self.lPrev = now - idle
        self.lastInputWall = wallClock.now().addingTimeInterval(-idle)

        var c = restored ?? Counters()
        let todayKey = day.dayKey(for: wallClock.now())
        if c.dayKey.isEmpty || day.isLaterDay(todayKey, than: c.dayKey) {
            c = Counters(dayKey: todayKey, continuousWorkSeconds: c.continuousWorkSeconds)
        }
        c.dayKey = todayKey
        self.counters = c

        // Only meaningful while a session is actually in flight: a restore that
        // dropped the session must not leave its start time standing. A state
        // file written before the anchor existed gets one reconstructed from the
        // counter, which is what the counter always implied anyway.
        if c.continuousWorkSeconds > 0 {
            self.sessionStartedWall = restoredStart
                ?? wallClock.now().addingTimeInterval(-c.continuousWorkSeconds)
        }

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
    /// need to appear is `hudShow - continuous` from now. Sleeping until then
    /// costs nothing in accuracy and takes the app down to a handful of wakeups
    /// per minute while it has nothing to say.
    var suggestedInterval: TimeInterval {
        // A break on screen is the one readout that moves while every counter
        // stands still, so it is settled before the absence shortcut below.
        if case .onBreak(let kind) = snapshot.presentation {
            if let deadline = breakDisplayDeadline {
                // Frozen at the moment of return and on its way out: the number
                // stands still, so the only thing left to time is the deadline.
                // `.paused` lands here too — a pause discovered after the fact
                // is every bit as frozen as a summary.
                return max(0.25, min(deadline - clock.nowSeconds(), 1))
            }
            switch kind {
            case .paused, .away:
                return breakTickInterval
            case .screenOff, .returned:
                // `.returned` without a deadline cannot happen: the kind is a
                // function of `breakEndedAt`, which is what makes the deadline.
                break                       // nobody is watching; fall through
            }
        }

        if let since = absentSince {
            // The counter is frozen and nothing can change it until the absence
            // becomes a break, so ask for exactly one wakeup, at that instant.
            let remaining = since + absenceBreakThreshold - clock.nowSeconds()
            guard remaining > 0 else { return screenIsOff ? 60 : breakTickInterval }
            // The cap exists for the dropped wake notification that would leave
            // a frozen clock on screen: bound the wait so it visibly unfreezes.
            // With the screen off there is no clock to see, and a lid shut
            // overnight would cost six hundred wakeups to prove it.
            return screenIsOff ? max(0.25, remaining) : max(0.25, min(remaining, 60))
        }

        let base: TimeInterval
        switch snapshot.state {
        case .active:    base = snapshot.shouldShowHUD ? 1 : 15
        case .shortIdle: base = 5
        case .realBreak: base = 15
        }
        guard !snapshot.shouldShowHUD, snapshot.state == .active else { return base }
        let untilVisible = thresholds.hudShow - counters.continuousWorkSeconds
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

    /// How often a live break counter needs redrawing. Lands *on* the unit
    /// rather than a moment past it, the same trick the menu-bar clipping uses.
    ///
    /// With an excluded app running the pill is off screen and only the menu
    /// bar is counting, in whole minutes — a film watched with seconds switched
    /// on would otherwise cost a wakeup every second of it.
    private var breakTickInterval: TimeInterval {
        let unit = excludedAppRunning ? 60 : displayGranularity
        guard unit > 1 else { return 1 }
        guard let since = breakSince else { return unit }
        let elapsed = max(0, clock.nowSeconds() - since)
        return max(0.25, unit - elapsed.truncatingRemainder(dividingBy: unit))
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
            if unbroken, now - since >= absenceBreakThreshold {
                endSessionIfAny(trimming: graceAtFreeze)
            }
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
                graceAtFreeze = min(thresholds.pause, max(0, now - lPrev))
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
    ///
    /// Trimmed by the same rule as a break, which in practice takes off nothing:
    /// the click that gets here is itself an HID event, so there is no grace
    /// standing behind it.
    func resetSession() {
        let now = clock.nowSeconds()
        let grace = min(creditedGrace(now: now), counters.continuousWorkSeconds)
        let length = counters.continuousWorkSeconds - grace
        if counters.continuousWorkSeconds > 0 {
            emit(.sessionEnded, at: wallClock.now(), seconds: length, reason: "manual")
        }
        counters.longestSessionToday = max(counters.longestSessionToday, length)
        counters.continuousWorkSeconds = 0
        sessionStartedWall = nil
        trimToday(by: grace)
        tPrev = now
        setLastInput(now - idleSource.idleSeconds(), now: now)
        // A reset by hand is not a break and must not leave a summary behind —
        // including one the marker above has just discovered on its way past.
        // Hence after `setLastInput` rather than before it.
        clearBreakDisplay()
        onSignificantChange?()
        publish()
    }

    // MARK: Presence

    private func syncPolledPresence(now: Double) {
        // The session dictionary is the source of truth for lock and console
        // state; the distributed notifications are only a nudge to tick sooner.
        setAbsence(.screenLocked, sessionState.isScreenLocked)
        setAbsence(.userSwitched, !sessionState.isOnConsole)
        // Polled rather than driven by the launch and terminate notifications,
        // which only ask for this tick sooner: a list edited while the app is
        // running has no notification of its own.
        setAbsence(.excludedApp, !runningApps.runningBundleIDs.isDisjoint(with: excludedBundleIDs))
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
        // Read before the re-seed below wipes the two values it is derived from.
        let grace = graceAtFreeze
        absentSince = nil
        absentSinceWall = nil
        graceAtFreeze = 0
        absenceReasons.subtract(AbsenceReason.soft)
        if away >= thresholds.realBreak { endSessionIfAny(trimming: grace) }
        // Re-seed rather than trusting a delta across the gap: after a wake,
        // the first idle reading may be anything at all.
        tPrev = now
        setLastInput(lNow, now: now)
        rollDayIfNeeded()
        onSignificantChange?()
        return true
    }

    // MARK: Accounting

    private func advance(now: Double, lNow rawLNow: Double) {
        guard now > tPrev else {
            tPrev = now
            setLastInput(max(lPrev, rawLNow), now: now)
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
        // Grace standing behind the *older* input — the one whose session is
        // about to end. Both `endSessionIfAny` calls below are reached only once
        // the silence has passed the break threshold, so this comes out as the
        // full grace period.
        let grace = min(pause, max(0, now - lPrev))

        if lNow > lPrev, gap >= thresholds.realBreak {
            // A break began *and ended* inside this window — the tick was late.
            // Split the credit either side of it.
            let graceTail = max(0, min(min(lPrev + pause, lNow), now) - tPrev)
            let fresh = max(0, credit - graceTail)
            counters.continuousWorkSeconds += graceTail
            // Either half can be the first credit its session ever gets, so both
            // ask. The instants differ: the older session ran out where its
            // grace did, the fresh one runs to `now`.
            beginSessionIfNeeded(creditedTo: min(min(lPrev + pause, lNow), now), now: now)
            endSessionIfAny(trimming: grace)
            counters.continuousWorkSeconds += fresh
            beginSessionIfNeeded(creditedTo: now, now: now)
            onSignificantChange?()
        } else {
            counters.continuousWorkSeconds += credit
            beginSessionIfNeeded(creditedTo: now, now: now)
            if now - lNow >= thresholds.realBreak {
                endSessionIfAny(trimming: grace)
            }
        }

        // The markers move before the day is credited so that a roll landing in
        // this window seeds the new day from the *current* input, not the stale
        // one — and after the session ends, so `trimToday` still sees the day
        // the trimmed grace belonged to.
        tPrev = now
        setLastInput(lNow, now: now, credited: credit)
        addToDay(credit, windowSeconds: window)
    }

    /// Moves the last-input marker, keeping its wall-clock twin in step.
    ///
    /// `credited` is the work this tick has already added to the counter, and it
    /// is only ever non-zero on the path that adds any — see the recovery below.
    private func setLastInput(_ instant: Double, now: Double,
                              credited: TimeInterval = 0) {
        // A silence long enough to show, discovered only now, as the marker is
        // about to step over it. `publish()` catches every pause it can *see*;
        // this catches the ones that began and ended between two ticks, where
        // `advance` never reaches `endSessionIfAny` — the gap was too short to
        // be a break — and `publish` afterwards sees nothing but a fresh input.
        //
        // Here rather than in `advance`, because both roads pass through here:
        // the ordinary tick, and `resolveAbsenceIfPossible` after a screen that
        // slept through the whole thing. It is also the last moment both ends of
        // the silence are still in hand.
        //
        // Before the two assignments below, and that is load-bearing:
        // `beginBreakDisplay` anchors itself to `lPrev` and logs `lastInputWall`,
        // which is exactly what they are about to overwrite.
        if breakSince == nil, instant - lPrev >= thresholds.pause {
            // The session as it stood when the silence fell: what has been
            // counted, less the work credited for the input that ended it.
            // `advance` credits that before calling; `resolveAbsenceIfPossible`
            // credits nothing and passes nothing, and its counter is still
            // frozen at the freeze — which is already the honest answer.
            let afterReturn = min(credited, min(thresholds.pause, max(0, now - instant)))
            beginBreakDisplay(interrupted: max(0, counters.continuousWorkSeconds - afterReturn))
        }

        lPrev = instant
        lastInputWall = wallClock.now().addingTimeInterval(-(now - instant))
        // An input after the break began is the proof that the user is back —
        // the same proof `resolveAbsenceIfPossible` demands, applied in the one
        // place every path moves the marker.
        if let since = breakSince, instant > since + inputEpsilon {
            endBreakDisplay(at: instant)
        }
    }

    // MARK: Break display

    /// Starts showing a break, anchored to the last real input.
    ///
    /// Called from three places that cannot be collapsed into one: `publish()`,
    /// once the silence passes `pause` and the session is still alive;
    /// `endSessionIfAny`, where `lPrev` is still the pre-break input and which
    /// is the only path a tick that arrives *after* the whole break takes; and
    /// `setLastInput`, for a silence that began and ended between two ticks.
    ///
    /// `interrupted` is for that third caller alone. Every other one asks while
    /// the counter is still frozen at the silence, so the live value is the
    /// answer; a caller looking backwards has already credited the work done
    /// *after* the silence into the same counter, which therefore no longer
    /// describes the session the break interrupted.
    private func beginBreakDisplay(interrupted: TimeInterval? = nil) {
        guard breakSince == nil else { return }
        breakSince = lPrev
        breakEndedAt = nil
        breakShownAt = nil
        breakSeenLive = false
        breakClosedSession = false
        sessionBeforeBreak = interrupted ?? counters.continuousWorkSeconds
        // `lastInputWall` is the wall twin of `lPrev`, the anchor just taken:
        // the break began at the last real input, not at the tick that noticed.
        emit(.breakStarted, at: lastInputWall,
             reason: excludedAppRunning ? AbsenceReason.excludedApp.rawValue : nil)
    }

    /// Marks the break as over at the instant of the input that ended it, not at
    /// the instant we noticed, so a tick arriving long after the user came back
    /// reports the break they actually took.
    ///
    /// That instant used to decide visibility as well: the linger ran from it,
    /// so a late enough tick found the linger spent and the break went without
    /// ever being drawn. It only measures the *break* now — how long a summary
    /// stays worth showing is `breakRecall`, and how long it then stays is
    /// `breakDisplayDeadline`, which counts from the frame it appeared in.
    private func endBreakDisplay(at instant: Double) {
        guard let since = breakSince, breakEndedAt == nil else { return }
        breakEndedAt = instant
        // Asked here, once, while the answer is still true. See `breakSeenLive`.
        breakSeenLive = breakShownAt != nil
        // Reached only from `setLastInput`, which has just moved `lastInputWall`
        // onto the wall twin of `instant` — the input that ended the break.
        emit(.breakEnded, at: lastInputWall, seconds: max(0, instant - since))
    }

    private func clearBreakDisplay() {
        breakSince = nil
        breakEndedAt = nil
        breakShownAt = nil
        breakSeenLive = false
        breakClosedSession = false
        sessionBeforeBreak = 0
    }

    /// The break on display is a pause the user has come back from: the session
    /// it interrupted never died, so there is nothing to summarise — the pill
    /// goes back to counting work and then gets out of the way.
    ///
    /// `sessionBeforeBreak > 0` is the second half of the test, not a restatement
    /// of the first. A silence with no session behind it — a launch onto a
    /// machine that has been idle ten minutes — closes nothing either, and there
    /// the break is the only thing there is to say.
    private var breakWasPause: Bool {
        !breakClosedSession && sessionBeforeBreak > 0
    }

    private var breakResumedLiveSession: Bool {
        breakEndedAt != nil && breakWasPause && breakSeenLive
    }

    /// When the break on display leaves the screen: the linger, from the later
    /// of the return and the first frame. `nil` while the break is still running
    /// or there is none.
    ///
    /// In the ordinary run the return is the later of the two — the pill stood
    /// there through the whole break — so this is the deadline it always was.
    private var breakDisplayDeadline: Double? {
        guard let ended = breakEndedAt else { return nil }
        let linger = breakResumedLiveSession ? thresholds.resumeLinger : thresholds.breakLinger
        return max(ended, breakShownAt ?? ended) + linger
    }

    /// How long the user has demonstrably been back.
    ///
    /// `breakEndedAt` is the *last* input rather than the first one after the
    /// break, so on its own it always says "a moment ago" — even for someone who
    /// has been typing for ten minutes behind a throttled timer. For a break
    /// that closed its session the honest measure is how long the new session
    /// is. A pause has no new session and needs none: `advance` routes every gap
    /// longer than `realBreak` down the break branch, so a pause discovered late
    /// is stale by at most `realBreak - pause`.
    private func secondsSinceReturn(at now: Double) -> TimeInterval {
        guard let ended = breakEndedAt else { return 0 }
        return breakClosedSession
            ? max(now - ended, counters.continuousWorkSeconds)
            : now - ended
    }

    /// The first credit a session receives is its beginning.
    ///
    /// There is no separate moment to hook: a session *is* whatever the counter
    /// has accumulated since it was last zeroed. So the start is reconstructed —
    /// the instant this credit runs to, less everything credited so far — which
    /// on the first credit of a session is where the work began.
    private func beginSessionIfNeeded(creditedTo instant: Double, now: Double) {
        guard sessionStartedWall == nil, counters.continuousWorkSeconds > 0 else { return }
        let exact = wallClock.now()
            .addingTimeInterval(-(now - instant))
            .addingTimeInterval(-counters.continuousWorkSeconds)
        // Whole seconds, because that is all the log and `state.json` keep:
        // the start is the session's identity, and a copy in memory that
        // differs from the one on disk by a fraction is a different session
        // to anything that reads both.
        let start = Date(timeIntervalSince1970: floor(exact.timeIntervalSince1970))
        sessionStartedWall = start
        emit(.sessionStarted, at: start)
    }

    private func emit(_ kind: SessionEventKind, at instant: Date,
                      seconds: TimeInterval? = nil, reason: String? = nil) {
        onEvent?(SessionEvent(at: instant, kind: kind, seconds: seconds, reason: reason))
    }

    /// Seconds of grace credited to the current session after the last real
    /// input. Crediting stops at `absentSince` when the counter is frozen,
    /// otherwise it is still running and the grace is however long the silence
    /// has been, capped at the threshold.
    private func creditedGrace(now: Double) -> Double {
        absentSince != nil ? graceAtFreeze : min(thresholds.pause, max(0, now - lPrev))
    }

    /// Ends the session, rolled back to the last real input.
    ///
    /// The grace below the pause threshold is credited as work while the session
    /// is alive — two minutes of reading is not a break — but once the silence
    /// has proved to be a break, those minutes were not work after all. The
    /// break itself is still booked on the pre-trim length, so a session made of
    /// nothing but grace still counts as one break taken rather than none.
    private func endSessionIfAny(trimming grace: Double) {
        guard counters.continuousWorkSeconds > 0 else { return }
        let trimmed = min(max(0, grace), counters.continuousWorkSeconds)
        let length = counters.continuousWorkSeconds - trimmed
        counters.longestSessionToday = max(counters.longestSessionToday, length)
        // Ahead of `beginBreakDisplay` so the log reads in the order the two
        // things happened rather than the order the code needs them in.
        emit(.sessionEnded, at: lastInputWall, seconds: length, reason: "break")
        sessionStartedWall = nil
        // Before the counter goes, and in this order: `beginBreakDisplay` seeds
        // the interrupted length from the live counter, and the honest — trimmed
        // — figure overwrites it. A break already on display keeps its anchor.
        beginBreakDisplay()
        sessionBeforeBreak = length
        // After `beginBreakDisplay`, which clears it: a pause that grew into a
        // break takes that call's early return and must still be marked.
        breakClosedSession = true
        counters.continuousWorkSeconds = 0
        counters.breaksToday += 1
        trimToday(by: trimmed)
        onSignificantChange?()
    }

    /// Takes the same grace back out of the daily total.
    ///
    /// Skipped when the last input belongs to an earlier logical day: the grace
    /// was credited to *that* day's total, which `rollDay` has already zeroed,
    /// so subtracting here would eat unrelated time.
    private func trimToday(by grace: Double) {
        guard grace > 0, day.dayKey(for: lastInputWall) == counters.dayKey else { return }
        counters.todayActiveSeconds = max(0, counters.todayActiveSeconds - grace)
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
        // Seeded trimmed, because the `max` at the end of a session cannot pull
        // an over-generous seed back down again.
        let honest = counters.continuousWorkSeconds
            - min(creditedGrace(now: clock.nowSeconds()), counters.continuousWorkSeconds)
        counters.dayKey = key
        counters.todayActiveSeconds = 0
        counters.breaksToday = 0
        counters.longestSessionToday = honest
        emit(.dayRolled, at: wallClock.now())
        onSignificantChange?()
    }

    // MARK: Publishing

    private func publish() {
        let now = clock.nowSeconds()
        // The break display is a timed state and this is the one place every
        // path converges, so it begins and ends here rather than in any single
        // caller. The alternative — a latch on the *transition* out of a break,
        // in the HUD — cannot work: an absence that lasted all night is resolved
        // and booked inside a single `tick()`, which no observer of transitions
        // would ever see.
        //
        // Read before the clear, which takes `sessionBeforeBreak` with it.
        let resuming = breakResumedLiveSession
        if let deadline = breakDisplayDeadline {
            if breakShownAt != nil {
                // It has been on screen: the linger runs from the later anchor,
                // which in the ordinary run is the return, exactly as before.
                if now >= deadline { clearBreakDisplay() }
            } else if secondsSinceReturn(at: now) >= thresholds.breakRecall {
                // Never drawn, and no longer about the present: it goes without
                // ever having appeared. The one case the guarantee gives way.
                clearBreakDisplay()
            }
            // Never drawn but still current: left standing. It falls through
            // below, takes its first frame, and the linger starts from there.
        }

        let state: ActivityState
        if let since = absentSince {
            // An absence freezes the counter from its very first instant — the
            // two-minute grace is for someone reading at their desk, not for a
            // shut lid — but it is not a *break* until it has lasted as long as
            // one. Deliberately not routed through the idle ladder below, which
            // would report `.active` for the first two minutes.
            state = now - since >= absenceBreakThreshold ? .realBreak : .shortIdle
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

        // `lPrev` stands still through a pause and through an absence alike, so
        // one expression measures both. The `pause` threshold is what keeps a
        // screen that blinked from putting a pill on screen: an absence freezes
        // the counter from its first instant, but it is not yet worth showing.
        let away = max(0, now - lPrev)
        if breakEndedAt == nil, away >= thresholds.pause { beginBreakDisplay() }

        let earnedPill = thresholds.showsHUD(forSession: counters.continuousWorkSeconds)
        var breakElapsed: TimeInterval = 0
        var interrupted: TimeInterval = 0
        let presentation: HUDPresentation

        if let since = breakSince {
            if resuming {
                // Back at work, and the pill says so in the same breath: word,
                // glyph and number all return to the session that was never
                // interrupted. `breakElapsed` and `interrupted` stay at zero, so
                // the menu bar follows without a rule of its own.
                //
                // Published whether or not the session has earned the pill on
                // its own: it is already on screen — a break pill appears below
                // `hudShow` by design — so this is the tail of an appearance,
                // not an arrival before the threshold.
                presentation = .session
            } else {
                // Frozen at the moment of return, so the number read is the
                // length of the break actually taken and not one still growing
                // while the user types.
                breakElapsed = max(0, (breakEndedAt ?? now) - since)
                interrupted = sessionBeforeBreak
                let kind: BreakKind
                if breakEndedAt != nil {
                    // A pause and a break leave different things behind: a break
                    // has a session to summarise, a pause has only itself. So a
                    // pause shown after the fact keeps its own word rather than
                    // borrowing the break's — a pill answering BREAK to four
                    // minutes of silence that killed nothing is the very mistake
                    // `returningFromAPauseGoesBackToWorkAtOnce` was written
                    // against. Reachable only when `resuming` is false, so this
                    // is precisely the pause nobody saw.
                    kind = breakWasPause ? .paused : .returned
                } else if screenIsOff {
                    kind = .screenOff
                } else if state == .realBreak {
                    kind = .away
                } else {
                    kind = .paused
                }
                presentation = .onBreak(kind)
            }
        } else if earnedPill {
            presentation = .session
        } else {
            presentation = .hidden
        }

        // Before the equality guard below: a break republished without moving
        // the snapshot is still a break on screen, and this anchor records the
        // first *frame*, not the first *difference*.
        //
        // Not while an excluded app runs: the pill is held off screen, and a
        // break nobody saw is the one that gets its summary on the way back.
        if presentation.isBreak, !excludedAppRunning, breakShownAt == nil { breakShownAt = now }

        let next = EngineSnapshot(
            state: state,
            continuousWorkSeconds: counters.continuousWorkSeconds,
            todayActiveSeconds: counters.todayActiveSeconds,
            longestSessionToday: counters.longestSessionToday,
            breaksToday: counters.breaksToday,
            breakSeconds: breakElapsed,
            sessionBeforeBreak: interrupted,
            presentation: presentation,
            excludedAppRunning: excludedAppRunning
        )
        guard next != snapshot else { return }
        snapshot = next
        onChange?(next)
    }
}
