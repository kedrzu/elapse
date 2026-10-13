import Foundation

/// Which slice of GitHub one fetch asks about.
enum GitHubSearch: Sendable, Equatable {
    /// The poll: pull requests touched and commits landed since `start`.
    case since(Date)
    /// The backfill of one past logical day: pull requests created and
    /// commits landed between its two boundaries.
    case day(start: Date, end: Date)
}

/// Why a fetch produced nothing — in the terms Settings already uses for `gh`.
struct GitHubFetchError: Error, Sendable, Equatable {
    var status: GitHubCLIStatus
}

/// Lines a landed commit changed.
struct CommitSize: Sendable, Equatable {
    var additions: Int
    var deletions: Int
}

/// Asks GitHub, through `gh`, what the user's work produced, and decodes the
/// answers into log entries.
///
/// Every query takes at most one page of 100 — best effort, never a paging
/// loop. The fetch methods are `@concurrent`: the runs and the decoding happen
/// off the caller's actor, so a main-actor poller only ever awaits.
struct GitHubFetcher: Sendable {

    static let pageSize = 100
    /// Commits per size query; each one is an aliased `repository` lookup.
    static let sizeBatch = 50

    let cli: any GitHubCLI
    /// The zone the query boundaries are written in, offset included.
    let timeZone: TimeZone

    // MARK: Fetching

    @concurrent
    func pullRequests(_ search: GitHubSearch, observedAt: Date) async
        -> Result<[PullRequestObservation], GitHubFetchError> {
        let query = Self.pullRequestQuery(qualifier: pullRequestQualifier(search))
        return await run(["api", "graphql", "-f", "query=\(query)"]).flatMap { output in
            guard let prs = Self.decodePullRequests(Data(output.utf8), observedAt: observedAt) else {
                return .failure(Self.unexpected)
            }
            return .success(prs)
        }
    }

    @concurrent
    func landedCommits(_ search: GitHubSearch, observedAt: Date) async
        -> Result<[LandedCommit], GitHubFetchError> {
        await run(["api", Self.commitSearchPath(qualifier: commitQualifier(search))]).flatMap { output in
            guard let commits = Self.decodeCommits(Data(output.utf8), observedAt: observedAt) else {
                return .failure(Self.unexpected)
            }
            return .success(commits)
        }
    }

    /// Sizes by SHA, best effort: a batch that fails, or a commit GitHub no
    /// longer resolves, is simply missing from the answer.
    @concurrent
    func sizes(of commits: [LandedCommit]) async -> [String: CommitSize] {
        var sizes: [String: CommitSize] = [:]
        for start in stride(from: 0, to: commits.count, by: Self.sizeBatch) {
            let batch = Array(commits[start..<min(start + Self.sizeBatch, commits.count)])
            let query = Self.sizeQuery(batch)
            // Read even when `gh` exits non-zero: GraphQL answers what it can
            // beside an error for an alias it could not resolve.
            guard case .success(let output) = await cli.run(arguments: ["api", "graphql", "-f", "query=\(query)"])
            else { continue }
            sizes.merge(Self.decodeSizes(Data(output.stdout.utf8), batch: batch)) { $1 }
        }
        return sizes
    }

    private static let unexpected = GitHubFetchError(status: .failed("unexpected response from GitHub"))

    private func run(_ arguments: [String]) async -> Result<String, GitHubFetchError> {
        let outcome = await cli.run(arguments: arguments)
        if case .success(let output) = outcome, output.exitCode == 0 { return .success(output.stdout) }
        return .failure(GitHubFetchError(status: GitHubCLIStatus(outcome)))
    }

    // MARK: Queries

    /// `2026-10-13T04:00:00+02:00` — the local offset written out, so the
    /// boundary means the same instant to GitHub as it does here.
    func timestamp(_ date: Date) -> String {
        Date.ISO8601FormatStyle(timeZoneSeparator: .colon, timeZone: timeZone).format(date)
    }

    func pullRequestQualifier(_ search: GitHubSearch) -> String {
        switch search {
        case .since(let start): "updated:>=\(timestamp(start))"
        case .day(let start, let end): "created:\(timestamp(start))..\(timestamp(end))"
        }
    }

    func commitQualifier(_ search: GitHubSearch) -> String {
        switch search {
        case .since(let start): "committer-date:>=\(timestamp(start))"
        case .day(let start, let end): "committer-date:\(timestamp(start))..\(timestamp(end))"
        }
    }

    static func pullRequestQuery(qualifier: String) -> String {
        """
        { viewer { login databaseId }
          prs: search(type: ISSUE, query: "is:pr author:@me \(qualifier) sort:updated-desc", first: \(pageSize)) {
            nodes { ... on PullRequest { number state createdAt mergedAt closedAt baseRefName headRefName headRefOid additions deletions
              commits { totalCount } repository { databaseId nameWithOwner defaultBranchRef { name } }
              timelineItems(itemTypes: [BASE_REF_CHANGED_EVENT], first: 5) { nodes { ... on BaseRefChangedEvent { previousRefName currentRefName } } } } } } }
        """
    }

    /// A REST path, so the query string is URL-encoded by hand: `+` separates
    /// terms, and the `+` of a UTC offset has to become `%2B`.
    static func commitSearchPath(qualifier: String) -> String {
        let encoded = qualifier.replacingOccurrences(of: "+", with: "%2B")
        return "search/commits?q=author:@me+\(encoded)&per_page=\(pageSize)"
    }

