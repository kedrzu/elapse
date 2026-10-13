import Testing
import Foundation
@testable import Elapse

@Suite("GitHub log")
@MainActor
struct GitHubLogTests {

    private let warsaw = TimeZone(identifier: "Europe/Warsaw")!

    private func tempDirectory() -> URL {
        let url = FileManager.default.temporaryDirectory
            .appendingPathComponent("ElapseTests-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var now: Date { Date.local(2026, 10, 12, 15, 0) }

    private func log(_ base: URL) -> GitHubLog {
        GitHubLog(directory: base, timeZone: warsaw, now: now)
    }

    private func pr(at observedAt: Date? = nil, number: Int = 7, headSha: String = "aaa",
                    repo: String = "kedrzu/elapse", state: String = "OPEN") -> GitHubObservation {
        .pullRequest(PullRequestObservation(
            observedAt: observedAt ?? now, repoId: 42, repo: repo, number: number, state: state,
            createdAt: Date.local(2026, 10, 11, 9, 0), mergedAt: nil, closedAt: nil,
            base: "main", previousBase: nil, head: "feature", headSha: headSha,
            commits: 3, additions: 120, deletions: 8, defaultBranch: "main"))
    }

    private func landed(_ sha: String, at observedAt: Date? = nil,
                        additions: Int? = 10, deletions: Int? = 2) -> GitHubObservation {
        .landed(LandedCommit(observedAt: observedAt ?? now, repoId: 42, repo: "kedrzu/elapse", sha: sha,
                             committedAt: Date.local(2026, 10, 12, 11, 0),
                             additions: additions, deletions: deletions))
    }

    private func covered(_ day: String, _ source: String = "poll",
                         at observedAt: Date? = nil) -> GitHubObservation {
        .covered(CoveredDay(observedAt: observedAt ?? now, day: day, source: source))
    }

    private func lines(_ url: URL) throws -> [String] {
        try String(contentsOf: url, encoding: .utf8).split(separator: "\n").map(String.init)
    }

    // MARK: Format

    @Test("Every kind round-trips, one flat line with a kind")
    func roundTrip() throws {
        let base = tempDirectory()
        let entries = [pr(), landed("abc"), landed("def", additions: nil, deletions: nil), covered("2026-10-12")]
        #expect(log(base).record(entries) == entries)
        #expect(log(base).entries(since: now) == entries)

        let written = try lines(log(base).fileURL(forDay: "2026-10-12"))
        #expect(written.count == 4)
        #expect(written[0].hasPrefix(#"{"additions":120,"base":"main""#))
        #expect(written[0].contains(#""kind":"pr""#))
        #expect(written[1].contains(#""kind":"landed""#))
        #expect(written[3] == #"{"day":"2026-10-12","kind":"covered","observedAt":"2026-10-12T13:00:00Z","source":"poll"}"#)
        // Absent sizes are absent, not null.
        #expect(!written[2].contains("additions"))
    }

    @Test("Fields a later version adds are ignored when reading")
    func unknownFieldsAreTolerated() throws {
        let base = tempDirectory()
        let url = log(base).fileURL(forDay: "2026-10-12")
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try #"{"day":"2026-10-12","kind":"covered","observedAt":"2026-10-12T13:00:00Z","source":"poll","user":17}"#
            .appending("\n").write(to: url, atomically: true, encoding: .utf8)

        #expect(log(base).entries(since: now) == [covered("2026-10-12")])
    }

    // MARK: Damage

    @Test("An append after a torn last line does not glue onto it")
    func tornTailIsSeparated() throws {
        let base = tempDirectory()
        log(base).record([landed("first")])
        let url = log(base).fileURL(forDay: "2026-10-12")
        let handle = try FileHandle(forWritingTo: url)
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(#"{"kind":"landed","repoId":42,"sh"#.utf8))
        try handle.close()

        let reopened = log(base)
        #expect(reopened.record([landed("second")]) == [landed("second")])

        let written = try lines(url)
        #expect(written.count == 3)
        #expect(written[1] == #"{"kind":"landed","repoId":42,"sh"#)
        #expect(log(base).entries(since: now) == [landed("first"), landed("second")])
    }

    @Test("A corrupt line or an unknown kind costs that line, not the file")
    func unreadableLinesAreSkipped() throws {
        let base = tempDirectory()
        log(base).record([landed("one"), landed("two"), landed("three")])
        let url = log(base).fileURL(forDay: "2026-10-12")
        var written = try lines(url)
        written[0] = "{ not json at all"
        written.insert(#"{"kind":"review","observedAt":"2026-10-12T13:00:00Z","repoId":42}"#, at: 2)
        try (written.joined(separator: "\n") + "\n").write(to: url, atomically: true, encoding: .utf8)

        let reopened = log(base)
        #expect(reopened.entries(since: now) == [landed("two"), landed("three")])
        // The lost line is not known any more, so it can be written again.
        #expect(reopened.record([landed("one"), landed("two")]) == [landed("one")])
    }

    // MARK: Idempotency

    @Test("A PR is written again only when something observable changed")
    func pullRequestDedup() {
        let log = log(tempDirectory())
        #expect(log.record([pr()]).count == 1)
        // A later look at the same state, under a new repository name.
        #expect(log.record([pr(at: now.addingTimeInterval(300), repo: "kedrzu/renamed")]).isEmpty)
        // A push moved the head.
        let pushed = pr(at: now.addingTimeInterval(600), headSha: "bbb")
        #expect(log.record([pushed]) == [pushed])
        #expect(log.record([pr(at: now.addingTimeInterval(900), headSha: "bbb")]).isEmpty)
        // Another PR in the same repository is its own record.
        #expect(log.record([pr(number: 8)]).count == 1)
        // Back to the earlier head is a change against the last logged state.
        #expect(log.record([pr(at: now.addingTimeInterval(1200))]).count == 1)
    }

    @Test("Duplicates inside one batch are written once")
    func dedupWithinBatch() {
        let log = log(tempDirectory())
        #expect(log.record([pr(), pr(), landed("abc"), landed("abc"), covered("2026-10-12"), covered("2026-10-12")])
                == [pr(), landed("abc"), covered("2026-10-12")])
    }

    @Test("A landed SHA is written once, unless its size arrives later")
    func landedDedup() {
        let log = log(tempDirectory())
        let bare = landed("abc", additions: nil, deletions: nil)
        let sized = landed("abc", at: now.addingTimeInterval(60))
        #expect(log.record([bare]) == [bare])
        #expect(log.record([bare]).isEmpty)
        #expect(log.record([sized]) == [sized])
        #expect(log.record([sized, bare]).isEmpty)
        // Already sized from the start: nothing more to add.
        #expect(log.record([landed("def")]).count == 1)
        #expect(log.record([landed("def", additions: 99, deletions: 1)]).isEmpty)
    }

    @Test("A (day, source) is covered once; another source or day is not the same")
    func coveredDedup() {
        let log = log(tempDirectory())
        #expect(log.record([covered("2026-10-12")]).count == 1)
        #expect(log.record([covered("2026-10-12", at: now.addingTimeInterval(300))]).isEmpty)
        #expect(log.record([covered("2026-10-12", "backfill"), covered("2026-10-11")]).count == 2)
    }

    @Test("What was known before a restart is still known after it")
    func dedupSurvivesRestart() {
        let base = tempDirectory()
        // Written yesterday, so init has to read more than today's file.
        let yesterday = now.addingTimeInterval(-86_400)
        log(base).record([pr(at: yesterday), landed("abc", at: yesterday, additions: nil, deletions: nil),
                          covered("2026-10-11", at: yesterday)])
        log(base).record([landed("def")])

        let reopened = log(base)
        #expect(reopened.record([pr(), landed("abc", additions: nil, deletions: nil), landed("def"),
                                 covered("2026-10-11")]).isEmpty)
        #expect(reopened.record([landed("abc")]) == [landed("abc")])
        #expect(log(base).record([landed("abc"), pr(headSha: "bbb")]) == [pr(headSha: "bbb")])
    }

