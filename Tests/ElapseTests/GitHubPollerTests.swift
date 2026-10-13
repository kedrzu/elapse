import Foundation
import Synchronization
import Testing
@testable import Elapse

/// A GitHub that answers each kind of `gh` call the poller makes, and can be
/// told to fail.
final class ScriptedGitHub: Sendable {
    struct Script {
        var pullRequests = #"{"data":{"prs":{"nodes":[]}}}"#
        var commits = #"{"total_count":0,"incomplete_results":false,"items":[]}"#
        /// Every call answered with this, when set.
        var failure: GitHubCLIOutcome?
        /// Only the commit search answered with this, when set.
        var commitFailure: GitHubCLIOutcome?
    }

    let script = Mutex(Script())

    static func ok(_ stdout: String) -> GitHubCLIOutcome {
        .success(GitHubCLIOutput(exitCode: 0, stdout: stdout, stderr: ""))
    }

    func respond(_ arguments: [String]) -> GitHubCLIOutcome {
        let script = self.script.withLock { $0 }
        if let failure = script.failure { return failure }
        let last = arguments.last ?? ""
        if arguments.count > 1, arguments[1].hasPrefix("search/commits") {
            return script.commitFailure ?? Self.ok(script.commits)
        }
        if last.contains("prs: search") { return Self.ok(script.pullRequests) }
        if last.contains("object(oid:") {
            // Ten added, two deleted, for every commit asked about.
            let count = last.components(separatedBy: "object(oid:").count - 1
            let aliases = (0..<count).map { #""c\#($0)":{"object":{"additions":10,"deletions":2}}"# }
            return Self.ok(#"{"data":{"# + aliases.joined(separator: ",") + "}}")
        }
        return .success(GitHubCLIOutput(exitCode: 1, stdout: "", stderr: "unexpected call"))
    }

    static func commits(_ shas: [String], at date: String) -> String {
        let items = shas.map {
            #"{"sha":"\#($0)","repository":{"id":42,"full_name":"kedrzu/elapse"},"commit":{"committer":{"date":"\#(date)"}}}"#
        }
        return #"{"total_count":\#(shas.count),"incomplete_results":false,"items":["# + items.joined(separator: ",") + "]}"
    }

    static func pullRequest(number: Int, createdAt: String) -> String {
        #"""
        {"data":{"prs":{"nodes":[{"number":\#(number),"state":"OPEN","createdAt":"\#(createdAt)","mergedAt":null,"closedAt":null,
         "baseRefName":"main","headRefName":"feature-\#(number)","headRefOid":"abc\#(number)","additions":1,"deletions":1,
         "commits":{"totalCount":1},"repository":{"databaseId":42,"nameWithOwner":"kedrzu/elapse","defaultBranchRef":{"name":"main"}},
         "timelineItems":{"nodes":[]}}]}}}
        """#
    }
}

/// True the first time it is asked, false ever after.
private final class Once: Sendable {
    private let first = Mutex(true)
    func take() -> Bool { first.withLock { let was = $0; $0 = false; return was } }
}

/// Opens once, and lets every waiter through from then on.
private actor Gate {
    private var opened = false
    private var waiters: [CheckedContinuation<Void, Never>] = []

    func wait() async {
        guard !opened else { return }
        await withCheckedContinuation { waiters.append($0) }
    }

    func open() {
        opened = true
        waiters.forEach { $0.resume() }
        waiters.removeAll()
    }
}

@MainActor
@Suite("GitHub poller")
struct GitHubPollerTests {

    private let warsaw = TimeZone(identifier: "Europe/Warsaw")!

    /// Everything a poller is built from, on temporary directories.
    @MainActor
    final class Rig {
        let base: URL
        let defaults: UserDefaults
        let suite: String
        let settings: Settings
        let wall: FixedWallClock
        let eventLog: EventLog
        let github: ScriptedGitHub
        let cli: FakeGitHubCLI
        private(set) var log: GitHubLog
        private(set) var poller: GitHubPoller

        init(now: Date, enabled: Bool = true, respond: (@Sendable ([String]) async -> GitHubCLIOutcome)? = nil,
             interval: Duration = .seconds(3600)) {
            base = FileManager.default.temporaryDirectory
                .appendingPathComponent("ElapseTests-\(UUID().uuidString)", isDirectory: true)
            suite = "dev.kedrzu.Elapse.tests.\(UUID().uuidString)"
            defaults = UserDefaults(suiteName: suite)!
            settings = Settings(defaults: defaults)
            settings.githubEnabled = enabled
            // Two hours, so that a day just under it is still a session worth
            // keeping (over a minute) under the `ELAPSE_FAST` the test host runs with.
            settings.showHUDAfterMinutes = 120
            wall = FixedWallClock(now)
            eventLog = EventLog(directory: base, timeZone: TimeZone(identifier: "Europe/Warsaw")!)
            let github = ScriptedGitHub()
            self.github = github
            cli = FakeGitHubCLI(respond: respond ?? { github.respond($0) })
            log = GitHubLog(directory: base, timeZone: TimeZone(identifier: "Europe/Warsaw")!, now: now)
            poller = Rig.makePoller(cli: cli, log: log, settings: settings, defaults: defaults, wall: wall,
                                    eventLog: eventLog, interval: interval)
        }

        private static func makePoller(cli: FakeGitHubCLI, log: GitHubLog, settings: Settings,
                                       defaults: UserDefaults,
                                       wall: FixedWallClock, eventLog: EventLog,
                                       interval: Duration) -> GitHubPoller {
            GitHubPoller(cli: cli, log: log, settings: settings, wallClock: wall, interval: interval,
                         defaults: defaults, loadEvents: { eventLog.recent(since: $0) })
        }

        /// A quit and a launch: a fresh log read back from disk and a fresh poller.
        func restart() {
            poller.stop()
            log = GitHubLog(directory: base, timeZone: TimeZone(identifier: "Europe/Warsaw")!, now: wall.date)
            poller = Rig.makePoller(cli: cli, log: log, settings: settings, defaults: defaults, wall: wall,
                                    eventLog: eventLog, interval: .seconds(3600))
        }

        /// A session of `seconds` starting at `start`, as the engine logs one.
        func worked(_ start: Date, seconds: TimeInterval) {
            eventLog.append(SessionEvent(at: start, kind: .sessionStarted))
            eventLog.append(SessionEvent(at: start.addingTimeInterval(seconds), kind: .sessionEnded,
                                         seconds: seconds, reason: "break"))
        }

        var threshold: TimeInterval { settings.thresholds.hudShow }

        /// Waits out every poll already started, including one queued behind it.
        func settle() async {
            while let poll = poller.currentPoll { await poll.value }
        }

        var calls: [[String]] { cli.receivedArguments }
        var pullRequestQueries: [String] { calls.compactMap { $0.last }.filter { $0.contains("prs: search") } }
        var commitSearches: [String] { calls.compactMap { $0.count > 1 ? $0[1] : nil }.filter { $0.hasPrefix("search/commits") } }

        func tearDown() {
            poller.stop()
            UserDefaults.standard.removePersistentDomain(forName: suite)
            try? FileManager.default.removeItem(at: base)
        }
    }

    private let noon = Date.local(2026, 10, 13, 12, 0)

    // MARK: Off, missing, logged out

    @Test("Switched off, nothing at all runs gh")
    func offRunsNothing() async {
        let rig = Rig(now: noon, enabled: false)
        defer { rig.tearDown() }

        rig.poller.start()
        rig.poller.systemDidWake()
        rig.poller.tick()
        rig.poller.settingsChanged()
        rig.poller.cliChecked(.loggedIn(login: "kedrzu"))
        await rig.settle()

        #expect(rig.calls.isEmpty)
        #expect(rig.poller.state.summary == nil)
    }

    @Test("Switched off mid-session, polling stops and the numbers go")
    func switchingOff() async {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.poller.start()
        await rig.settle()
        #expect(rig.poller.state.summary != nil)
        let before = rig.calls.count

        rig.settings.githubEnabled = false
        rig.poller.settingsChanged()
        rig.poller.systemDidWake()
        await rig.settle()

        #expect(rig.calls.count == before)
        #expect(rig.poller.state.summary == nil)
        #expect(rig.poller.state.lastSuccess == nil)
    }

    @Test("gh not installed: one look, then nothing until the switch or the card finds it")
    func notInstalledHalts() async throws {
        let rig = Rig(now: noon, respond: { _ in .failure(.notInstalled) }, interval: .milliseconds(10))
        defer { rig.tearDown() }

        rig.poller.start()
        await rig.settle()
        #expect(rig.calls.count == 1)
        #expect(rig.poller.state.problem == .notInstalled)

        // Not the timer, not a wake, not an unrelated setting, not a card that
        // did not find it either.
        try await Task.sleep(for: .milliseconds(100))
        rig.poller.systemDidWake()
        rig.poller.settingsChanged()
        rig.poller.cliChecked(.notInstalled)
        await rig.settle()
        #expect(rig.calls.count == 1)

        // The card found it.
        rig.poller.cliChecked(.notLoggedIn)
        await rig.settle()
        #expect(rig.calls.count == 2)

        // The switch flipped off and on.
        rig.settings.githubEnabled = false
        rig.poller.settingsChanged()
        rig.settings.githubEnabled = true
        rig.poller.settingsChanged()
        await rig.settle()
        #expect(rig.calls.count == 3)
    }

    @Test("gh not logged in: the first call fails locally and nothing else is asked")
    func notLoggedIn() async {
        let loggedOut: GitHubCLIOutcome = .success(GitHubCLIOutput(exitCode: 4, stdout: "", stderr: "gh auth login"))
        let rig = Rig(now: noon, respond: { _ in loggedOut })
        defer { rig.tearDown() }
        rig.worked(Date.local(2026, 10, 12, 9, 0), seconds: rig.threshold + 600)

        rig.poller.start()
        await rig.settle()

        #expect(rig.calls.count == 1)
        #expect(rig.commitSearches.isEmpty)
        #expect(rig.poller.state.problem == .notLoggedIn)
        #expect(rig.poller.state.summary?.today == .zero)
        #expect(rig.poller.state.lastSuccess == nil)
    }

    // MARK: The main actor

    @Test("While gh runs the main actor is free, and a second trigger does not overlap")
    func neverBlocks() async {
        let gate = Gate()
        let (started, signal) = AsyncStream<Void>.makeStream()
        let github = ScriptedGitHub()
        let rig = Rig(now: noon, respond: { arguments in
            signal.yield()
            await gate.wait()
            return github.respond(arguments)
        })
        defer { rig.tearDown() }

        rig.poller.start()
        for await _ in started { break }

        // Here, on the main actor, with `gh` still running.
        #expect(rig.poller.currentPoll != nil)
        #expect(rig.poller.state.lastSuccess == nil)
        rig.poller.systemDidWake()
        rig.poller.tick()

        await gate.open()
        await rig.settle()
        #expect(rig.pullRequestQueries.count == 1)
        #expect(rig.poller.state.lastSuccess == noon)
    }

    // MARK: A poll

    @Test("A poll asks for today since 4:00 local, records it and publishes it")
    func poll() async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.github.script.withLock {
            $0.pullRequests = ScriptedGitHub.pullRequest(number: 7, createdAt: "2026-10-13T08:00:00Z")
            $0.commits = ScriptedGitHub.commits(["a1", "a2"], at: "2026-10-13T09:00:00.000+02:00")
        }

        rig.poller.start()
        await rig.settle()

        #expect(rig.pullRequestQueries.count == 1)
        #expect(rig.pullRequestQueries[0].contains("is:pr author:@me updated:>=2026-10-13T04:00:00+02:00"))
        #expect(rig.commitSearches == ["search/commits?q=author:@me+committer-date:>=2026-10-13T04:00:00%2B02:00&per_page=100"])

        let summary = try #require(rig.poller.state.summary)
        #expect(summary.today.openedPRs == 1)
        #expect(summary.today.landed == 2)
        #expect(summary.today.landedAdded == 20)
        #expect(summary.today.landedWithoutSize == 0)
        #expect(rig.poller.state.lastSuccess == noon)
        #expect(rig.log.isCovered(day: "2026-10-13", source: "poll"))
        #expect(rig.log.entries(since: noon).contains(.covered(CoveredDay(observedAt: noon, day: "2026-10-13", source: "poll"))))
    }

    @Test("Commits already logged with a size are not sized again")
    func sizesOnlyOnce() async {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.github.script.withLock { $0.commits = ScriptedGitHub.commits(["a1"], at: "2026-10-13T09:00:00+02:00") }

        rig.poller.start()
        await rig.settle()
        rig.wall.date = noon.addingTimeInterval(300)
        rig.poller.systemDidWake()
        await rig.settle()

        let sizeQueries = rig.calls.compactMap(\.last).filter { $0.contains("object(oid:") }
        #expect(sizeQueries.count == 1)
    }

    @Test("More than 100 results: the first 100, one request, no paging")
    func noPaging() async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.github.script.withLock {
            $0.commits = ScriptedGitHub.commits((0..<150).map { "sha\($0)" }, at: "2026-10-13T09:00:00+02:00")
        }

        rig.poller.start()
        await rig.settle()

        #expect(rig.commitSearches.count == 1)
        #expect(!rig.calls.joined().contains { $0.contains("page=2") || $0.contains("after:") })
        #expect(try #require(rig.poller.state.summary).today.landed == 100)
    }

    // MARK: Failure

    @Test("A failed poll keeps the last numbers and the last success",
          arguments: [
              ScriptedGitHub.Script(failure: .failure(.timedOut)),
              ScriptedGitHub.Script(failure: .success(GitHubCLIOutput(
                  exitCode: 1, stdout: "", stderr: "gh: API rate limit exceeded for user ID 2473784."))),
              ScriptedGitHub.Script(commitFailure: .success(GitHubCLIOutput(
                  exitCode: 1, stdout: "", stderr: "error connecting to api.github.com"))),
          ])
    func failureKeepsNumbers(_ failing: ScriptedGitHub.Script) async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.github.script.withLock { $0.commits = ScriptedGitHub.commits(["a1"], at: "2026-10-13T09:00:00+02:00") }
        rig.poller.start()
        await rig.settle()
        let published = try #require(rig.poller.state.summary)

        rig.github.script.withLock {
            $0.failure = failing.failure
            $0.commitFailure = failing.commitFailure
            $0.commits = ScriptedGitHub.commits(["a1", "a2", "a3"], at: "2026-10-13T12:01:00+02:00")
        }
        rig.wall.date = noon.addingTimeInterval(300)
        rig.poller.systemDidWake()
        await rig.settle()

        #expect(rig.poller.state.summary == published)
        #expect(rig.poller.state.lastSuccess == noon)
        #expect(rig.poller.state.problem != nil)
    }

    // MARK: Backfill

    @Test("Backfill fetches each worked day not yet backfilled once, and never again after a restart")
    func backfill() async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        let hud = rig.threshold
        rig.worked(Date.local(2026, 10, 12, 9, 0), seconds: hud + 600)  // worked, never seen
        rig.worked(Date.local(2026, 10, 11, 9, 0), seconds: hud - 1)    // just short of it
        rig.worked(Date.local(2026, 10, 10, 9, 0), seconds: hud + 600)  // worked, backfilled already
        rig.worked(Date.local(2026, 10, 9, 22, 0), seconds: hud + 600)  // worked, seen only by polls
        rig.worked(Date.local(2026, 10, 8, 2, 0), seconds: hud)         // worked: the 7th's logical day
        rig.worked(Date.local(2026, 10, 13, 9, 0), seconds: hud + 600)  // today: the poll's, not backfill's
        rig.log.record([
            .covered(CoveredDay(observedAt: Date.local(2026, 10, 11, 8, 0), day: "2026-10-10", source: "backfill")),
            .covered(CoveredDay(observedAt: Date.local(2026, 10, 9, 21, 0), day: "2026-10-09", source: "poll")),
        ])

        rig.poller.start()
        await rig.settle()

        let created = rig.pullRequestQueries.filter { $0.contains("created:") }
        #expect(created.count == 3)
        #expect(created[0].contains("created:2026-10-12T04:00:00+02:00..2026-10-13T04:00:00+02:00"))
        #expect(created[1].contains("created:2026-10-09T04:00:00+02:00..2026-10-10T04:00:00+02:00"))
        #expect(created[2].contains("created:2026-10-07T04:00:00+02:00..2026-10-08T04:00:00+02:00"))
        #expect(rig.commitSearches.contains(
            "search/commits?q=author:@me+committer-date:2026-10-12T04:00:00%2B02:00..2026-10-13T04:00:00%2B02:00&per_page=100"))
        #expect(rig.commitSearches.count == 4)
        for day in ["2026-10-12", "2026-10-09", "2026-10-07"] {
            #expect(rig.log.entries(since: noon).contains(.covered(CoveredDay(observedAt: noon, day: day, source: "backfill"))))
        }
        #expect(rig.poller.missingDays().isEmpty)

        // A second poll in the same run, and a restart: only today again.
        let before = rig.calls.count
        rig.wall.date = noon.addingTimeInterval(300)
        rig.poller.systemDidWake()
        await rig.settle()
        rig.restart()
        rig.poller.start()
        await rig.settle()

        let later = rig.calls.dropFirst(before).compactMap(\.last)
        #expect(!later.contains { $0.contains("created:") })
        #expect(rig.commitSearches.count == 6)
    }

    @Test("A day seen only by polls is fetched once in full after it ends, then never again")
    func pollOnlyDayBackfilledOnce() async {
        let rig = Rig(now: Date.local(2026, 10, 13, 22, 0))
        defer { rig.tearDown() }
        rig.worked(Date.local(2026, 10, 13, 9, 0), seconds: rig.threshold + 600)

        // Polled during the day: not backfilled, it is today.
        rig.poller.start()
        await rig.settle()
        #expect(rig.log.isCovered(day: "2026-10-13", source: "poll"))
        #expect(!rig.pullRequestQueries.contains { $0.contains("created:") })

        // The next morning: the whole of yesterday, once — overnight work included.
        rig.wall.date = Date.local(2026, 10, 14, 9, 0)
        rig.poller.systemDidWake()
        await rig.settle()
        let created = rig.pullRequestQueries.filter { $0.contains("created:") }
        #expect(created.count == 1)
        #expect(created.first?.contains("created:2026-10-13T04:00:00+02:00..2026-10-14T04:00:00+02:00") == true)

        rig.wall.date = Date.local(2026, 10, 14, 9, 5)
        rig.poller.systemDidWake()
        await rig.settle()
        rig.restart()
        rig.poller.start()
        await rig.settle()
        #expect(rig.pullRequestQueries.filter { $0.contains("created:") }.count == 1)
    }

    @Test("A backfill that fails stops, and the next poll picks it up")
    func backfillRetries() async {
        let once = Once()
        let github = ScriptedGitHub()
        // The poll works; the first backfill day does not.
        let rig = Rig(now: noon, respond: { arguments in
            if arguments.last?.contains("created:") == true, once.take() { return .failure(.timedOut) }
            return github.respond(arguments)
        })
        defer { rig.tearDown() }
        rig.worked(Date.local(2026, 10, 12, 9, 0), seconds: rig.threshold + 600)
        rig.worked(Date.local(2026, 10, 10, 9, 0), seconds: rig.threshold + 600)

        rig.poller.start()
        await rig.settle()
        #expect(rig.poller.missingDays() == ["2026-10-12", "2026-10-10"])
        #expect(rig.pullRequestQueries.filter { $0.contains("created:") }.count == 1)
        #expect(rig.poller.state.problem == nil)

        rig.wall.date = noon.addingTimeInterval(300)
        rig.poller.systemDidWake()
        await rig.settle()
        #expect(rig.poller.missingDays().isEmpty)
    }

    // MARK: Deriving

    @Test("Started over a log, today's numbers and the last poll's time are up before gh answers")
    func publishesFromLogAtStart() async throws {
        let gate = Gate()
        let github = ScriptedGitHub()
        let rig = Rig(now: noon, respond: { arguments in
            await gate.wait()
            return github.respond(arguments)
        })
        defer { rig.tearDown() }
        let firstPoll = Date.local(2026, 10, 13, 10, 0)
        rig.log.record([
            .landed(LandedCommit(observedAt: firstPoll, repoId: 42, repo: "kedrzu/elapse", sha: "t1",
                                 committedAt: Date.local(2026, 10, 13, 9, 0), additions: 3, deletions: 1)),
            .landed(LandedCommit(observedAt: firstPoll, repoId: 42, repo: "kedrzu/elapse", sha: "t2",
                                 committedAt: Date.local(2026, 10, 13, 9, 30), additions: 3, deletions: 1)),
            .covered(CoveredDay(observedAt: Date.local(2026, 10, 12, 18, 0), day: "2026-10-12", source: "poll")),
            .covered(CoveredDay(observedAt: firstPoll, day: "2026-10-13", source: "poll")),
            .covered(CoveredDay(observedAt: Date.local(2026, 10, 13, 11, 0), day: "2026-10-11", source: "backfill")),
        ])

        // Nothing stored yet: the log's day-first poll is the best guess.
        rig.restart()
        rig.poller.start()
        #expect(rig.poller.currentPoll != nil)
        #expect(try #require(rig.poller.state.summary).today.landed == 2)
        #expect(rig.poller.state.lastSuccess == firstPoll)
        await gate.open()
        await rig.settle()

        // That poll succeeded at noon. A restart an hour later reports noon,
        // not the day's first poll — read synchronously, before gh can answer.
        #expect(rig.poller.state.lastSuccess == noon)
        rig.wall.date = noon.addingTimeInterval(3600)
        rig.restart()
        rig.poller.start()
        #expect(rig.poller.state.lastSuccess == noon)
        #expect(try #require(rig.poller.state.summary).today.landed == 2)
        await rig.settle()
    }

    @Test("At 4:00 the numbers start from zero without a poll")
    func dayRollover() async throws {
        let late = Date.local(2026, 10, 13, 23, 0)
        let rig = Rig(now: late)
        defer { rig.tearDown() }
        rig.github.script.withLock { $0.commits = ScriptedGitHub.commits(["a1"], at: "2026-10-13T22:00:00+02:00") }
        rig.poller.start()
        await rig.settle()
        #expect(try #require(rig.poller.state.summary).today.landed == 1)
        let calls = rig.calls.count

        rig.wall.date = Date.local(2026, 10, 14, 3, 59)
        rig.poller.tick()
        #expect(try #require(rig.poller.state.summary).today.landed == 1)

        rig.wall.date = Date.local(2026, 10, 14, 4, 0)
        rig.poller.tick()
        #expect(try #require(rig.poller.state.summary).today == .zero)
        #expect(rig.calls.count == calls)
    }

    @Test("The norm counts only days that reached the pill's threshold")
    func normFromWorkedDays() async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.worked(Date.local(2026, 10, 12, 9, 0), seconds: rig.threshold + 600)
        rig.worked(Date.local(2026, 10, 11, 9, 0), seconds: rig.threshold - 1)
        rig.log.record([
            .landed(LandedCommit(observedAt: noon, repoId: 42, repo: "kedrzu/elapse", sha: "y1",
                                 committedAt: Date.local(2026, 10, 12, 10, 0), additions: 1, deletions: 1)),
            .landed(LandedCommit(observedAt: noon, repoId: 42, repo: "kedrzu/elapse", sha: "y2",
                                 committedAt: Date.local(2026, 10, 12, 11, 0), additions: 1, deletions: 1)),
            .covered(CoveredDay(observedAt: noon, day: "2026-10-12", source: "poll")),
        ])

        rig.poller.start()
        await rig.settle()

        // The 11th, too short, would have pulled the median to 1.
        #expect(try #require(rig.poller.state.summary).landedNorm == 2)
    }

    // MARK: Excluded repositories

    private func commit(_ sha: String, repoId: Int64, repo: String, committedAt: Date) -> GitHubObservation {
        .landed(LandedCommit(observedAt: noon, repoId: repoId, repo: repo, sha: sha,
                             committedAt: committedAt, additions: 1, deletions: 1))
    }

    @Test("Excluding a repository re-derives today and the norm from the log at once, by id, without gh")
    func exclusionRederives() async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.worked(Date.local(2026, 10, 12, 9, 0), seconds: rig.threshold + 600)
        let yesterday = Date.local(2026, 10, 12, 10, 0)
        let today = Date.local(2026, 10, 13, 10, 0)
        rig.log.record([
            // The vault backing itself up, logged under the name it had then…
            commit("v1", repoId: 7, repo: "kedrzu/obisidian", committedAt: yesterday),
            commit("v2", repoId: 7, repo: "kedrzu/obisidian", committedAt: yesterday),
            commit("v3", repoId: 7, repo: "kedrzu/obisidian", committedAt: yesterday),
            commit("e1", repoId: 42, repo: "kedrzu/elapse", committedAt: yesterday),
            // …and since its rename.
            commit("v4", repoId: 7, repo: "kedrzu/vault", committedAt: today),
            commit("v5", repoId: 7, repo: "kedrzu/vault", committedAt: today),
            commit("e2", repoId: 42, repo: "kedrzu/elapse", committedAt: today),
        ])
        rig.poller.start()
        await rig.settle()
        let counted = try #require(rig.poller.state.summary)
        #expect(counted.today.landed == 3)
        #expect(counted.landedNorm == 4)
        let calls = rig.calls.count

        // Added under its old name: still the same repository.
        rig.settings.githubExcludedRepos = [ExcludedRepo(id: 7, name: "kedrzu/obisidian")]
        rig.poller.settingsChanged()

        let excluded = try #require(rig.poller.state.summary)
        #expect(excluded.today.landed == 1)
        #expect(excluded.landedNorm == 1)

        rig.settings.githubExcludedRepos = []
        rig.poller.settingsChanged()

        #expect(rig.poller.state.summary == counted)
        await rig.settle()
        #expect(rig.calls.count == calls)
    }

    @Test("An excluded repository is still logged, so taking it off the list brings it back")
    func excludedStillLogged() async throws {
        let rig = Rig(now: noon)
        defer { rig.tearDown() }
        rig.settings.githubExcludedRepos = [ExcludedRepo(id: 42, name: "kedrzu/elapse")]
        rig.github.script.withLock {
            $0.pullRequests = ScriptedGitHub.pullRequest(number: 7, createdAt: "2026-10-13T08:00:00Z")
            $0.commits = ScriptedGitHub.commits(["a1", "a2"], at: "2026-10-13T09:00:00+02:00")
        }

        rig.poller.start()
        await rig.settle()

        #expect(try #require(rig.poller.state.summary).today == .zero)
        let logged = rig.log.entries(since: noon)
        #expect(logged.filter { if case .landed(let c) = $0 { c.repoId == 42 } else { false } }.count == 2)
        #expect(logged.contains { if case .pullRequest(let pr) = $0 { pr.repoId == 42 } else { false } })

        let calls = rig.calls.count
        rig.settings.githubExcludedRepos = []
        rig.poller.settingsChanged()

        let summary = try #require(rig.poller.state.summary)
        #expect(summary.today.landed == 2)
        #expect(summary.today.openedPRs == 1)
        await rig.settle()
        #expect(rig.calls.count == calls)
    }
}
