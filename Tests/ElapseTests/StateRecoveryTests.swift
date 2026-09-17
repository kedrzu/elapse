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
                        today: TimeInterval = 7200) -> PersistentState {
        let snapshot = now.addingTimeInterval(-gap)
        var state = PersistentState(
            counters: Counters(dayKey: key,
                               todayActiveSeconds: today,
                               longestSessionToday: 600,
                               breaksToday: 2,
                               continuousWorkSeconds: session),
            lastInputWall: snapshot.addingTimeInterval(-idleAtSnapshot),
            snapshotWall: snapshot,
            bootSessionUUID: boot ?? self.boot)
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

    @Test("The stored shape round-trips through JSON unchanged")
    func codableRoundTrip() throws {
        let original = stored(gap: 42)
        let encoder = JSONEncoder(); encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder(); decoder.dateDecodingStrategy = .iso8601
        let decoded = try decoder.decode(PersistentState.self, from: encoder.encode(original))
        #expect(decoded == original)
    }
}
