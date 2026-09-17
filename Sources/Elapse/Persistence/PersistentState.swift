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

    var counters: Counters {
        Counters(dayKey: day,
                 todayActiveSeconds: todayActiveSeconds,
                 longestSessionToday: longestSessionToday,
                 breaksToday: breaksToday,
                 continuousWorkSeconds: continuousWorkSeconds)
    }

    init() {}

    init(counters: Counters, lastInputWall: Date, snapshotWall: Date, bootSessionUUID: String) {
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
            // stand, the session does not.
            if counters.continuousWorkSeconds > 0 {
                counters.longestSessionToday = max(counters.longestSessionToday,
                                                   counters.continuousWorkSeconds)
            }
            counters.continuousWorkSeconds = 0
            return counters
        }

        // Credit the time the app was not running, using the same rules a late
        // tick would. Local timeline: the snapshot is the origin, so `now` sits
        // at `gap` and the last input at `gap - idle`.
        let lPrev = stored.lastInputWall.timeIntervalSince(stored.snapshotWall)
        let credit = ActivityAccounting.creditedSeconds(
            tPrev: 0, lPrev: lPrev, tNow: gap, lNow: gap - idleSeconds, pause: thresholds.pause)
        counters.continuousWorkSeconds += credit
        counters.todayActiveSeconds += credit
        return counters
    }
}
