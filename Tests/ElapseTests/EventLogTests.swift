import Testing
import Foundation
@testable import Elapse

@Suite("Event log")
@MainActor
struct EventLogTests {

    private func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ElapseTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    /// Whole seconds: the log encodes dates as ISO 8601 without a fractional
    /// part, so anything finer would not survive the round trip — which is fine
    /// for a record of when things happened, and worth being explicit about.
    private func t(_ offset: TimeInterval) -> Date {
        Date(timeIntervalSince1970: 1_800_000_000).addingTimeInterval(offset)
    }

    @Test("Appended events come back in order, whole")
    func roundTrip() {
        let log = EventLog(directory: tempDirectory())
        log.append(SessionEvent(at: t(0), kind: .sessionStarted))
        log.append(SessionEvent(at: t(600), kind: .sessionEnded, seconds: 600, reason: "break"))

        let read = log.all()
        #expect(read.count == 2)
        #expect(read.first?.kind == .sessionStarted)
        #expect(read.first?.at == t(0))
        #expect(read.last?.seconds == 600)
        #expect(read.last?.reason == "break")
    }

    /// The reason this is a line per record rather than one JSON document: in a
    /// document, a single bad byte costs the lot.
    @Test("A line that will not parse costs one event, not the log")
    func corruptLineIsSkipped() throws {
        let directory = tempDirectory()
        let log = EventLog(directory: directory)
        log.append(SessionEvent(at: t(0), kind: .appStarted))
        log.append(SessionEvent(at: t(10), kind: .sessionStarted))
        log.append(SessionEvent(at: t(20), kind: .sessionEnded, seconds: 10))

        let url = directory.appendingPathComponent("events.jsonl")
        var lines = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n").map(String.init)
        lines[1] = "{ not json at all"
        try (lines.joined(separator: "\n") + "\n")
            .write(to: url, atomically: true, encoding: .utf8)

        #expect(EventLog(directory: directory).all().map(\.kind) == [.appStarted, .sessionEnded])
    }

    @Test("Rotation drops what is past the window and keeps the rest")
    func rotationTrimsOldLines() {
        let log = EventLog(directory: tempDirectory(), retention: 100)
        log.append(SessionEvent(at: t(-500), kind: .appStarted))
        log.append(SessionEvent(at: t(-10), kind: .sessionStarted))
        log.rotate(now: t(0))

        #expect(log.all().map(\.kind) == [.sessionStarted])

        // The rewrite is atomic, so it swaps the file out from under the open
        // handle. Appending has to still work afterwards.
        log.append(SessionEvent(at: t(5), kind: .sessionEnded, seconds: 15))
        #expect(log.all().map(\.kind) == [.sessionStarted, .sessionEnded])
    }

    @Test("Rotation leaves a log that is entirely inside the window alone")
    func rotationKeepsEverythingRecent() {
        let log = EventLog(directory: tempDirectory(), retention: 100)
        log.append(SessionEvent(at: t(-50), kind: .appStarted))
        log.append(SessionEvent(at: t(-20), kind: .sessionStarted))
        log.rotate(now: t(0))
        #expect(log.all().count == 2)
    }

    @Test("Rotating an empty or missing log does nothing and does not throw")
    func rotationToleratesAMissingFile() {
        let log = EventLog(directory: tempDirectory(), retention: 100)
        log.rotate(now: t(0))
        #expect(log.all().isEmpty)
    }

    @Test("The stop marker found is the most recent one")
    func lastFindsTheMostRecentStop() {
        let log = EventLog(directory: tempDirectory())
        log.append(SessionEvent(at: t(0), kind: .appStopped, reason: "clean"))
        log.append(SessionEvent(at: t(10), kind: .appStarted))
        log.append(SessionEvent(at: t(30), kind: .appStopped, reason: "clean"))
        log.append(SessionEvent(at: t(40), kind: .appStarted))

        #expect(log.last([.appStopped])?.at == t(30))
        #expect(log.last([.sessionEnded]) == nil)
    }

    @Test("Only events at or after the cutoff are returned")
    func recentFilters() {
        let log = EventLog(directory: tempDirectory())
        log.append(SessionEvent(at: t(0), kind: .appStarted))
        log.append(SessionEvent(at: t(100), kind: .sessionStarted))
        #expect(log.recent(since: t(50)).map(\.kind) == [.sessionStarted])
    }
}
