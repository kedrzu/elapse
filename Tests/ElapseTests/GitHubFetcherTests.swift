import Foundation
import Testing
@testable import Elapse

/// Decoding of real `gh` answers, recorded on 2026-10-13 against the user's
/// account and trimmed to a few nodes (no titles are queried; commit messages
/// and author details were cut from the commit search).
@Suite("GitHub fetcher")
struct GitHubFetcherTests {

    private static let warsaw = TimeZone(identifier: "Europe/Warsaw")!
    private static let observedAt = Date.local(2026, 10, 13, 13, 0)

    private static func iso(_ text: String) -> Date {
        try! Date(text, strategy: .iso8601)
    }

    private static func ok(_ stdout: String) -> GitHubCLIOutcome {
        .success(GitHubCLIOutput(exitCode: 0, stdout: stdout, stderr: ""))
    }

    // MARK: Pull requests

    @Test("The poll's PR search decodes into one observation per node")
    func pollPullRequests() throws {
        let prs = try #require(GitHubFetcher.decodePullRequests(Data(Fixtures.pollPullRequests.utf8),
                                                                observedAt: Self.observedAt))
        #expect(prs.map(\.number) == [493, 218, 488])

        let stacked = prs[0]
        #expect(stacked == PullRequestObservation(
            observedAt: Self.observedAt, repoId: 1219249215, repo: "healedcare/healed", number: 493,
            state: "OPEN", createdAt: Self.iso("2026-10-13T09:33:47Z"), mergedAt: nil, closedAt: nil,
            base: "feature/hld-574-implement-tracking-consent-and-consent-records-for-the--s4",
            previousBase: nil,
            head: "feature/hld-574-implement-tracking-consent-and-consent-records-for-the--s5",
            headSha: "60df500e12007a92947a327ecd005831973b0fc7",
            commits: 13, additions: 6545, deletions: 74, defaultBranch: "main"))

        let merged = prs[2]
        #expect(merged.state == "MERGED")
        #expect(merged.mergedAt == Self.iso("2026-10-13T07:43:04Z"))
        #expect(merged.closedAt == Self.iso("2026-10-13T07:43:04Z"))
        #expect(prs[1].repoId == 627885104)
        #expect(prs[1].repo == "kedrzu/nzyme")
    }

    @Test("A retargeted PR keeps the base it started on")
    func previousBase() throws {
        let prs = try #require(GitHubFetcher.decodePullRequests(Data(Fixtures.backfillPullRequests.utf8),
                                                                observedAt: Self.observedAt))
        let retargeted = try #require(prs.first { $0.number == 417 })
        #expect(retargeted.base == "main")
        #expect(retargeted.previousBase == "feature/hld-561-move-landing-page-to-main-repo-and-aws--s2")
        #expect(prs.first { $0.number == 422 }?.previousBase == nil)
        #expect(prs.first { $0.number == 415 }?.state == "CLOSED")
    }

    @Test("A node missing a needed field is skipped, not the whole answer")
    func oddNodeSkipped() throws {
        let json = #"{"data":{"prs":{"nodes":[{}, null, {"number":1}]}}}"#
        #expect(GitHubFetcher.decodePullRequests(Data(json.utf8), observedAt: Self.observedAt) == [])
    }

    @Test("Something that is not a search answer is not an empty day")
    func notAnAnswer() {
        #expect(GitHubFetcher.decodePullRequests(Data(#"{"data":null}"#.utf8), observedAt: Self.observedAt) == nil)
        #expect(GitHubFetcher.decodePullRequests(Data("gh: oops".utf8), observedAt: Self.observedAt) == nil)
        #expect(GitHubFetcher.decodeCommits(Data(#"{"message":"Bad"}"#.utf8), observedAt: Self.observedAt) == nil)
    }

    // MARK: Commits

    @Test("Commit search dates carry a fraction and an offset")
    func commits() throws {
        let commits = try #require(GitHubFetcher.decodeCommits(Data(Fixtures.commits.utf8),
                                                               observedAt: Self.observedAt))
        #expect(commits == [
            LandedCommit(observedAt: Self.observedAt, repoId: 627885104, repo: "kedrzu/nzyme",
                         sha: "1715be6980f2ea84934bf9b3116af54139601e24",
                         committedAt: Date.local(2026, 10, 13, 7, 56, 36), additions: nil, deletions: nil),
            LandedCommit(observedAt: Self.observedAt, repoId: 1219249215, repo: "healedcare/healed",
                         sha: "2e41ade4845cd135539809abd0495c4a4a94d995",
                         committedAt: Date.local(2026, 10, 13, 9, 43, 4), additions: nil, deletions: nil),
        ])
    }

    @Test("More than a page: the first 100, never more")
    func firstHundred() {
        let item = #"{"sha":"S","repository":{"id":1,"full_name":"o/r"},"commit":{"committer":{"date":"2026-10-13T07:56:36.000+02:00"}}}"#
        let items = (0..<150).map { item.replacingOccurrences(of: "\"S\"", with: "\"sha\($0)\"") }
        let json = #"{"total_count":150,"incomplete_results":false,"items":["# + items.joined(separator: ",") + "]}"
        #expect(GitHubFetcher.decodeCommits(Data(json.utf8), observedAt: Self.observedAt)?.count == 100)
    }

    // MARK: Sizes

    private static func commit(_ sha: String, _ repo: String) -> LandedCommit {
        LandedCommit(observedAt: observedAt, repoId: 1, repo: repo, sha: sha,
                     committedAt: observedAt, additions: nil, deletions: nil)
    }

    @Test("Sizes come back by alias; a commit GitHub cannot find has none")
    func sizes() {
        let batch = [Self.commit("1715be6980f2ea84934bf9b3116af54139601e24", "kedrzu/nzyme"),
                     Self.commit("2e41ade4845cd135539809abd0495c4a4a94d995", "healedcare/healed"),
                     Self.commit("0000000000000000000000000000000000000000", "kedrzu/nzyme")]
        let sizes = GitHubFetcher.decodeSizes(Data(Fixtures.sizes.utf8), batch: batch)
        #expect(sizes == ["1715be6980f2ea84934bf9b3116af54139601e24": CommitSize(additions: 201, deletions: 41),
                          "2e41ade4845cd135539809abd0495c4a4a94d995": CommitSize(additions: 1, deletions: 1)])
    }

    @Test("A size query that partly failed still answers for the rest")
    func partialSizes() async {
        let cli = FakeGitHubCLI(.success(GitHubCLIOutput(exitCode: 1, stdout: Fixtures.partialSizes,
                                                         stderr: "gh: Could not resolve to a Repository")))
        let fetcher = GitHubFetcher(cli: cli, timeZone: Self.warsaw)
        let sizes = await fetcher.sizes(of: [Self.commit("aaa", "kedrzu/gone"),
                                             Self.commit("1715be6980f2ea84934bf9b3116af54139601e24", "kedrzu/nzyme")])
        #expect(sizes == ["1715be6980f2ea84934bf9b3116af54139601e24": CommitSize(additions: 201, deletions: 41)])
    }

    @Test("Sizes are asked for 50 commits at a time, by repository and oid")
    func sizeBatches() async {
        let cli = FakeGitHubCLI(Self.ok(#"{"data":{}}"#))
        let fetcher = GitHubFetcher(cli: cli, timeZone: Self.warsaw)
        _ = await fetcher.sizes(of: (0..<120).map { Self.commit("sha\($0)", "kedrzu/nzyme") })

        let queries = cli.receivedArguments.map { $0.last ?? "" }
        #expect(queries.count == 3)
        #expect(queries.map { $0.components(separatedBy: "object(oid:").count - 1 } == [50, 50, 20])
        #expect(queries[0].contains(#"c0: repository(owner: "kedrzu", name: "nzyme") { object(oid: "sha0")"#))
        #expect(!queries.joined().contains("nodes(ids"))
    }

    // MARK: Queries

    @Test("Boundaries are written with the local offset")
    func timestamps() {
        let fetcher = GitHubFetcher(cli: FakeGitHubCLI(Self.ok("")), timeZone: Self.warsaw)
        let start = Date.local(2026, 10, 13, 4, 0)
        let end = Date.local(2026, 10, 14, 4, 0)
        #expect(fetcher.timestamp(start) == "2026-10-13T04:00:00+02:00")
        #expect(fetcher.pullRequestQualifier(.since(start)) == "updated:>=2026-10-13T04:00:00+02:00")
        #expect(fetcher.pullRequestQualifier(.day(start: start, end: end))
                == "created:2026-10-13T04:00:00+02:00..2026-10-14T04:00:00+02:00")
        #expect(fetcher.commitQualifier(.since(start)) == "committer-date:>=2026-10-13T04:00:00+02:00")
        #expect(GitHubFetcher.commitSearchPath(qualifier: fetcher.commitQualifier(.since(start)))
                == "search/commits?q=author:@me+committer-date:>=2026-10-13T04:00:00%2B02:00&per_page=100")
    }

    @Test("A failed run is reported in Settings' terms")
    func failures() async {
        let search = GitHubSearch.since(Self.observedAt)
        let cases: [(GitHubCLIOutcome, GitHubCLIStatus)] = [
            (.failure(.notInstalled), .notInstalled),
            (.success(GitHubCLIOutput(exitCode: 4, stdout: "", stderr: "To get started with GitHub CLI, please run:  gh auth login")),
             .notLoggedIn),
            (.success(GitHubCLIOutput(exitCode: 1, stdout: "", stderr: "gh: API rate limit exceeded for user ID 2473784.\n")),
             .failed("gh: API rate limit exceeded for user ID 2473784.")),
            (.failure(.timedOut), .failed("gh timed out")),
            (Self.ok("<html>"), .failed("unexpected response from GitHub")),
        ]
        for (outcome, status) in cases {
            let fetcher = GitHubFetcher(cli: FakeGitHubCLI(outcome), timeZone: Self.warsaw)
            #expect(await fetcher.pullRequests(search, observedAt: Self.observedAt) == .failure(GitHubFetchError(status: status)))
            #expect(await fetcher.landedCommits(search, observedAt: Self.observedAt) == .failure(GitHubFetchError(status: status)))
        }
    }
}