    @Test("Dates finer than a second do not defeat dedup across a restart")
    func subsecondDatesAreNormalised() {
        let base = tempDirectory()
        let fine = GitHubObservation.pullRequest(PullRequestObservation(
            observedAt: now, repoId: 1, repo: "a/b", number: 1, state: "OPEN",
            createdAt: now.addingTimeInterval(0.4), mergedAt: nil, closedAt: nil,
            base: "main", previousBase: nil, head: "x", headSha: "s",
            commits: 1, additions: 1, deletions: 1, defaultBranch: "main"))
        #expect(log(base).record([fine]).count == 1)
        #expect(log(base).record([fine]).isEmpty)
    }

    // MARK: Files

    @Test("Observations go to the file of their own local date; reads return what was observed since")
    func dayFilesAndWindow() {
        let base = tempDirectory()
        let log = log(base)
        let late = Date.local(2026, 10, 10, 23, 50)
        let early = Date.local(2026, 10, 11, 0, 20)
        log.record([landed("a", at: Date.local(2026, 10, 5, 12, 0)), landed("b", at: late), landed("c", at: early)])

        #expect(log.days() == ["2026-10-05", "2026-10-10", "2026-10-11"])
        #expect(log.entries(since: early) == [landed("c", at: early)])
        #expect(log.entries(since: Date.local(2026, 10, 10, 0, 0)) == [landed("b", at: late), landed("c", at: early)])
    }

