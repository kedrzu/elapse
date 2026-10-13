import Foundation
import Observation

/// The day's output as the capsule reads it.
///
/// Published from the log on disk as soon as the integration is on — at
/// launch or on switching on — before any poll has answered; nil only while
/// it is off. A failed poll leaves `summary` and `lastSuccess` where they
/// were and only sets `problem`, so the capsule can show the last numbers and
/// how old they are.
@MainActor
@Observable
final class GitHubOutputState {
    fileprivate(set) var summary: DailyOutputSummary?
    /// When a poll last succeeded; nil if the log has never seen one.
    fileprivate(set) var lastSuccess: Date?
    /// Why the last poll failed; nil once one succeeds.
    fileprivate(set) var problem: GitHubCLIStatus?

    init(summary: DailyOutputSummary? = nil, lastSuccess: Date? = nil, problem: GitHubCLIStatus? = nil) {
        self.summary = summary
        self.lastSuccess = lastSuccess
        self.problem = problem
    }
}

/// Polls GitHub while the integration is on: every five minutes, and at once
/// on launch, on switching on and on wake. Records what it saw in the
/// `GitHubLog`, fills in uncovered past worked days, and publishes the day's
/// output derived from the log into `state`.
///
/// One poll at a time. The wait between polls is a `Task.sleep` owned here
/// and cancelled whenever the poller stops or polls early — it is a fixed
/// five minutes, with none of the cadence juggling `TickScheduler` exists
/// for. A poll is an `async` function on the main actor that only awaits
/// `gh` and the fetcher, both of which run elsewhere; every await is followed
/// by a generation check, so a poll overtaken by switching off records nothing.
@MainActor
final class GitHubPoller {

    static let interval: Duration = .seconds(300)
    /// How far back worked days and log entries are read: the norm's 14
    /// worked days, with room for a fortnight off.
    static let lookback: TimeInterval = 31 * 86_400
    static let normDays = 14

    let state = GitHubOutputState()
    /// Called after every change to `state`, so the HUD can follow it without
    /// observing.
    var onPublish: (() -> Void)?

    private let fetcherCLI: any GitHubCLI
    private let log: GitHubLog
    private let settings: Settings
    private let wallClock: any WallClock
    private let loadEvents: @MainActor (_ since: Date) -> [SessionEvent]
    private let interval: Duration
    /// Where the last successful poll's time outlives a restart — the log
    /// covers a day once, so it only knows the day's first poll.
    private let defaults: UserDefaults
    static let lastPollKey = "githubLastPoll"

    private var started = false
    private var wasEnabled = false
    /// `gh` was not found. Looking again means a login-shell lookup, so the
    /// poller waits for the switch to be flipped or for the Settings card to
    /// find `gh` rather than trying every cycle.
    private var halted = false
    /// Bumped on switching off and on stop; a poll from an older generation
    /// records and publishes nothing.
    private var generation = 0
    private var inFlight: Task<Void, Never>?
    private var inFlightGeneration = 0
    private var pollAgain = false
    private var timer: Task<Void, Never>?
    private var derivedDay: String?

    init(cli: any GitHubCLI,
         log: GitHubLog,
         settings: Settings,
         wallClock: any WallClock,
         interval: Duration = GitHubPoller.interval,
         defaults: UserDefaults = StorageLocation.defaults,
         loadEvents: @escaping @MainActor (_ since: Date) -> [SessionEvent]) {
        self.fetcherCLI = cli
        self.log = log
        self.settings = settings
        self.wallClock = wallClock
        self.interval = interval
        self.loadEvents = loadEvents
        self.defaults = defaults
    }

    /// The poll running now, if any. For tests to await.
    var currentPoll: Task<Void, Never>? { inFlight }

    private var isActive: Bool { started && settings.githubEnabled }

    private var boundary: DayBoundary {
        DayBoundary(dayStartHour: settings.thresholds.dayStartHour, wallClock: wallClock)
    }

    private var fetcher: GitHubFetcher {
        GitHubFetcher(cli: fetcherCLI, timeZone: wallClock.timeZone)
    }

