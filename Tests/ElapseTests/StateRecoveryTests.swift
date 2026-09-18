import Testing
import Foundation
@testable import Elapse

@Suite("State recovery")
struct StateRecoveryTests {

    let boot = "BOOT-A"
    let now = Date.local(2026, 9, 17, 10, 0)

    private var day: DayBoundary {
        DayBoundary(dayStartHour: 4, wallClock: FixedWallClock(now))
    }

    private func stored(gap: TimeInterval,
                        idleAtSnapshot: TimeInterval = 0,
                        boot: String? = nil,
                        day key: String = "2026-09-17",
                        session: TimeInterval = 1800,
                        today: TimeInterval = 7200,
                        awayAfter: TimeInterval? = nil) -> PersistentState {
        let snapshot = now.addingTimeInterval(-gap)
        var state = PersistentState(
            counters: Counters(dayKey: key,
                               todayActiveSeconds: today,
                               longestSessionToday: 600,
                               breaksToday: 2,
                               continuousWorkSeconds: session),
            lastInputWall: snapshot.addingTimeInterval(-idleAtSnapshot),
            snapshotWall: snapshot,
            bootSessionUUID: boot ?? self.boot,
            awaySinceWall: awayAfter.map { snapshot.addingTimeInterval($0) })
        state.schemaVersion = PersistentState.currentSchemaVersion
        return state
    }

    private func restore(_ state: PersistentState?, idle: TimeInterval = 5) -> Counters? {
        StateRecovery.restore(state, now: now, idleSeconds: idle,
                              currentBoot: boot, thresholds: .default, day: day)
    }

    @Test("Nothing stored means nothing restored")
    func noState() {
        #expect(restore(nil) == nil)
    }

    @Test("An unknown schema version falls back to defaults rather than guessing")
    func unknownSchema() {
        var state = stored(gap: 10)
        state.schemaVersion = 99
        #expect(restore(state) == nil)
    }

    @Test("A quick relaunch keeps the session and credits the gap")
    func quickRelaunchKeepsSession() {
        let restored = restore(stored(gap: 30), idle: 5)
        #expect(restored != nil)
        // The app was gone for 30s, the user was typing 5s ago: all of it counts.
        #expect(abs((restored?.continuousWorkSeconds ?? 0) - 1830) < 1e-6)
        #expect(abs((restored?.todayActiveSeconds ?? 0) - 7230) < 1e-6)
    }

    @Test("A relaunch after a real break keeps the day but drops the session")
    func longGapDropsSession() {
        let restored = restore(stored(gap: 600), idle: 5)
        #expect(restored?.continuousWorkSeconds == 0)
        #expect(restored?.todayActiveSeconds == 7200)
        #expect(restored?.longestSessionToday == 1800)   // the dropped session is recorded
    }

    @Test("A reboot always ends the session, however short the gap")
    func rebootDropsSession() {
        let restored = restore(stored(gap: 5, boot: "BOOT-B"), idle: 1)
        #expect(restored?.continuousWorkSeconds == 0)
        #expect(restored?.todayActiveSeconds == 7200)
    }

    @Test("Coming back to a machine that has been idle for ages drops the session")
    func longIdleDropsSession() {
        let restored = restore(stored(gap: 10), idle: 3000)
        #expect(restored?.continuousWorkSeconds == 0)
    }

    /// The only place a wall-clock difference feeds a counter. A clock that
    /// jumped backwards must not produce a negative gap that credits anything.
    @Test("A backwards clock step cannot manufacture work time")
    func backwardsClockIsRejected() {
        let restored = restore(stored(gap: -600), idle: 1)
        #expect(restored?.continuousWorkSeconds == 0)
        #expect(restored?.todayActiveSeconds == 7200)
    }

    @Test("A relaunch on a later day starts the totals from zero")
    func newDayRollsTotals() {
        let restored = restore(stored(gap: 30, day: "2026-09-16"))
        #expect(restored?.dayKey == "2026-09-17")
        #expect(restored?.todayActiveSeconds == 0)
        #expect(restored?.breaksToday == 0)
        #expect(restored?.continuousWorkSeconds == 0)
    }

