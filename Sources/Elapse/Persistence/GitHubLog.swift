import Foundation

/// Reads and appends `<support>/github/`, one file per day of observation:
/// `github/2026-10-12.jsonl`.
///
/// The durable record of what Elapse saw on GitHub; every number shown is
/// derived from it at display time, so nothing here is ever rewritten. Same
/// shape as `EventLog` — a JSON object per line, a file per local calendar
/// date of `observedAt` — with two additions:
///
/// - A file whose last line was torn (a crash mid-write) gets a newline before
///   the first append, so the new record does not glue onto the torn one and
///   die with it. The torn line stays, unreadable, and is skipped on read.
/// - Appends are idempotent: what is already known is not written again, and
///   what is known is rebuilt from the recent files at init, so a restart does
///   not double anything.
///
/// Main-actor isolated like `EventLog`: a few small writes every few minutes,
/// so a fetch done elsewhere can simply hop here to record.
@MainActor
final class GitHubLog {

    /// How far back init reads to rebuild what is already known, by file date.
    static let rememberedDays = 30

    /// `<support>/github` — never the real one under `ELAPSE_FAST`.
    static var defaultDirectory: URL { directory(in: StorageLocation.supportDirectory) }

    static func directory(in base: URL) -> URL {
        base.appendingPathComponent("github", isDirectory: true)
    }

    private let directory: URL
    private let timeZone: TimeZone
    private var handle: FileHandle?
    private var handleDay: String?

    private struct PullRequestKey: Hashable {
        var repoId: Int64
        var number: Int
    }
    private struct CoveredKey: Hashable {
        var day: String
        var source: String
    }

    /// The last logged observable state of each PR.
    private var pullRequests: [PullRequestKey: PullRequestObservation] = [:]
    /// Every landed SHA known, and whether its logged entry carries a size.
    private var landed: [String: Bool] = [:]
    private var covered: Set<CoveredKey> = []
    /// The latest `observedAt` of a `covered` entry, by source.
    private var lastCoveredAt: [String: Date] = [:]
    private var repositories: [Int64: SeenRepository] = [:]

    init(directory base: URL? = nil, timeZone: TimeZone = .current, now: Date = Date()) {
        self.directory = base.map(Self.directory(in:)) ?? Self.defaultDirectory
        self.timeZone = timeZone
        let first = day(of: now.addingTimeInterval(-Double(Self.rememberedDays) * 86_400))
        for day in days() where day >= first {
            entries(inDay: day).forEach(remember)
        }
    }

    var directoryURL: URL { directory }

    func fileURL(forDay day: String) -> URL {
        directory.appendingPathComponent("\(day).jsonl")
    }

