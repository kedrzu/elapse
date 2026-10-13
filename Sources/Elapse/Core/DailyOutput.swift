import Foundation

/// What the user's work produced on GitHub on one logical day, derived from
/// the GitHub log.
///
/// Every number is recomputed from the log with the current settings: a fact
/// belongs to the day of GitHub's timestamp (not of when Elapse saw it),
/// counts once per identifier, and an excluded repository vanishes from today
/// and from every norm day alike.
struct DailyOutput: Sendable, Equatable {
    /// Distinct commits that landed on a default branch.
    var landed: Int
    /// Lines of the landed commits whose size is known.
    var landedAdded: Int
    var landedDeleted: Int
    /// Landed commits no route reported a size for — lines are partial when
    /// this is above zero.
    var landedWithoutSize: Int
    /// Distinct pull requests created that day.
    var openedPRs: Int
    /// Distinct stacks those pull requests belong to.
    var stacks: Int

    static let zero = DailyOutput(landed: 0, landedAdded: 0, landedDeleted: 0,
                                  landedWithoutSize: 0, openedPRs: 0, stacks: 0)

    /// Today's output against the user's usual day.
    ///
    /// `workedDays` are the day keys on which work reached the HUD threshold;
    /// the norm is the median over the last 14 of them strictly before `day`.
    static func summary(entries: [GitHubObservation], boundary: DayBoundary, day: String,
                        workedDays: Set<String>, excludedRepos: Set<Int64>) -> DailyOutputSummary {
        let outputs = byDay(entries: entries, boundary: boundary, excludedRepos: excludedRepos)
        let normDays = workedDays.filter { $0 < day }.sorted().suffix(14)
        let window = normDays.map { outputs[$0] ?? .zero }
        return DailyOutputSummary(
            today: outputs[day] ?? .zero,
            landedNorm: norm(window.map(\.landed)),
            stacksNorm: norm(window.map(\.stacks)))
    }

    /// The output of every day the log has something for, keyed by logical day.
    static func byDay(entries: [GitHubObservation], boundary: DayBoundary,
                      excludedRepos: Set<Int64>) -> [String: DailyOutput] {
        var outputs: [String: DailyOutput] = [:]

        for commit in landedCommits(entries, excludedRepos: excludedRepos) {
            let key = boundary.dayKey(for: commit.committedAt)
            var output = outputs[key] ?? .zero
            output.landed += 1
            if let added = commit.additions, let deleted = commit.deletions {
                output.landedAdded += added
                output.landedDeleted += deleted
            } else {
                output.landedWithoutSize += 1
            }
            outputs[key] = output
        }

        let stacks = StackIndex(pullRequests(entries, excludedRepos: excludedRepos))
        var rootsByDay: [String: Set<StackIndex.Root>] = [:]
        for pr in stacks.pullRequests {
            let key = boundary.dayKey(for: pr.createdAt)
            outputs[key, default: .zero].openedPRs += 1
            rootsByDay[key, default: []].insert(stacks.root(of: pr))
        }
        for (key, roots) in rootsByDay {
            outputs[key, default: .zero].stacks = roots.count
        }
        return outputs
    }

    /// One entry per SHA, preferring one that carries a size; among equals the
    /// latest look wins.
    private static func landedCommits(_ entries: [GitHubObservation],
                                      excludedRepos: Set<Int64>) -> [LandedCommit] {
        var bySha: [String: LandedCommit] = [:]
        for case .landed(let commit) in entries where !excludedRepos.contains(commit.repoId) {
            guard let current = bySha[commit.sha] else {
                bySha[commit.sha] = commit
                continue
            }
            let currentSized = current.additions != nil && current.deletions != nil
            let newSized = commit.additions != nil && commit.deletions != nil
            if newSized && !currentSized
                || newSized == currentSized && commit.observedAt >= current.observedAt {
                bySha[commit.sha] = commit
            }
        }
        return Array(bySha.values)
    }

    /// The latest observation of each pull request; ties go to the later entry.
    private static func pullRequests(_ entries: [GitHubObservation],
                                     excludedRepos: Set<Int64>) -> [PullRequestObservation] {
        var latest: [StackIndex.PRKey: PullRequestObservation] = [:]
        for case .pullRequest(let pr) in entries where !excludedRepos.contains(pr.repoId) {
            let key = StackIndex.PRKey(pr)
            if let current = latest[key], current.observedAt > pr.observedAt { continue }
            latest[key] = pr
        }
        return Array(latest.values)
    }

    /// Median of the window; nil when there is nothing to compare with — no
    /// worked days, or a median of zero, which no percentage can be taken of.
    private static func norm(_ values: [Int]) -> Double? {
        guard !values.isEmpty else { return nil }
        let sorted = values.sorted()
        let middle = sorted.count / 2
        let median = sorted.count.isMultiple(of: 2)
            ? Double(sorted[middle - 1] + sorted[middle]) / 2
            : Double(sorted[middle])
        return median > 0 ? median : nil
    }
}

struct DailyOutputSummary: Sendable, Equatable {
    var today: DailyOutput
    /// Median landed commits on the usual day; nil means no percentage.
    var landedNorm: Double?
    /// Median stacks opened on the usual day; nil means no percentage.
    var stacksNorm: Double?
}

/// Groups pull requests into stacks without reading anything into branch
/// names: a PR aimed at the default branch starts a stack, a PR aimed at
/// another PR's head joins that PR's stack, and a PR aimed at a branch no
/// known PR has as its head joins the stack that branch names.
private struct StackIndex {

    struct PRKey: Hashable {
        var repoId: Int64
        var number: Int
        init(_ pr: PullRequestObservation) {
            repoId = pr.repoId
            number = pr.number
        }
    }

    enum Root: Hashable {
        case pullRequest(PRKey)
        case branch(repoId: Int64, name: String)
    }

    private struct Branch: Hashable {
        var repoId: Int64
        var name: String
    }

    let pullRequests: [PullRequestObservation]
    private let byHead: [Branch: PullRequestObservation]

    init(_ pullRequests: [PullRequestObservation]) {
        self.pullRequests = pullRequests
        var byHead: [Branch: PullRequestObservation] = [:]
        // A branch reopened as a new PR: the newest number holds it.
        for pr in pullRequests {
            let branch = Branch(repoId: pr.repoId, name: pr.head)
            if let current = byHead[branch], current.number > pr.number { continue }
            byHead[branch] = pr
        }
        self.byHead = byHead
    }

    /// The base the PR was stacked on. GitHub moves a PR onto the default
    /// branch once the PR below it merges; the earlier base still says where
    /// it belongs.
    private static func effectiveBase(_ pr: PullRequestObservation) -> String {
        if let previous = pr.previousBase, pr.base == pr.defaultBranch { return previous }
        return pr.base
    }

    func root(of pr: PullRequestObservation) -> Root {
        var current = pr
        var path: [PRKey] = []
        while true {
            let key = PRKey(current)
            if let start = path.firstIndex(of: key) {
                // A cycle has no bottom; name it by its lowest PR so every
                // member resolves to the same root.
                let lowest = path[start...].min { $0.number < $1.number } ?? key
                return .pullRequest(lowest)
            }
            path.append(key)
            let base = Self.effectiveBase(current)
            if base == current.defaultBranch { return .pullRequest(key) }
            guard let below = byHead[Branch(repoId: current.repoId, name: base)] else {
                return .branch(repoId: current.repoId, name: base)
            }
            current = below
        }
    }
}
