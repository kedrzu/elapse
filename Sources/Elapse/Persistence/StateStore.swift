import Foundation

/// Reads and writes `~/Library/Application Support/Elapse/state.json`.
///
/// Writes are atomic and behind a dirty flag: roughly once a minute while
/// working, immediately on anything significant, and synchronously on the
/// events where the process might not get another chance.
@MainActor
final class StateStore {

    private let url: URL
    private let periodicInterval: TimeInterval
    private var dirty = false
    private var lastWrite: Date = .distantPast
    private var debounce: DispatchWorkItem?

    /// A state file we could not parse is moved aside rather than deleted, so a
    /// bug is diagnosable after the fact.
    private(set) var loadFailure: String?

    init(directory: URL? = nil, periodicInterval: TimeInterval = 60) {
        let base = directory ?? FileManager.default
            .urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Elapse", isDirectory: true)
        try? FileManager.default.createDirectory(at: base, withIntermediateDirectories: true)
        self.url = base.appendingPathComponent("state.json")
        self.periodicInterval = periodicInterval
    }

    var fileURL: URL { url }

    func load() -> PersistentState? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        do {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            let state = try decoder.decode(PersistentState.self, from: data)
            guard state.schemaVersion == PersistentState.currentSchemaVersion else {
                quarantine(reason: "schema version \(state.schemaVersion)")
                return nil
            }
            return state
        } catch {
            quarantine(reason: String(describing: error))
            return nil
        }
    }

    /// Marks the state as needing a write soon. Cheap; safe to call every tick.
    func markDirty(_ state: @escaping @MainActor () -> PersistentState) {
        dirty = true
        guard Date().timeIntervalSince(lastWrite) >= periodicInterval else { return }
        write(state())
    }

    /// Something happened worth not losing. Debounced so a burst of transitions
    /// does not turn into a burst of writes.
    func markSignificant(_ state: @escaping @MainActor () -> PersistentState) {
        dirty = true
        debounce?.cancel()
        let work = DispatchWorkItem { [weak self] in
            MainActor.assumeIsolated { self?.write(state()) }
        }
        debounce = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25, execute: work)
    }

    /// Write now, on this thread. For sleep, power-off and termination.
    func flush(_ state: PersistentState) {
        debounce?.cancel()
        debounce = nil
        write(state)
    }

    private func write(_ state: PersistentState) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(state) else { return }
        do {
            try data.write(to: url, options: .atomic)
            dirty = false
            lastWrite = Date()
        } catch {
            NSLog("Elapse: could not write state — %@", String(describing: error))
        }
    }

    private func quarantine(reason: String) {
        loadFailure = reason
        let aside = url.deletingLastPathComponent()
            .appendingPathComponent("state.corrupt.json")
        try? FileManager.default.removeItem(at: aside)
        try? FileManager.default.moveItem(at: url, to: aside)
        NSLog("Elapse: unreadable state file (%@), moved to %@", reason, aside.path)
    }
}