/// Recorded with `gh api graphql` / `gh api search/commits` on 2026-10-13.
enum Fixtures {

    /// `is:pr author:@me updated:>=2026-10-13T04:00:00+02:00`, three of twelve nodes.
    static let pollPullRequests = #"""
    {"data":{"viewer":{"login":"kedrzu","databaseId":2473784},"prs":{"nodes":[
    {"number":493,"state":"OPEN","createdAt":"2026-10-13T09:33:47Z","mergedAt":null,"closedAt":null,
     "baseRefName":"feature/hld-574-implement-tracking-consent-and-consent-records-for-the--s4",
     "headRefName":"feature/hld-574-implement-tracking-consent-and-consent-records-for-the--s5",
     "headRefOid":"60df500e12007a92947a327ecd005831973b0fc7","additions":6545,"deletions":74,
     "commits":{"totalCount":13},
     "repository":{"databaseId":1219249215,"nameWithOwner":"healedcare/healed","defaultBranchRef":{"name":"main"}},
     "timelineItems":{"nodes":[]}},
    {"number":218,"state":"OPEN","createdAt":"2026-10-13T11:09:50Z","mergedAt":null,"closedAt":null,
     "baseRefName":"main","headRefName":"feat/consumer-bump-app-credentials",
     "headRefOid":"33f49b27265f941a5901e45e48bf41ddf22362cb","additions":88,"deletions":11,
     "commits":{"totalCount":1},
     "repository":{"databaseId":627885104,"nameWithOwner":"kedrzu/nzyme","defaultBranchRef":{"name":"main"}},
     "timelineItems":{"nodes":[]}},
    {"number":488,"state":"MERGED","createdAt":"2026-10-12T18:53:31Z","mergedAt":"2026-10-13T07:43:04Z",
     "closedAt":"2026-10-13T07:43:04Z","baseRefName":"main",
     "headRefName":"feature/hld-610-fix-task-merge-fails-on-github-did-not-return-a-merge-id-for",
     "headRefOid":"25af8e5737d33552ab2bce00d66f959e1646ff83","additions":1,"deletions":1,
     "commits":{"totalCount":4},
     "repository":{"databaseId":1219249215,"nameWithOwner":"healedcare/healed","defaultBranchRef":{"name":"main"}},
     "timelineItems":{"nodes":[]}}
    ]}}}
    """#

    /// `is:pr author:@me created:2026-10-02T04:00:00+02:00..2026-10-03T04:00:00+02:00`, three of eight.
    static let backfillPullRequests = #"""
    {"data":{"viewer":{"login":"kedrzu","databaseId":2473784},"prs":{"nodes":[
    {"number":422,"state":"MERGED","createdAt":"2026-10-02T17:02:05Z","mergedAt":"2026-10-08T11:39:28Z",
     "closedAt":"2026-10-08T11:39:28Z","baseRefName":"main",
     "headRefName":"feature/hld-566-make-the-landing-and-legal-pages-meet-wcag-21-aa-color",
     "headRefOid":"651918a1289707d2a3114ac945a97d1bdd566b56","additions":220,"deletions":231,
     "commits":{"totalCount":7},
     "repository":{"databaseId":1219249215,"nameWithOwner":"healedcare/healed","defaultBranchRef":{"name":"main"}},
     "timelineItems":{"nodes":[]}},
    {"number":417,"state":"MERGED","createdAt":"2026-10-02T08:05:53Z","mergedAt":"2026-10-02T17:33:02Z",
     "closedAt":"2026-10-02T17:33:02Z","baseRefName":"main",
     "headRefName":"feature/hld-561-move-landing-page-to-main-repo-and-aws--s3",
     "headRefOid":"12e978607f451a16c1b876bad6a8d8c3f394f13a","additions":8603,"deletions":4286,
     "commits":{"totalCount":16},
     "repository":{"databaseId":1219249215,"nameWithOwner":"healedcare/healed","defaultBranchRef":{"name":"main"}},
     "timelineItems":{"nodes":[{"previousRefName":"feature/hld-561-move-landing-page-to-main-repo-and-aws--s2",
                                "currentRefName":"feature/hld-561-move-landing-page-to-main-repo-and-aws"}]}},
    {"number":415,"state":"CLOSED","createdAt":"2026-10-02T08:05:35Z","mergedAt":null,
     "closedAt":"2026-10-02T12:34:46Z","baseRefName":"feature/hld-561-move-landing-page-to-main-repo-and-aws",
     "headRefName":"feature/hld-561-move-landing-page-to-main-repo-and-aws--s2",
     "headRefOid":"f02551fd78ac27f504bf9144316e06bec86aec20","additions":106,"deletions":34,
     "commits":{"totalCount":2},
     "repository":{"databaseId":1219249215,"nameWithOwner":"healedcare/healed","defaultBranchRef":{"name":"main"}},
     "timelineItems":{"nodes":[]}}
    ]}}}
    """#

    /// `search/commits?q=author:@me+committer-date:>=2026-10-13T04:00:00%2B02:00`.
    static let commits = #"""
    {"total_count":2,"incomplete_results":false,"items":[
    {"url":"https://api.github.com/repos/kedrzu/nzyme/commits/1715be6980f2ea84934bf9b3116af54139601e24",
     "sha":"1715be6980f2ea84934bf9b3116af54139601e24",
     "node_id":"MDY6Q29tbWl0NjI3ODg1MTA0OjE3MTViZTY5ODBmMmVhODQ5MzRiZjliMzExNmFmNTQxMzk2MDFlMjQ=",
     "commit":{"author":{"date":"2026-10-13T07:56:36.000+02:00"},
               "committer":{"date":"2026-10-13T07:56:36.000+02:00","name":"GitHub"},"comment_count":0},
     "repository":{"id":627885104,"node_id":"R_kgDOJWzEMA","name":"nzyme","full_name":"kedrzu/nzyme","private":false},
     "score":1.0},
    {"url":"https://api.github.com/repos/healedcare/healed/commits/2e41ade4845cd135539809abd0495c4a4a94d995",
     "sha":"2e41ade4845cd135539809abd0495c4a4a94d995",
     "node_id":"MDY6Q29tbWl0MTIxOTI0OTIxNToyZTQxYWRlNDg0NWNkMTM1NTM5ODA5YWJkMDQ5NWM0YTRhOTRkOTk1",
     "commit":{"author":{"date":"2026-10-13T09:43:04.000+02:00"},
               "committer":{"date":"2026-10-13T09:43:04.000+02:00","name":"GitHub"},"comment_count":0},
     "repository":{"id":1219249215,"node_id":"R_kgDOSKxEPw","name":"healed","full_name":"healedcare/healed","private":true},
     "score":1.0}
    ]}
    """#

    /// Three aliased lookups; the last oid does not exist.
    static let sizes = #"""
    {"data":{"c0":{"object":{"additions":201,"deletions":41}},"c1":{"object":{"additions":1,"deletions":1}},"c2":{"object":null}}}
    """#

    /// A repository that cannot be resolved beside one that can; `gh` exits 1.
    static let partialSizes = #"""
    {"data":{"c0":null,"c1":{"object":{"additions":201,"deletions":41}}},"errors":[{"type":"NOT_FOUND","path":["c0"],"locations":[{"line":1,"column":3}],"message":"Could not resolve to a Repository with the name 'kedrzu/nope-not-a-repo-xyz'."}]}
    """#
}
