import Foundation

/// Reads and appends `~/Library/Application Support/Elapse/events.jsonl`.
///
/// One JSON object per line, appended the moment the thing happens. The shape is
/// chosen against the failure mode `state.json` has: that file is a single
/// document, so one bad byte costs the whole thing and `StateStore` can only
/// quarantine it. Here every line stands alone, so a line that will not parse
/// costs exactly one event and the rest of the log still reads.
///
/// Volume is a handful of lines an hour, so nothing here is batched or
/// debounced — an event that is not on disk the instant it happens is an event
/// that a crash erases, which is the case this file exists for.
///
/// The file is in append order, which is *not* quite timestamp order: an event
/// is stamped with the moment it describes, and a launch that decides the
/// session it found is over writes that ending where it belonged, before the
/// `appStarted` of the run doing the writing. Anything that cares about
/// chronology has to sort by `at` rather than trust the line order.
@MainActor
final class EventLog {

    private let url: URL
    private let retention: TimeInterval
    private var handle: FileHandle?

    init(directory: URL? = nil, retention: TimeInterval = 14 * 86_400) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Elapse", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.url = base.appendingPathComponent("events.jsonl")
        self.retention = retention
    }

    var fileURL: URL { url }

    // MARK: Writing

    func append(_ event: SessionEvent) {
        guard let line = Self.encode(event) else { return }
        do {
            try openForAppending().write(contentsOf: line)
        } catch {
            NSLog("Elapse: could not append event — %@", String(describing: error))
            // Dropped rather than retried: the next append reopens, and a log
            // that cannot be written is not worth stalling the app over.
            handle = nil
        }
    }

    /// Drops everything past the retention window, and any line that no longer
    /// parses along with it.
    ///
    /// Called once at launch, which is the only moment nothing is appending. The
    /// kept lines are rewritten as they were read rather than re-encoded, so a
    /// round trip through rotation cannot quietly reshape an old record.
    func rotate(now: Date) {
        guard let lines = readLines() else { return }
        let cutoff = now.addingTimeInterval(-retention)
        let decoder = Self.decoder()

        var kept = Data()
        var dropped = 0
        for line in lines {
            guard let data = line.data(using: .utf8),
                  let event = try? decoder.decode(SessionEvent.self, from: data),
                  event.at >= cutoff else {
                dropped += 1
                continue
            }
            kept.append(data)
            kept.append(0x0A)
        }

        guard dropped > 0 else { return }
        do {
            try kept.write(to: url, options: .atomic)
            // The atomic write swapped in a new file; the open handle still
            // points at the old inode.
            handle = nil
        } catch {
            NSLog("Elapse: could not rotate event log — %@", String(describing: error))
        }
    }

    // MARK: Reading

    /// Every event in the log, oldest first. Unparseable lines are skipped.
    func all() -> [SessionEvent] {
        guard let lines = readLines() else { return [] }
        let decoder = Self.decoder()
        return lines.compactMap { line in
            guard let data = line.data(using: .utf8) else { return nil }
            return try? decoder.decode(SessionEvent.self, from: data)
        }
    }

    func recent(since date: Date) -> [SessionEvent] {
        all().filter { $0.at >= date }
    }

    /// The most recent event of any of `kinds`.
    func last(_ kinds: Set<SessionEventKind>) -> SessionEvent? {
        all().last { kinds.contains($0.kind) }
    }

    // MARK: Plumbing

    private func readLines() -> [Substring]? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        return text.split(separator: "\n", omittingEmptySubsequences: true)
    }

    private func openForAppending() throws -> FileHandle {
        if let handle { return handle }
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let opened = try FileHandle(forWritingTo: url)
        try opened.seekToEnd()
        handle = opened
        return opened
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