    // MARK: Triggers

    func start() {
        started = true
        wasEnabled = settings.githubEnabled
        if isActive { publishFromLog() }
        pollNow()
    }

    func stop() {
        started = false
        generation += 1
        cancelTimer()
        pollAgain = false
    }

    /// Switching on polls at once; switching off forgets everything shown;
    /// anything else — the threshold, the day's start, the excluded
    /// repositories — only re-derives.
    func settingsChanged() {
        let enabled = settings.githubEnabled
        defer { wasEnabled = enabled }
        guard started else { return }
        if !enabled {
            if wasEnabled { switchOff() }
        } else if !wasEnabled {
            halted = false
            publishFromLog()
            pollNow()
        } else if state.summary != nil {
            derive()
        }
    }

    func systemDidWake() {
        pollNow()
    }

    /// What the Settings card's own check of `gh` found. Finding `gh` lifts a
    /// halt; finding it logged in after a failed poll is worth a poll now
    /// rather than in five minutes.
    func cliChecked(_ status: GitHubCLIStatus) {
        guard isActive, status != .notInstalled else { return }
        let loggedIn = if case .loggedIn = status { true } else { false }
        guard halted || (loggedIn && state.problem != nil) else { return }
        halted = false
        pollNow()
    }

    /// Called on every engine tick: at the day boundary the numbers start
    /// again from zero without waiting for the next poll.
    func tick() {
        guard isActive, state.summary != nil, let derivedDay,
              boundary.dayKey(for: wallClock.now()) != derivedDay else { return }
        derive()
    }

    // MARK: Scheduling

    private func pollNow() {
        guard isActive, !halted else { return }
        cancelTimer()
        if inFlight != nil {
            // The running poll answers for now — unless it was overtaken by
            // switching off, in which case its answer is dropped and another
            // follows it.
            if inFlightGeneration != generation { pollAgain = true }
            return
        }
        let generation = self.generation
        inFlightGeneration = generation
        inFlight = Task { [weak self] in
            await self?.poll(generation)
            self?.pollFinished()
        }
    }

    private func pollFinished() {
        inFlight = nil
        if pollAgain {
            pollAgain = false
            pollNow()
        } else {
            scheduleNext()
        }
    }

    private func scheduleNext() {
        guard isActive, !halted else { return }
        cancelTimer()
        timer = Task { [weak self, interval] in
            try? await Task.sleep(for: interval)
            guard !Task.isCancelled else { return }
            self?.timer = nil
            self?.pollNow()
        }
    }

    private func cancelTimer() {
        timer?.cancel()
        timer = nil
    }

    private func switchOff() {
        generation += 1
        cancelTimer()
        halted = false
        pollAgain = false
        derivedDay = nil
        state.summary = nil
        state.lastSuccess = nil
        state.problem = nil
        onPublish?()
    }

    // MARK: Polling

    private func poll(_ generation: Int) async {
        let now = wallClock.now()
        let boundary = self.boundary
        let today = boundary.dayKey(for: now)
        let result = await fetch(.since(boundary.startOfLogicalDay(containing: now)), observedAt: now)
        guard generation == self.generation else { return }
        switch result {
        case .failure(let error):
            if error.status == .notInstalled { halted = true }
            state.problem = error.status
            onPublish?()
            return
        case .success(let entries):
            log.record(entries + [.covered(CoveredDay(observedAt: now, day: today, source: "poll"))])
            state.lastSuccess = now
            defaults.set(now, forKey: Self.lastPollKey)
            state.problem = nil
            derive()
        }
        if await backfill(generation) { derive() }
    }

