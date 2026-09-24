import Foundation

/// Reads and appends `~/Library/Application Support/Elapse/events/`, one file
/// per day: `events/2026-09-24.jsonl`.
///
/// One JSON object per line, appended the moment the thing happens. The shape is
/// chosen against the failure mode `state.json` has: that file is a single
/// document, so one bad byte costs the whole thing and `StateStore` can only
/// quarantine it. Here every line stands alone, so a line that will not parse
/// costs exactly one event and the rest of the log still reads.
///
/// A file per day rather than one file with a retention window: the log is the
/// only diary History has, so nothing is ever rotated away, and splitting it is
/// what keeps that from making every read and every rewrite pay for the whole
/// past. The day is the calendar date of the event's own `at`, in the local
/// time zone — not of the moment it was written, and not the logical day, whose
/// start hour is a setting and may move under a file that is already named.
///
/// Volume is a handful of lines an hour, so nothing here is batched or
/// debounced — an event that is not on disk the instant it happens is an event
/// that a crash erases, which is the case this file exists for.
///
/// Files are in append order, which is *not* quite timestamp order: an event
/// is stamped with the moment it describes, and a launch that decides the
/// session it found is over writes that ending where it belonged, before the
/// `appStarted` of the run doing the writing. Anything that cares about
/// chronology has to sort by `at` rather than trust the line order.
@MainActor
final class EventLog {

    private let directory: URL
    /// The single file this log used to be, split up by `migrateLegacyLog`.
    private let legacyURL: URL
    private let timeZone: TimeZone
    private var handle: FileHandle?
    private var handleDay: String?

    init(directory base: URL? = nil, timeZone: TimeZone = .current) {
        // Never the real log under `ELAPSE_FAST` — see `StorageLocation`.
        let base = base ?? StorageLocation.supportDirectory
        self.directory = base.appendingPathComponent("events", isDirectory: true)
        self.legacyURL = base.appendingPathComponent("events.jsonl")
        self.timeZone = timeZone
    }

    var directoryURL: URL { directory }

    func fileURL(forDay day: String) -> URL {
        directory.appendingPathComponent("\(day).jsonl")
    }

    /// `2026-09-24` — the file an event belongs in.
    func day(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: Writing

    func append(_ event: SessionEvent) {
        guard let line = Self.encode(event) else { return }
        do {
            try openForAppending(day: day(of: event.at)).write(contentsOf: line)
        } catch {
            NSLog("Elapse: could not append event — %@", String(describing: error))
            // Dropped rather than retried: the next append reopens, and a log
            // that cannot be written is not worth stalling the app over.
            closeHandle()
        }
    }

    /// Splits the old single-file log into day files, then removes it.
    ///
    /// Called once at launch, before anything appends and before the stop
    /// marker is read. Safe to be interrupted at any point: a line already
    /// in its day file is not written there twice, so a launch that crashed
    /// halfway through simply finishes the job the next time. Lines that no
    /// longer parse have no date to be filed under and are dropped, as
    /// rotation used to drop them.
    func migrateLegacyLog() {
        guard let legacy = Self.readLines(legacyURL) else { return }
        let decoder = Self.decoder()

        var byDay: [String: [Substring]] = [:]
        for line in legacy {
            guard let event = try? decoder.decode(SessionEvent.self, from: Data(line.utf8)) else { continue }
            byDay[day(of: event.at), default: []].append(line)
        }

        do {
            try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
            for (day, lines) in byDay {
                let url = fileURL(forDay: day)
                let existing = Self.readLines(url) ?? []
                let present = Set(existing)
                // Legacy lines first: they are older than anything this
                // version has appended to the same day.
                let merged = lines.filter { !present.contains($0) } + existing
                guard merged.count > existing.count else { continue }
                var data = Data()
                for line in merged {
                    data.append(contentsOf: line.utf8)
                    data.append(0x0A)
                }
                try data.write(to: url, options: .atomic)
            }
            // Only once every day file is on disk.
            try FileManager.default.removeItem(at: legacyURL)
            // An atomic write swapped a new file in under any open handle.
            closeHandle()
        } catch {
            // The legacy file stays, and the next launch tries again.
            NSLog("Elapse: could not split the event log — %@", String(describing: error))
        }
    }

    // MARK: Reading

    /// Every event in the log, oldest file first. Unparseable lines are skipped.
    func all() -> [SessionEvent] {
        days().flatMap { events(inDay: $0) }
    }

    /// Events at or after `date`. Reads only the files that can hold them —
    /// from the day before, in case the time zone has moved since.
    func recent(since date: Date) -> [SessionEvent] {
        let first = day(of: date.addingTimeInterval(-86_400))
        return days().filter { $0 >= first }
            .flatMap { events(inDay: $0) }
            .filter { $0.at >= date }
    }

    /// The most recent event of any of `kinds`, reading back one day at a time.
    func last(_ kinds: Set<SessionEventKind>) -> SessionEvent? {
        for day in days().reversed() {
            let matches = events(inDay: day).filter { kinds.contains($0.kind) }
            // Latest by timestamp; for equal ones, the later line.
            if let found = matches.enumerated()
                .max(by: { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) })?.element {
                return found
            }
        }
        return nil
    }

    /// Every day that has a file, in order. ISO dates sort as strings.
    func days() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasSuffix(".jsonl") }
            .map { String($0.dropLast(".jsonl".count)) }
            .sorted()
    }

    private func events(inDay day: String) -> [SessionEvent] {
        guard let lines = Self.readLines(fileURL(forDay: day)) else { return [] }
        let decoder = Self.decoder()
        return lines.compactMap { try? decoder.decode(SessionEvent.self, from: Data($0.utf8)) }
    }

    // MARK: Plumbing

    private static func readLines(_ url: URL) -> [Substring]? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return text.split(separator: "\n", omittingEmptySubsequences: true)
    }

    private func openForAppending(day: String) throws -> FileHandle {
        if let handle, handleDay == day { return handle }
        closeHandle()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = fileURL(forDay: day)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let opened = try FileHandle(forWritingTo: url)
        try opened.seekToEnd()
        handle = opened
        handleDay = day
        return opened
    }

    private func closeHandle() {
        try? handle?.close()
        handle = nil
        handleDay = nil
    }

    private static func encode(_ event: SessionEvent) -> Data? {
        let encoder = JSONEncoder()
        // Sorted, but never pretty-printed: one event has to be one line.
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard var data = try? encoder.encode(event) else { return nil }
        data.append(0x0A)
        return data
    }

    private static func decoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return decoder
    }
}