    /// `2026-10-12` — the file an observation made at `date` belongs in.
    func day(of date: Date) -> String {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    // MARK: Writing

    /// Appends whatever in `entries` is not already known, in order, and
    /// returns what was written — as it now reads back from disk.
    ///
    /// Known means: a PR whose fields other than `observedAt` and `repo` match
    /// its last logged entry; a landed SHA already logged, unless that entry
    /// had no size and this one does; a (day, source) already covered. An entry
    /// that fails to write is not remembered, so the next poll offers it again.
    @discardableResult
    func record(_ entries: [GitHubObservation]) -> [GitHubObservation] {
        var written: [GitHubObservation] = []
        for entry in entries {
            // Round-tripped first, so what is compared and remembered is what
            // a restart would read back (dates lose sub-second precision).
            guard let line = Self.encode(entry),
                  let stored = Self.decode(line.dropLast()),
                  isNew(stored) else { continue }
            do {
                try openForAppending(day: day(of: stored.observedAt)).write(contentsOf: line)
            } catch {
                NSLog("Elapse: could not append GitHub observation — %@", String(describing: error))
                closeHandle()
                continue
            }
            remember(stored)
            written.append(stored)
        }
        return written
    }

    private func isNew(_ entry: GitHubObservation) -> Bool {
        switch entry {
        case .pullRequest(let pr):
            guard let last = pullRequests[PullRequestKey(repoId: pr.repoId, number: pr.number)] else { return true }
            return Self.observable(last) != Self.observable(pr)
        case .landed(let commit):
            guard let hasSize = landed[commit.sha] else { return true }
            return !hasSize && Self.hasSize(commit)
        case .covered(let day):
            return !covered.contains(CoveredKey(day: day.day, source: day.source))
        }
    }

    private func remember(_ entry: GitHubObservation) {
        switch entry {
        case .pullRequest(let pr):
            pullRequests[PullRequestKey(repoId: pr.repoId, number: pr.number)] = pr
            saw(repoId: pr.repoId, name: pr.repo, at: pr.observedAt)
        case .landed(let commit):
            landed[commit.sha] = landed[commit.sha] == true || Self.hasSize(commit)
            saw(repoId: commit.repoId, name: commit.repo, at: commit.observedAt)
        case .covered(let day):
            covered.insert(CoveredKey(day: day.day, source: day.source))
            lastCoveredAt[day.source] = max(lastCoveredAt[day.source] ?? .distantPast, day.observedAt)
        }
    }

    private func saw(repoId: Int64, name: String, at date: Date) {
        if let known = repositories[repoId], known.lastSeen > date { return }
        repositories[repoId] = SeenRepository(id: repoId, name: name, lastSeen: date)
    }

    private static func observable(_ pr: PullRequestObservation) -> PullRequestObservation {
        var stripped = pr
        stripped.observedAt = .distantPast
        stripped.repo = ""
        return stripped
    }

    private static func hasSize(_ commit: LandedCommit) -> Bool {
        commit.additions != nil && commit.deletions != nil
    }

    // MARK: Reading

    /// Whether a fetch of `source` has completed for the logical `day`.
    func isCovered(day: String, source: String) -> Bool {
        covered.contains(CoveredKey(day: day, source: source))
    }

    /// When a `covered` entry of `source` was last written. Each (day, source)
    /// is written once, so for `"poll"` this is the first poll of the latest
    /// day polled.
    func lastCovered(source: String) -> Date? {
        lastCoveredAt[source]
    }

    /// The repositories logged in the remembered window, most recently seen
    /// first. A PR or commit is only logged when something about it changes,
    /// so a rename shows once the repository next has something new.
    func seenRepositories() -> [SeenRepository] {
        repositories.values.sorted {
            $0.lastSeen != $1.lastSeen ? $0.lastSeen > $1.lastSeen : $0.id < $1.id
        }
    }

    /// Whether `sha` is logged with its size already.
    func hasSize(sha: String) -> Bool {
        landed[sha] == true
    }

    /// Observations made at or after `date`, oldest file first and in append
    /// order within a file. Reads only the files that can hold them — from the
    /// day before, in case the time zone has moved since. Unreadable lines are
    /// skipped.
    func entries(since date: Date) -> [GitHubObservation] {
        let first = day(of: date.addingTimeInterval(-86_400))
        return days().filter { $0 >= first }
            .flatMap { entries(inDay: $0) }
            .filter { $0.observedAt >= date }
    }

    /// Every day that has a file, in order. ISO dates sort as strings.
    func days() -> [String] {
        let names = (try? FileManager.default.contentsOfDirectory(atPath: directory.path)) ?? []
        return names.filter { $0.hasSuffix(".jsonl") }
            .map { String($0.dropLast(".jsonl".count)) }
            .sorted()
    }

    private func entries(inDay day: String) -> [GitHubObservation] {
        guard let text = try? String(contentsOf: fileURL(forDay: day), encoding: .utf8) else { return [] }
        return text.split(separator: "\n", omittingEmptySubsequences: true)
            .compactMap { Self.decode(Data($0.utf8)) }
    }

    // MARK: Plumbing

    private func openForAppending(day: String) throws -> FileHandle {
        if let handle, handleDay == day { return handle }
        closeHandle()
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        let url = fileURL(forDay: day)
        if !FileManager.default.fileExists(atPath: url.path) {
            FileManager.default.createFile(atPath: url.path, contents: nil)
        }
        let opened = try FileHandle(forUpdating: url)
        let end = try opened.seekToEnd()
        if end > 0 {
            try opened.seek(toOffset: end - 1)
            let last = try opened.read(upToCount: 1)
            try opened.seekToEnd()
            if last != Data([0x0A]) {
                try opened.write(contentsOf: Data([0x0A]))
            }
        }
        handle = opened
        handleDay = day
        return opened
    }

    private func closeHandle() {
        try? handle?.close()
        handle = nil
        handleDay = nil
    }

    private static func encode(_ entry: GitHubObservation) -> Data? {
        let encoder = JSONEncoder()
        // Sorted, but never pretty-printed: one observation has to be one line.
        encoder.outputFormatting = [.sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        guard var data = try? encoder.encode(entry) else { return nil }
        data.append(0x0A)
        return data
    }

    private static func decode(_ line: Data) -> GitHubObservation? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(GitHubObservation.self, from: line)
    }
}