    /// PRs, then commits, then the sizes of commits the log has no size for.
    /// Either search failing fails the fetch; sizes are best effort, and a
    /// commit logged without one is superseded once a later fetch has it.
    private func fetch(_ search: GitHubSearch, observedAt: Date)
        async -> Result<[GitHubObservation], GitHubFetchError> {
        let fetcher = self.fetcher
        let prs: [PullRequestObservation]
        switch await fetcher.pullRequests(search, observedAt: observedAt) {
        case .success(let found): prs = found
        case .failure(let error): return .failure(error)
        }
        var commits: [LandedCommit]
        switch await fetcher.landedCommits(search, observedAt: observedAt) {
        case .success(let found): commits = found
        case .failure(let error): return .failure(error)
        }
        let sizes = await fetcher.sizes(of: commits.filter { !log.hasSize(sha: $0.sha) })
        for index in commits.indices {
            guard let size = sizes[commits[index].sha] else { continue }
            commits[index].additions = size.additions
            commits[index].deletions = size.deletions
        }
        return .success(prs.map(GitHubObservation.pullRequest) + commits.map(GitHubObservation.landed))
    }

    /// Fetches each of the norm's worked days not yet backfilled, newest
    /// first, once. Stops at the first failure; the next successful
    /// poll picks up where it left. At most 14 commit searches in one go —
    /// half of GitHub's 30 a minute. Returns whether anything was recorded.
    private func backfill(_ generation: Int) async -> Bool {
        var recorded = false
        for day in missingDays() {
            guard let window = bounds(ofDay: day) else { continue }
            let result = await fetch(.day(start: window.start, end: window.end), observedAt: wallClock.now())
            guard generation == self.generation, case .success(let entries) = result else { return recorded }
            log.record(entries + [.covered(CoveredDay(observedAt: wallClock.now(), day: day, source: "backfill"))])
            recorded = true
        }
        return recorded
    }

    /// The norm's days — the last 14 worked days before today — not yet
    /// backfilled, newest first. A day seen only by polls counts as missing:
    /// work after its last poll (overnight, while asleep) is fetched once in
    /// full after the day ends.
    func missingDays() -> [String] {
        let now = wallClock.now()
        let boundary = self.boundary
        let today = boundary.dayKey(for: now)
        return workedDays(now: now, boundary: boundary)
            .filter { $0 < today }
            .sorted()
            .suffix(Self.normDays)
            .reversed()
            .filter { !log.isCovered(day: $0, source: "backfill") }
    }

    /// The instants a logical day key starts and ends at, built from date
    /// components as `DayBoundary` does, so a daylight-saving night is
    /// 23 or 25 hours long.
    private func bounds(ofDay key: String) -> (start: Date, end: Date)? {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = wallClock.timeZone
        let boundary = self.boundary
        guard let start = calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2],
                                                             hour: boundary.dayStartHour)) else { return nil }
        // Well inside the next logical day whatever the clocks did overnight.
        let end = boundary.startOfLogicalDay(containing: start.addingTimeInterval(36 * 3600))
        return (start, end)
    }

    // MARK: Deriving

    /// What the log already knows, with its real age, before any poll: every
    /// number is derived from the log, so a restart need not wait for GitHub.
    private func publishFromLog() {
        state.lastSuccess = defaults.object(forKey: Self.lastPollKey) as? Date
            ?? log.lastCovered(source: "poll")
        derive()
    }

    private func derive() {
        let now = wallClock.now()
        let boundary = self.boundary
        let today = boundary.dayKey(for: now)
        state.summary = DailyOutput.summary(entries: log.entries(since: now.addingTimeInterval(-Self.lookback)),
                                            boundary: boundary,
                                            day: today,
                                            workedDays: workedDays(now: now, boundary: boundary),
                                            excludedRepos: Set(settings.githubExcludedRepos.map(\.id)))
        derivedDay = today
        onPublish?()
    }

    /// Logical days whose work reached the pill's threshold, totalled the way
    /// History totals a day. Without the live session: the norm only reads
    /// days before today, which the log has whole.
    private func workedDays(now: Date, boundary: DayBoundary) -> Set<String> {
        let sessions = SessionHistory.sessions(from: loadEvents(now.addingTimeInterval(-Self.lookback)))
        let threshold = settings.thresholds.hudShow
        let byDay = SessionHistory.byDay(sessions, boundary: boundary)
        return Set(byDay.compactMap { key, list in
            list.reduce(0) { $0 + $1.seconds } >= threshold ? key : nil
        })
    }
}
