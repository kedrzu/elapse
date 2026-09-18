import Foundation

/// The on-disk shape of everything that must survive a relaunch.
///
/// Explicitly versioned and stored as readable JSON rather than in UserDefaults:
/// this is the file you want to be able to inspect and delete, and we need
/// durability at precisely the moments (sleep, terminate) when `cfprefsd`'s
/// write coalescing is least helpful.
struct PersistentState: Codable, Equatable, Sendable {
    static let currentSchemaVersion = 1

    var schemaVersion: Int = PersistentState.currentSchemaVersion
    var day: String = ""
    var todayActiveSeconds: TimeInterval = 0
    var longestSessionToday: TimeInterval = 0
    var breaksToday: Int = 0
    var continuousWorkSeconds: TimeInterval = 0
    /// Wall-clock instant of the last input at the time of the snapshot.
    var lastInputWall: Date = .distantPast
    var snapshotWall: Date = .distantPast
    var bootSessionUUID: String = ""
    /// When the absence in progress began, if there was one. Optional so that a
    /// file written before this field existed still decodes at schema 1 —
    /// synthesised `Codable` uses `decodeIfPresent` for optional properties.
    var awaySinceWall: Date?
    /// When the session in flight began. Optional for the same reason, and for a
    /// second one: it is genuinely absent whenever there is no session.
    var sessionStartedWall: Date?

    var counters: Counters {
        Counters(dayKey: day,
                 todayActiveSeconds: todayActiveSeconds,
                 longestSessionToday: longestSessionToday,
                 breaksToday: breaksToday,
                 continuousWorkSeconds: continuousWorkSeconds)
    }

    init() {}

    init(counters: Counters, lastInputWall: Date, snapshotWall: Date, bootSessionUUID: String,
         awaySinceWall: Date? = nil, sessionStartedWall: Date? = nil) {
        self.awaySinceWall = awaySinceWall
        self.sessionStartedWall = sessionStartedWall
        self.day = counters.dayKey
        self.todayActiveSeconds = counters.todayActiveSeconds
        self.longestSessionToday = counters.longestSessionToday
        self.breaksToday = counters.breaksToday
        self.continuousWorkSeconds = counters.continuousWorkSeconds
        self.lastInputWall = lastInputWall
        self.snapshotWall = snapshotWall
        self.bootSessionUUID = bootSessionUUID
    }
}

/// What a relaunch decided to keep.
struct RestoredState: Equatable, Sendable {
    var counters: Counters
    /// Carried through only when the session itself was carried through.
    var sessionStartedWall: Date?
    /// A session recovery judged to be over. The caller appends it to the event
    /// log, so a session interrupted by a reboot still gets an ending there
    /// rather than dangling — nothing else is in a position to write it, since
    /// the run that owned the session is gone.
    var closedSession: SessionEvent?

    init(counters: Counters, sessionStartedWall: Date? = nil, closedSession: SessionEvent? = nil) {
        self.counters = counters
        self.sessionStartedWall = sessionStartedWall
        self.closedSession = closedSession
    }
}

/// Decides how much of a stored state may be trusted after a relaunch.
enum StateRecovery {

    /// How far before the snapshot a stop marker may sit and still be taken as
    /// belonging to it. `AppEnvironment.stop` logs the marker and then flushes,
    /// so in practice the two are milliseconds apart; anything older is left
    /// over from an earlier run that ended some other way.
    private static let stopMarkerSlack: TimeInterval = 5

