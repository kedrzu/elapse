import Foundation

/// One thing Elapse saw on GitHub, as it is written to the GitHub log.
///
/// Identifiers and numbers only — never titles: a title can change, and
/// nothing is derived from it. Repositories are identified by GitHub's numeric
/// id; the `nameWithOwner` beside it is informational, since a repository can
/// be renamed or transferred.
///
/// On disk each case is one flat JSON object with a `kind` discriminator
/// (`{"kind":"pr","number":12,"repoId":…}`), so lines stay grep-able. Decoding
/// ignores fields it does not know, so a later version may add some; an
/// unknown `kind` fails to decode and the log skips that line.
enum GitHubObservation: Codable, Sendable, Equatable {
    case pullRequest(PullRequestObservation)
    case landed(LandedCommit)
    case covered(CoveredDay)

    var observedAt: Date {
        switch self {
        case .pullRequest(let pr): pr.observedAt
        case .landed(let commit): commit.observedAt
        case .covered(let day): day.observedAt
        }
    }

    private enum Kind: String, Codable {
        case pr, landed, covered
    }

    private enum DiscriminatorKey: String, CodingKey {
        case kind
    }

    init(from decoder: any Decoder) throws {
        let container = try decoder.container(keyedBy: DiscriminatorKey.self)
        switch try container.decode(Kind.self, forKey: .kind) {
        case .pr: self = .pullRequest(try PullRequestObservation(from: decoder))
        case .landed: self = .landed(try LandedCommit(from: decoder))
        case .covered: self = .covered(try CoveredDay(from: decoder))
        }
    }

    func encode(to encoder: any Encoder) throws {
        // The payload's fields and `kind` share one object.
        var container = encoder.container(keyedBy: DiscriminatorKey.self)
        switch self {
        case .pullRequest(let pr):
            try container.encode(Kind.pr, forKey: .kind)
            try pr.encode(to: encoder)
        case .landed(let commit):
            try container.encode(Kind.landed, forKey: .kind)
            try commit.encode(to: encoder)
        case .covered(let day):
            try container.encode(Kind.covered, forKey: .kind)
            try day.encode(to: encoder)
        }
    }
}

/// A pull request as it looked at `observedAt`. Logged only when something
/// other than `observedAt` and `repo` changed since the last logged look.
struct PullRequestObservation: Codable, Sendable, Equatable {
    var observedAt: Date
    var repoId: Int64
    /// `nameWithOwner` at the time — informational; compare by `repoId`.
    var repo: String
    var number: Int
    /// `"OPEN"`, `"MERGED"` or `"CLOSED"`, as GitHub spells it.
    var state: String
    var createdAt: Date
    var mergedAt: Date?
    var closedAt: Date?
    var base: String
    /// The earliest base the PR had, if it was ever retargeted — a merged
    /// stack moves its PRs onto the default branch.
    var previousBase: String?
    var head: String
    var headSha: String
    var commits: Int
    var additions: Int
    var deletions: Int
    var defaultBranch: String
}

/// A commit seen on a repository's default branch.
struct LandedCommit: Codable, Sendable, Equatable {
    var observedAt: Date
    var repoId: Int64
    var repo: String
    var sha: String
    var committedAt: Date
    /// Nil when the route that found the commit did not carry its size.
    var additions: Int?
    var deletions: Int?
}

/// A repository the GitHub log has an entry for, under the name it was last
/// logged with.
struct SeenRepository: Equatable, Sendable {
    let id: Int64
    let name: String
    /// The latest `observedAt` of an entry for it.
    let lastSeen: Date
}

/// A logical day for which a fetch of `source` completed — what tells "nothing
/// happened" apart from "never looked".
struct CoveredDay: Codable, Sendable, Equatable {
    var observedAt: Date
    /// Logical day key, `YYYY-MM-DD` with the day-start boundary, computed by
    /// the caller.
    var day: String
    /// `"poll"` or `"backfill"`.
    var source: String
}