    /// One aliased `repository { object(oid:) }` per commit. Not `nodes(ids:)`
    /// with the REST `node_id`: GitHub answers those legacy ids with a
    /// deprecation warning.
    static func sizeQuery(_ commits: [LandedCommit]) -> String {
        let lookups = commits.enumerated().map { index, commit in
            let parts = commit.repo.split(separator: "/", maxSplits: 1).map(String.init)
            let owner = parts.first ?? ""
            let name = parts.count > 1 ? parts[1] : ""
            return "c\(index): repository(owner: \(literal(owner)), name: \(literal(name))) "
                + "{ object(oid: \(literal(commit.sha))) { ... on Commit { additions deletions } } }"
        }
        return "{ " + lookups.joined(separator: "\n") + " }"
    }

    private static func literal(_ text: String) -> String {
        let escaped = text.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
        return "\"\(escaped)\""
    }

    // MARK: Decoding

    /// The PRs in a search response; nil when the response is not one. A node
    /// missing a field the log needs is skipped rather than failing the rest.
    static func decodePullRequests(_ data: Data, observedAt: Date) -> [PullRequestObservation]? {
        guard let response = try? JSONDecoder().decode(PullRequestSearchResponse.self, from: data),
              let nodes = response.data?.prs?.nodes else { return nil }
        return nodes.prefix(pageSize).compactMap { node -> PullRequestObservation? in
            guard let node, let number = node.number, let state = node.state,
                  let createdAt = node.createdAt.flatMap(date), let base = node.baseRefName,
                  let head = node.headRefName, let headSha = node.headRefOid,
                  let repoId = node.repository?.databaseId, let repo = node.repository?.nameWithOwner
            else { return nil }
            return PullRequestObservation(
                observedAt: observedAt, repoId: repoId, repo: repo, number: number, state: state,
                createdAt: createdAt,
                mergedAt: node.mergedAt.flatMap(date), closedAt: node.closedAt.flatMap(date),
                base: base,
                // Oldest first: the first retarget remembers where the PR began.
                previousBase: node.timelineItems?.nodes?.lazy.compactMap { $0?.previousRefName }.first,
                head: head, headSha: headSha,
                commits: node.commits?.totalCount ?? 0,
                additions: node.additions ?? 0, deletions: node.deletions ?? 0,
                defaultBranch: node.repository?.defaultBranchRef?.name ?? "")
        }
    }

    /// The commits in a commit search response; nil when it is not one.
    static func decodeCommits(_ data: Data, observedAt: Date) -> [LandedCommit]? {
        guard let response = try? JSONDecoder().decode(CommitSearchResponse.self, from: data),
              let items = response.items else { return nil }
        return items.prefix(pageSize).compactMap { item -> LandedCommit? in
            guard let item, let sha = item.sha, let repoId = item.repository?.id,
                  let repo = item.repository?.fullName,
                  let committedAt = item.commit?.committer?.date.flatMap(date) else { return nil }
            return LandedCommit(observedAt: observedAt, repoId: repoId, repo: repo, sha: sha,
                                committedAt: committedAt, additions: nil, deletions: nil)
        }
    }

    /// Sizes from a `sizeQuery(batch)` response, keyed by the batch's SHAs.
    static func decodeSizes(_ data: Data, batch: [LandedCommit]) -> [String: CommitSize] {
        guard let response = try? JSONDecoder().decode(SizeResponse.self, from: data),
              let aliases = response.data else { return [:] }
        var sizes: [String: CommitSize] = [:]
        for (index, commit) in batch.enumerated() {
            guard let object = aliases["c\(index)"]??.object,
                  let additions = object.additions, let deletions = object.deletions else { continue }
            sizes[commit.sha] = CommitSize(additions: additions, deletions: deletions)
        }
        return sizes
    }

    /// GraphQL writes `2026-10-13T09:33:47Z`; commit search writes
    /// `2026-10-13T07:56:36.000+02:00`. Either, with or without a fraction.
    static func date(_ text: String) -> Date? {
        (try? Date(text, strategy: .iso8601))
            ?? (try? Date(text, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)))
    }
}

// MARK: Response shapes

// Everything optional: one odd node must not cost the rest of the answer.

private struct PullRequestSearchResponse: Decodable {
    struct Payload: Decodable { var prs: Search? }
    struct Search: Decodable { var nodes: [Node?]? }
    struct Node: Decodable {
        var number: Int?
        var state: String?
        var createdAt: String?
        var mergedAt: String?
        var closedAt: String?
        var baseRefName: String?
        var headRefName: String?
        var headRefOid: String?
        var additions: Int?
        var deletions: Int?
        var commits: Count?
        var repository: Repository?
        var timelineItems: Timeline?
    }
    struct Count: Decodable { var totalCount: Int? }
    struct Repository: Decodable {
        var databaseId: Int64?
        var nameWithOwner: String?
        var defaultBranchRef: Ref?
    }
    struct Ref: Decodable { var name: String? }
    struct Timeline: Decodable { var nodes: [Event?]? }
    struct Event: Decodable { var previousRefName: String? }

    var data: Payload?
}

private struct CommitSearchResponse: Decodable {
    struct Item: Decodable {
        var sha: String?
        var repository: Repository?
        var commit: Commit?
    }
    struct Repository: Decodable {
        var id: Int64?
        var fullName: String?
        enum CodingKeys: String, CodingKey {
            case id
            case fullName = "full_name"
        }
    }
    struct Commit: Decodable { var committer: Person? }
    struct Person: Decodable { var date: String? }

    var items: [Item?]?
}

private struct SizeResponse: Decodable {
    struct Repository: Decodable { var object: Object? }
    struct Object: Decodable {
        var additions: Int?
        var deletions: Int?
    }

    var data: [String: Repository?]?
}
