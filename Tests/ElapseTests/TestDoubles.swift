import Foundation
import Synchronization
@testable import Elapse

/// A monotonic clock that only moves when a test says so.
final class TestClock: MonotonicClock, @unchecked Sendable {
    private var seconds: Double
    init(_ start: Double = 0) { seconds = start }
    func nowSeconds() -> Double { seconds }
    func advance(_ delta: Double) { seconds += delta }
    func set(_ value: Double) { seconds = value }
}

final class FakeIdleSource: IdleTimeSource, @unchecked Sendable {
    var idle: TimeInterval
    init(_ idle: TimeInterval = 0) { self.idle = idle }
    func idleSeconds() -> TimeInterval { idle }
}

final class FakeSessionState: SessionStateSource, @unchecked Sendable {
    var locked = false
    var onConsole = true
    var isScreenLocked: Bool { locked }
    var isOnConsole: Bool { onConsole }
}

final class FakeRunningApps: RunningAppsSource, @unchecked Sendable {
    var bundleIDs: Set<String> = []
    var runningBundleIDs: Set<String> { bundleIDs }
}

final class FixedWallClock: WallClock, @unchecked Sendable {
    var date: Date
    var zone: TimeZone
    init(_ date: Date, timeZone: TimeZone = TimeZone(identifier: "Europe/Warsaw")!) {
        self.date = date
        self.zone = timeZone
    }
    func now() -> Date { date }
    var timeZone: TimeZone { zone }
}

extension Date {
    /// Builds a local date in the fixed test timezone.
    static func local(_ y: Int, _ mo: Int, _ d: Int, _ h: Int, _ mi: Int, _ s: Int = 0,
                      zone: String = "Europe/Warsaw") -> Date {
        var c = DateComponents()
        c.year = y; c.month = mo; c.day = d; c.hour = h; c.minute = mi; c.second = s
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = TimeZone(identifier: zone)!
        return cal.date(from: c)!
    }
}

/// Collects what the engine logs, so a test can assert on the record and not
/// only on the counters. A class because `Harness` is a value.
@MainActor
final class EventRecorder {
    private(set) var events: [SessionEvent] = []

    var kinds: [SessionEventKind] { events.map(\.kind) }

    func record(_ event: SessionEvent) { events.append(event) }
    func clear() { events.removeAll() }
    func all(_ kind: SessionEventKind) -> [SessionEvent] { events.filter { $0.kind == kind } }
    func first(_ kind: SessionEventKind) -> SessionEvent? { events.first { $0.kind == kind } }
}

/// Everything a test needs to drive the engine, wired together.
@MainActor
struct Harness {
    let clock: TestClock
    let idle: FakeIdleSource
    let session: FakeSessionState
    let running: FakeRunningApps
    let wall: FixedWallClock
    let engine: ActivityEngine
    let events = EventRecorder()

    /// `idle` is what the HID counter already reads when the engine is built —
    /// non-zero for a launch onto a machine that has been standing quiet.
    init(thresholds: Thresholds = .default,
         wall date: Date = .local(2026, 9, 17, 10, 0),
         idle startIdle: TimeInterval = 0,
         restoring: Counters? = nil,
         sessionStartedWall: Date? = nil) {
        let clock = TestClock(1000)
        let idle = FakeIdleSource(startIdle)
        let session = FakeSessionState()
        let running = FakeRunningApps()
        let wall = FixedWallClock(date)
        self.clock = clock
        self.idle = idle
        self.session = session
        self.running = running
        self.wall = wall
        engine = ActivityEngine(clock: clock, idleSource: idle, sessionState: session,
                                runningApps: running, wallClock: wall, thresholds: thresholds, restoring: restoring,
                                sessionStartedWall: sessionStartedWall)
        engine.onEvent = { [events] event in events.record(event) }
    }

    /// Moves both clocks forward and ticks. `idleAfter` is what the HID counter
    /// reads at the new instant.
    func step(_ delta: Double, idleAfter: TimeInterval) {
        clock.advance(delta)
        wall.date = wall.date.addingTimeInterval(delta)
        idle.idle = idleAfter
        engine.tick()
    }

    /// Continuous typing for `seconds`, in chunks short enough that every second
    /// is credited.
    func work(_ seconds: Double, chunk: Double = 60) {
        var remaining = seconds
        while remaining > 0 {
            let slice = min(chunk, remaining)
            step(slice, idleAfter: 0)
            remaining -= slice
        }
    }

    /// Ticks without moving time: a fresh reading of the idle counter, which is
    /// how the engine learns that an input happened while it was standing by.
    func observe(idleAfter: TimeInterval) {
        idle.idle = idleAfter
        engine.tick()
    }

    /// Moves time forward without ticking, the way a sleeping machine does.
    func skip(_ seconds: Double) {
        clock.advance(seconds)
        wall.date = wall.date.addingTimeInterval(seconds)
    }

    var counters: Counters { engine.currentCounters }
    var snapshot: EngineSnapshot { engine.snapshot }
    var presentation: HUDPresentation { engine.snapshot.presentation }
}

/// A `gh` that answers from a script and remembers what it was asked.
final class FakeGitHubCLI: GitHubCLI {
    private let respond: @Sendable ([String]) async -> GitHubCLIOutcome
    private let calls = Mutex<[[String]]>([])

    /// The same answer to everything.
    init(_ outcome: GitHubCLIOutcome) { respond = { _ in outcome } }

    /// An answer chosen by the arguments.
    init(respond: @escaping @Sendable ([String]) async -> GitHubCLIOutcome) { self.respond = respond }

    var receivedArguments: [[String]] { calls.withLock { $0 } }

    func run(arguments: [String]) async -> GitHubCLIOutcome {
        calls.withLock { $0.append(arguments) }
        return await respond(arguments)
    }
}

/// A preferences domain of its own for one test, gone again when the test is.
///
/// Never `StorageLocation.defaults`: the tests run inside the real app bundle,
/// and the real domain is the running instance's own preferences. Tests run in
/// parallel, so every instance gets a directory of its own.
///
/// The suite is a plist path in a temporary directory, not a name: a named suite
/// lives in `~/Library/Preferences`, and there no cleanup holds — cfprefsd keeps
/// the domain cached and writes a deleted plist back a few seconds later (`{}`
/// after `removePersistentDomain`, which on its own leaves `{}` behind anyway).
/// Outside that directory cfprefsd does not restore it.
///
/// Hold it for the whole test — as a stored property of the suite (Swift
/// Testing builds a fresh suite value per test) or of a rig the test keeps —
/// never as a local dropped inside a helper that returns the defaults.
final class ScratchDefaults {
    private let directory = FileManager.default.temporaryDirectory
        .appendingPathComponent("ElapseTests-defaults-\(UUID().uuidString)", isDirectory: true)
    let defaults: UserDefaults

    init() {
        try! FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defaults = UserDefaults(suiteName: directory.appendingPathComponent("defaults").path)!
    }

    deinit { try? FileManager.default.removeItem(at: directory) }
}