    /// Restores the daily totals, and the in-flight session only when it is
    /// safe to do so.
    ///
    /// This is the one place a wall-clock difference feeds a counter, so it is
    /// bounded, and cross-checked against both the boot UUID and the live idle
    /// reading. A clock step cannot manufacture work time through this path.
    ///
    /// The bound depends on how the last run ended. A process that was killed or
    /// crashed tells us nothing, so the gap has to be shorter than a break for
    /// the session to stand. A process that was asked to quit — a rebuild, an
    /// update, a deliberate Cmd-Q — left a marker saying so, and that buys a
    /// wider window. It does not buy credit: how much of the gap counts as work
    /// is still `ActivityAccounting`'s answer, and for an interval nobody
    /// observed that answer is at most `pause` however long the gap was.
    static func restore(_ stored: PersistentState?,
                        now: Date,
                        idleSeconds: TimeInterval,
                        currentBoot: String,
                        lastStop: SessionEvent? = nil,
                        thresholds: Thresholds,
                        day: DayBoundary) -> RestoredState? {
        guard let stored, stored.schemaVersion == PersistentState.currentSchemaVersion else {
            return nil
        }

        var counters = stored.counters
        let todayKey = day.dayKey(for: now)
        if day.isLaterDay(todayKey, than: counters.dayKey) {
            return RestoredState(counters: Counters(dayKey: todayKey))
        }
        counters.dayKey = todayKey

        let gap = now.timeIntervalSince(stored.snapshotWall)
        let sameBoot = !currentBoot.isEmpty && stored.bootSessionUUID == currentBoot
        let stillHere = idleSeconds < thresholds.recoveryBreak

        // A stop marker vouches for the gap only if it belongs to this snapshot,
        // and only if the app was not already frozen for an absence when it went
        // away — quitting mid-absence says nothing about whether the absence
        // then became a break.
        var cleanExit = false
        if let lastStop, stored.awaySinceWall == nil {
            cleanExit = lastStop.at >= stored.snapshotWall.addingTimeInterval(-stopMarkerSlack)
        }
        let window = cleanExit ? thresholds.cleanRestartWindow : thresholds.recoveryBreak
        let gapIsSane = gap >= 0 && gap < window

        guard sameBoot, gapIsSane, stillHere else {
            // A reboot, a long absence or a clock that moved: the daily totals
            // stand, the session does not. Rolled back to the last input, as the
            // running engine does — the grace it was still counting when the
            // snapshot was taken turned out not to be work.
            var closed: SessionEvent?
            if counters.continuousWorkSeconds > 0 {
                // Where crediting stopped: an absence in progress froze it then,
                // otherwise it ran to the snapshot.
                let stop = stored.awaySinceWall ?? stored.snapshotWall
                let grace = min(thresholds.pause,
                                max(0, stop.timeIntervalSince(stored.lastInputWall)),
                                counters.continuousWorkSeconds)
                let length = counters.continuousWorkSeconds - grace
                counters.longestSessionToday = max(counters.longestSessionToday, length)
                counters.todayActiveSeconds = max(0, counters.todayActiveSeconds - grace)
                closed = SessionEvent(at: stored.lastInputWall, kind: .sessionEnded,
                                      seconds: length, reason: "recovery")
            }
            counters.continuousWorkSeconds = 0
            return RestoredState(counters: counters, closedSession: closed)
        }

        // Credit the time the app was not running, using the same rules a late
        // tick would. Local timeline: the snapshot is the origin, so `now` sits
        // at `gap` and the last input at `gap - idle`.
        let lPrev = stored.lastInputWall.timeIntervalSince(stored.snapshotWall)
        let credit: TimeInterval

        if let awaySince = stored.awaySinceWall {
            // An absence was in progress. Credit stops where it started and the
            // rest of the gap counts for nothing — otherwise the grace tail gets
            // re-credited for time the lid was shut, and credited in full at
            // that, because the post-wake idle reading is near zero: the wake
            // itself is an HID event.
            //
            // Clamped rather than trusted: the file may be a minute stale, and a
            // stale value then degrades to "absent throughout", credit zero,
            // which is the conservative direction.
            let awayStart = min(max(0, awaySince.timeIntervalSince(stored.snapshotWall)), gap)
            // `lNow` here cannot be this launch's idle reading — that says
            // nothing about what happened before the machine slept.
            credit = ActivityAccounting.creditedSeconds(
                tPrev: 0, lPrev: lPrev,
                tNow: awayStart, lNow: min(lPrev, awayStart), pause: thresholds.pause)

            // The absence may have begun well before the last write, so its real
            // length is measured from `awaySince` — not from the gap, which
            // `gapIsSane` has already bounded below the threshold. As on the drop
            // path above, the session ends without counting a break: only the
            // running engine books those.
            if now.timeIntervalSince(awaySince) >= thresholds.recoveryBreak {
                counters.continuousWorkSeconds += credit
                counters.todayActiveSeconds += credit
                // The counter froze when the absence began, so only the grace
                // credited up to *that* instant comes back off.
                let grace = min(thresholds.pause,
                                max(0, awaySince.timeIntervalSince(stored.lastInputWall)),
                                counters.continuousWorkSeconds)
                let length = counters.continuousWorkSeconds - grace
                counters.longestSessionToday = max(counters.longestSessionToday, length)
                counters.continuousWorkSeconds = 0
                counters.todayActiveSeconds = max(0, counters.todayActiveSeconds - grace)
                return RestoredState(counters: counters,
                                     closedSession: SessionEvent(at: stored.lastInputWall,
                                                                 kind: .sessionEnded,
                                                                 seconds: length,
                                                                 reason: "recovery"))
            }
        } else {
            credit = ActivityAccounting.creditedSeconds(
                tPrev: 0, lPrev: lPrev, tNow: gap, lNow: gap - idleSeconds, pause: thresholds.pause)
        }

        counters.continuousWorkSeconds += credit
        counters.todayActiveSeconds += credit
        return RestoredState(counters: counters,
                             sessionStartedWall: stored.sessionStartedWall)
    }
}