    @Test("Init remembers only the recent files")
    func rememberedWindow() {
        let base = tempDirectory()
        log(base).record([landed("old", at: now.addingTimeInterval(-40 * 86_400)),
                          landed("recent", at: now.addingTimeInterval(-20 * 86_400))])
        #expect(log(base).record([landed("old"), landed("recent")]) == [landed("old")])
    }

    // MARK: Repositories

    private func commit(_ sha: String, repoId: Int64, repo: String, at observedAt: Date) -> GitHubObservation {
        .landed(LandedCommit(observedAt: observedAt, repoId: repoId, repo: repo, sha: sha,
                             committedAt: Date.local(2026, 10, 12, 11, 0), additions: 1, deletions: 1))
    }

    @Test("Repositories seen: by id, under the latest name, most recently seen first — and again after a restart")
    func seenRepositories() {
        let base = tempDirectory()
        let hour: TimeInterval = 3600
        log(base).record([
            commit("v1", repoId: 7, repo: "kedrzu/obisidian", at: now.addingTimeInterval(-3 * hour)),
            commit("e1", repoId: 42, repo: "kedrzu/elapse", at: now.addingTimeInterval(-5 * 86_400)),
            pr(at: now.addingTimeInterval(-2 * hour), repo: "kedrzu/elapse"),
            // Renamed since: same id, the later name wins.
            commit("v2", repoId: 7, repo: "kedrzu/vault", at: now.addingTimeInterval(-hour)),
            commit("old", repoId: 9, repo: "kedrzu/forgotten", at: now.addingTimeInterval(-40 * 86_400)),
            covered("2026-10-12"),
        ])

        let expected = [
            SeenRepository(id: 7, name: "kedrzu/vault", lastSeen: now.addingTimeInterval(-hour)),
            SeenRepository(id: 42, name: "kedrzu/elapse", lastSeen: now.addingTimeInterval(-2 * hour)),
        ]
        // Read back from disk: the remembered window only, so not the repository of 40 days ago.
        #expect(log(base).seenRepositories() == expected)
    }

    @Test("The log lives in github/ under the run's support directory, apart from events/")
    func ownDirectory() throws {
        #expect(GitHubLog.defaultDirectory
                == StorageLocation.supportDirectory.appendingPathComponent("github", isDirectory: true))
        #expect(GitHubLog.directory(in: StorageLocation.supportDirectory(accelerated: true))
                    .deletingLastPathComponent().lastPathComponent == "Elapse (fast)")

        let base = tempDirectory()
        let events = EventLog(directory: base, timeZone: warsaw)
        events.append(SessionEvent(at: now, kind: .sessionStarted))
        let eventFile = events.fileURL(forDay: events.day(of: now))
        let before = try Data(contentsOf: eventFile)

        let github = log(base)
        github.record([pr(), landed("abc"), covered("2026-10-12")])

        #expect(github.directoryURL == base.appendingPathComponent("github", isDirectory: true))
        #expect(FileManager.default.fileExists(atPath: base.appendingPathComponent("github/2026-10-12.jsonl").path))
        #expect(try Data(contentsOf: eventFile) == before)
        #expect(try FileManager.default.contentsOfDirectory(atPath: events.directoryURL.path) == ["2026-10-12.jsonl"])
    }
}
