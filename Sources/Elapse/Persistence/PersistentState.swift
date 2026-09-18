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

    var counters: Counters {
        Counters(dayKey: day,
                 todayActiveSeconds: todayActiveSeconds,
                 longestSessionToday: longestSessionToday,
                 breaksToday: breaksToday,
                 continuousWorkSeconds: continuousWorkSeconds)
    }

    init() {}

    init(counters: Counters, lastInputWall: Date, snapshotWall: Date, bootSessionUUID: String,
         awaySinceWall: Date? = nil) {
        self.awaySinceWall = awaySinceWall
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

/// Decides how much of a stored state may be trusted after a relaunch.
enum StateRecovery {

    /// Restores the daily totals, and the in-flight session only when it is
    /// safe to do so.
    ///
    /// This is the one place a wall-clock difference feeds a counter, so it is
    /// bounded to less than the break threshold and cross-checked against both
    /// the boot UUID and the live idle reading. A clock step cannot manufacture
    /// work time through this path.
    static func restore(_ stored: PersistentState?,
                        now: Date,
                        idleSeconds: TimeInterval,
                        currentBoot: String,
                        thresholds: Thresholds,
                        day: DayBoundary) -> Counters? {
        guard let stored, stored.schemaVersion == PersistentState.currentSchemaVersion else {
            return nil
        }

        var counters = stored.counters
        let todayKey = day.dayKey(for: now)
        if day.isLaterDay(todayKey, than: counters.dayKey) {
            counters = Counters(dayKey: todayKey)
            return counters
        }
        counters.dayKey = todayKey

        let gap = now.timeIntervalSince(stored.snapshotWall)
        let sameBoot = !currentBoot.isEmpty && stored.bootSessionUUID == currentBoot
        let gapIsSane = gap >= 0 && gap < thresholds.realBreak
        let stillHere = idleSeconds < thresholds.realBreak

        guard sameBoot, gapIsSane, stillHere else {
            // A reboot, a long absence or a clock that moved: the daily totals
            // stand, the session does not. Rolled back to the last input, as the
            // running engine does — the grace it was still counting when the
            // snapshot was taken turned out not to be work.
            if counters.continuousWorkSeconds > 0 {
                // Where crediting stopped: an absence in progress froze it then,
                // otherwise it ran to the snapshot.
                let stop = stored.awaySinceWall ?? stored.snapshotWall
                let grace = min(thresholds.pause,
                                max(0, stop.timeIntervalSince(stored.lastInputWall)),
                                counters.continuousWorkSeconds)
                counters.longestSessionToday = max(counters.longestSessionToday,
                                                   counters.continuousWorkSeconds - grace)
                counters.todayActiveSeconds = max(0, counters.todayActiveSeconds - grace)
            }
            counters.continuousWorkSeconds = 0
            return counters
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
            if now.timeIntervalSince(awaySince) >= thresholds.realBreak {
                counters.continuousWorkSeconds += credit
                counters.todayActiveSeconds += credit
                // The counter froze when the absence began, so only the grace
                // credited up to *that* instant comes back off.
                let grace = min(thresholds.pause,
                                max(0, awaySince.timeIntervalSince(stored.lastInputWall)),
                                counters.continuousWorkSeconds)
                counters.longestSessionToday = max(counters.longestSessionToday,
                                                   counters.continuousWorkSeconds - grace)
                counters.continuousWorkSeconds = 0
                counters.todayActiveSeconds = max(0, counters.todayActiveSeconds - grace)
                return counters
            }
        } else {
            credit = ActivityAccounting.creditedSeconds(
                tPrev: 0, lPrev: lPrev, tNow: gap, lNow: gap - idleSeconds, pause: thresholds.pause)
        }

        counters.continuousWorkSeconds += credit
        counters.todayActiveSeconds += credit
        return counters
    }
}
