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

        let url = log.fileURL(forDay: log.day(of: t(0)))
        var lines = try String(contentsOf: url, encoding: .utf8)
            .split(separator: "\n").map(String.init)
        lines[1] = "{ not json at all"
        try (lines.joined(separator: "\n") + "\n")
            .write(to: url, atomically: true, encoding: .utf8)

        #expect(EventLog(directory: directory).all().map(\.kind) == [.appStarted, .sessionEnded])
    }

    // MARK: Day files

    private let warsaw = TimeZone(identifier: "Europe/Warsaw")!

    @Test("Each event lands in the file of its own local date")
    func oneFilePerDay() {
        let directory = tempDirectory()
        let log = EventLog(directory: directory, timeZone: warsaw)
        log.append(SessionEvent(at: Date.local(2026, 9, 23, 23, 50), kind: .sessionStarted))
        log.append(SessionEvent(at: Date.local(2026, 9, 24, 0, 20), kind: .sessionEnded, seconds: 1800))

        #expect(log.days() == ["2026-09-23", "2026-09-24"])
        #expect(FileManager.default.fileExists(
            atPath: directory.appendingPathComponent("events/2026-09-24.jsonl").path))
        #expect(log.all().map(\.kind) == [.sessionStarted, .sessionEnded])
    }

    /// Recovery writes a session's ending at the last input, which can be
    /// yesterday. It belongs with yesterday's events, not with the launch.
    @Test("An event stamped in the past goes to the past day's file")
    func backdatedEventGoesBack() {
        let log = EventLog(directory: tempDirectory(), timeZone: warsaw)
        log.append(SessionEvent(at: Date.local(2026, 9, 24, 8, 0), kind: .appStarted))
        log.append(SessionEvent(at: Date.local(2026, 9, 23, 21, 0), kind: .sessionEnded,
                                seconds: 60, reason: "recovery"))
        log.append(SessionEvent(at: Date.local(2026, 9, 24, 8, 1), kind: .sessionStarted))

        #expect(log.days() == ["2026-09-23", "2026-09-24"])
        #expect(log.all().map(\.kind) == [.sessionEnded, .appStarted, .sessionStarted])
    }

    @Test("An empty or missing directory reads as no events")
    func missingDirectory() {
        let log = EventLog(directory: tempDirectory())
        #expect(log.all().isEmpty)
        #expect(log.last([.appStopped]) == nil)
        log.migrateLegacyLog()
        #expect(log.days().isEmpty)
    }

    // MARK: Migration

    private func writeLegacy(_ lines: [String], in directory: URL) throws {
        try (lines.joined(separator: "\n") + "\n")
            .write(to: directory.appendingPathComponent("events.jsonl"), atomically: true, encoding: .utf8)
    }

    @Test("The old single file is split by day, word for word, and removed")
    func legacySplit() throws {
        let directory = tempDirectory()
        try writeLegacy([
            #"{"at":"2026-09-23T19:45:58Z","kind":"sessionStarted"}"#,
            "{ not json at all",
            #"{"at":"2026-09-24T08:41:27Z","kind":"appStarted"}"#,
        ], in: directory)

        let log = EventLog(directory: directory, timeZone: warsaw)
        log.migrateLegacyLog()

        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("events.jsonl").path))
        #expect(log.days() == ["2026-09-23", "2026-09-24"])
        let raw = try String(contentsOf: log.fileURL(forDay: "2026-09-23"), encoding: .utf8)
        #expect(raw == #"{"at":"2026-09-23T19:45:58Z","kind":"sessionStarted"}"# + "\n")
        #expect(log.all().map(\.kind) == [.sessionStarted, .appStarted])
    }

    /// A launch that died between writing the day files and removing the old
    /// one runs the migration again. Nothing may come out twice.
    @Test("A migration interrupted halfway finishes without duplicating anything")
    func interruptedMigration() throws {
        let directory = tempDirectory()
        let legacy = [
            #"{"at":"2026-09-23T10:00:00Z","kind":"sessionStarted"}"#,
            #"{"at":"2026-09-23T11:00:00Z","kind":"sessionEnded","seconds":3600}"#,
            #"{"at":"2026-09-24T08:00:00Z","kind":"appStarted"}"#,
        ]
        try writeLegacy(legacy, in: directory)
        let log = EventLog(directory: directory, timeZone: warsaw)
        // The first run got as far as one day file.
        try FileManager.default.createDirectory(at: log.directoryURL, withIntermediateDirectories: true)
        try (legacy[0] + "\n" + legacy[1] + "\n")
            .write(to: log.fileURL(forDay: "2026-09-23"), atomically: true, encoding: .utf8)

        log.migrateLegacyLog()

        #expect(log.all().count == 3)
        #expect(!FileManager.default.fileExists(atPath: directory.appendingPathComponent("events.jsonl").path))
    }

    @Test("Appending after the migration goes on in the new files")
    func appendAfterMigration() throws {
        let directory = tempDirectory()
        try writeLegacy([#"{"at":"2026-09-24T08:00:00Z","kind":"appStarted"}"#], in: directory)
        let log = EventLog(directory: directory, timeZone: warsaw)
        log.migrateLegacyLog()
        log.append(SessionEvent(at: Date.local(2026, 9, 24, 10, 5), kind: .sessionStarted))
        #expect(log.all().map(\.kind) == [.appStarted, .sessionStarted])
    }

    @Test("The stop marker is found in an earlier day's file")
    func lastLooksBackAcrossDays() {
        let log = EventLog(directory: tempDirectory(), timeZone: warsaw)
        log.append(SessionEvent(at: Date.local(2026, 9, 22, 18, 0), kind: .appStopped, reason: "clean"))
        log.append(SessionEvent(at: Date.local(2026, 9, 23, 9, 0), kind: .appStarted))
        #expect(log.last([.appStopped])?.at == Date.local(2026, 9, 22, 18, 0))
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