    /// Without this the grace tail is re-credited for time the lid was shut, and
    /// credited in full at that: the wake itself is an HID event, so the idle
    /// reading at relaunch is near zero.
    @Test("An absence in progress at the last write is not credited as work")
    func awaySinceWallSuppressesTheGraceTail() {
        let restored = restore(stored(gap: 100, awayAfter: 5), idle: 0)
        // Five seconds before the lid came down count; the ninety-five after do not.
        #expect(abs((restored?.continuousWorkSeconds ?? 0) - 1805) < 1e-6)
        #expect(abs((restored?.todayActiveSeconds ?? 0) - 7205) < 1e-6)
    }

    /// The absence can have begun well before the last write, so its real length
    /// is measured from `awaySinceWall` — the gap alone is already bounded below
    /// the threshold by `gapIsSane`.
    @Test("An absence longer than the threshold drops the session even across a short gap")
    func awaySinceWallEndsTheSessionWhenTheAbsenceOutlastsTheThreshold() {
        let restored = restore(stored(gap: 30, awayAfter: -400), idle: 1)
        #expect(restored?.continuousWorkSeconds == 0)
        #expect(restored?.longestSessionToday == 1800)
        #expect(restored?.todayActiveSeconds == 7200)
        #expect(restored?.breaksToday == 2)             // only the running engine books breaks
    }

    /// The file can be a minute behind, so the stored instant is clamped into the
    /// outage rather than believed. Before the snapshot it degrades to "absent
    /// throughout", credit zero, which is the conservative direction.
    @Test("A stale away timestamp is clamped, not trusted")
    func staleAwaySinceWallIsClampedNotTrusted() {
        let early = restore(stored(gap: 100, awayAfter: -50), idle: 0)
        #expect(early?.continuousWorkSeconds == 1800)   // nothing credited for the gap
        #expect(early?.todayActiveSeconds == 7200)

        let late = restore(stored(gap: 100, awayAfter: 5000), idle: 0)
        #expect(abs((late?.continuousWorkSeconds ?? 0) - 1900) < 1e-6)
    }

    /// The grace is credited to a living session, so a session that turns out to
    /// be over must give it back — the same rollback the running engine does.
    @Test("A dropped session is recorded without the grace it was still counting")
    func droppedSessionIsTrimmedToTheLastInput() {
        let restored = restore(stored(gap: 600, idleAtSnapshot: 90), idle: 5)
        #expect(restored?.continuousWorkSeconds == 0)
        #expect(restored?.longestSessionToday == 1710)   // 1800 less the 90 of grace
        #expect(restored?.todayActiveSeconds == 7110)
    }

    /// The counter froze when the lid came down, so the trim is measured to
    /// *that* instant rather than to the snapshot: anything after it was never
    /// credited and must not be taken away twice.
    @Test("A session dropped by a long absence is trimmed to where the counter froze")
    func absenceDroppedSessionIsTrimmedAtTheFreeze() {
        let restored = restore(stored(gap: 30, idleAtSnapshot: 400, awayAfter: -350), idle: 1)
        #expect(restored?.continuousWorkSeconds == 0)
        #expect(restored?.longestSessionToday == 1750)   // 1800 less the 50 credited by then
        #expect(restored?.todayActiveSeconds == 7150)
    }

    /// Pins the reason the field is Optional: synthesised `Codable` decodes a
    /// missing key as `nil`, so a file written before it existed still loads at
    /// schema 1 instead of throwing away the day.
    @Test("A file written without the away timestamp still decodes at schema 1")
    func stateWithoutAwaySinceWallStillDecodesAtSchemaVersionOne() throws {
        let json = """
        {"schemaVersion":1,"day":"2026-09-17","todayActiveSeconds":7200,
         "longestSessionToday":600,"breaksToday":2,"continuousWorkSeconds":1800,
         "lastInputWall":"2026-09-17T08:00:00Z","snapshotWall":"2026-09-17T08:00:05Z",
         "bootSessionUUID":"BOOT-A"}
        """
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(PersistentState.self, from: Data(json.utf8))

        #expect(decoded.awaySinceWall == nil)
        #expect(decoded.continuousWorkSeconds == 1800)
        #expect(decoded.bootSessionUUID == "BOOT-A")
    }

    @Test("The stored shape round-trips through JSON unchanged")
    func codableRoundTrip() throws {
        let original = stored(gap: 42, awayAfter: 7)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(PersistentState.self, from: encoder.encode(original))
        #expect(decoded == original)
    }
}
