import Testing
import Foundation
@testable import Elapse

@Suite("Daily output")
struct DailyOutputTests {

    private let boundary = DayBoundary(dayStartHour: 4, wallClock: FixedWallClock(.local(2026, 10, 13, 12, 0)))
    private let today = "2026-10-13"
    private let morning = Date.local(2026, 10, 13, 9, 0)

    private func pr(_ number: Int, created: Date, base: String = "main", head: String? = nil,
                    previousBase: String? = nil, repoId: Int64 = 1,
                    observed: Date? = nil) -> GitHubObservation {
        .pullRequest(PullRequestObservation(
            observedAt: observed ?? morning, repoId: repoId, repo: "kedrzu/repo\(repoId)",
            number: number, state: "OPEN", createdAt: created, mergedAt: nil, closedAt: nil,
            base: base, previousBase: previousBase, head: head ?? "pr-\(number)", headSha: "sha\(number)",
            commits: 1, additions: 10, deletions: 1, defaultBranch: "main"))
    }

    private func landed(_ sha: String, committed: Date, repoId: Int64 = 1,
                        additions: Int? = 10, deletions: Int? = 2,
                        observed: Date? = nil) -> GitHubObservation {
        .landed(LandedCommit(observedAt: observed ?? morning, repoId: repoId, repo: "kedrzu/repo\(repoId)",
                             sha: sha, committedAt: committed, additions: additions, deletions: deletions))
    }

    private func output(_ entries: [GitHubObservation], day: String? = nil,
                        excluded: Set<Int64> = []) -> DailyOutput {
        DailyOutput.byDay(entries: entries, boundary: boundary, excludedRepos: excluded)[day ?? today] ?? .zero
    }

    private func summary(_ entries: [GitHubObservation], worked: Set<String>,
                         excluded: Set<Int64> = []) -> DailyOutputSummary {
        DailyOutput.summary(entries: entries, boundary: boundary, day: today,
                            workedDays: worked, excludedRepos: excluded)
    }

    private func key(_ daysBack: Int) -> String {
        HistoryCalendar(boundary: boundary).shift(today, days: -daysBack)
    }

    /// Noon on the day `daysBack` before today — well inside its logical day.
    private func noon(_ daysBack: Int) -> Date {
        HistoryCalendar(boundary: boundary).noon(of: key(daysBack))
    }

    /// `count` distinct root PRs and landed commits on the day `daysBack` ago.
    private func day(_ daysBack: Int, landed count: Int, stacks: Int, repoId: Int64 = 1) -> [GitHubObservation] {
        let commits = (0..<count).map { landed("c\(daysBack)-\(repoId)-\($0)", committed: noon(daysBack), repoId: repoId) }
        let prs = (0..<stacks).map { pr(daysBack * 1000 + $0, created: noon(daysBack), repoId: repoId) }
        return commits + prs
    }

    // MARK: Attribution

    @Test("Overnight work seen in the morning belongs to the day it was done on")
    func overnightWork() {
        let entries = [
            pr(1, created: .local(2026, 10, 13, 1, 10)),
            pr(2, created: .local(2026, 10, 13, 5, 10)),
            landed("a", committed: .local(2026, 10, 13, 1, 10)),
            landed("b", committed: .local(2026, 10, 13, 5, 10)),
        ]
        #expect(output(entries).openedPRs == 1)
        #expect(output(entries).landed == 1)
        #expect(output(entries, day: "2026-10-12").openedPRs == 1)
        #expect(output(entries, day: "2026-10-12").landed == 1)
    }

    @Test("03:58 is still yesterday, 04:02 is today")
    func aroundTheBoundary() {
        let entries = [
            pr(1, created: .local(2026, 10, 13, 3, 58)),
            pr(2, created: .local(2026, 10, 13, 4, 2)),
            landed("a", committed: .local(2026, 10, 13, 3, 58)),
            landed("b", committed: .local(2026, 10, 13, 4, 2)),
            landed("c", committed: .local(2026, 10, 13, 4, 3)),
        ]
        let yesterday = output(entries, day: "2026-10-12")
        #expect(yesterday.openedPRs == 1 && yesterday.landed == 1)
        #expect(output(entries).openedPRs == 1)
        #expect(output(entries).landed == 2)
    }

    @Test("Nights when daylight saving changes split the same way")
    func daylightSaving() {
        // Warsaw springs forward on 2026-03-29 and falls back on 2026-10-25.
        let entries = [
            landed("a", committed: .local(2026, 3, 29, 1, 30)),
            landed("b", committed: .local(2026, 3, 29, 5, 30)),
            landed("c", committed: .local(2026, 10, 25, 1, 30)),
            landed("d", committed: .local(2026, 10, 25, 5, 30)),
        ]
        for day in ["2026-03-28", "2026-03-29", "2026-10-24", "2026-10-25"] {
            #expect(output(entries, day: day).landed == 1)
        }
    }

    // MARK: Idempotency

    @Test("A commit seen several times counts once, with the size from whichever look had it")
    func sameShaOnce() {
        let committed = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            landed("a", committed: committed, additions: nil, deletions: nil),
            landed("a", committed: committed, additions: 30, deletions: 4, observed: .local(2026, 10, 13, 9, 5)),
            landed("a", committed: committed, additions: nil, deletions: nil, observed: .local(2026, 10, 13, 9, 10)),
            landed("a", committed: committed, repoId: 2, additions: 30, deletions: 4), // a fork
            landed("b", committed: committed, additions: nil, deletions: nil),
        ]
        let out = output(entries)
        #expect(out.landed == 2)
        #expect(out.landedAdded == 30 && out.landedDeleted == 4)
        #expect(out.landedWithoutSize == 1)
    }

    @Test("A pull request counts once per repository and number, as last seen")
    func samePROnce() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(1, created: created),
            // First seen stacked on #1, later moved onto main by hand: its own stack now.
            pr(2, created: created, base: "pr-1", observed: .local(2026, 10, 13, 9, 0)),
            pr(2, created: created, base: "main", observed: .local(2026, 10, 13, 11, 0)),
            pr(2, created: created, base: "pr-1", observed: .local(2026, 10, 13, 10, 0)),
            // The same number in another repository is another PR.
            pr(1, created: created, repoId: 2),
        ]
        #expect(output(entries) == DailyOutput(landed: 0, landedAdded: 0, landedDeleted: 0,
                                               landedWithoutSize: 0, openedPRs: 3, stacks: 3))
    }

    @Test("Of two looks at the same instant, the later entry wins")
    func observationTie() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(1, created: created),
            pr(2, created: created, base: "main"),
            pr(2, created: created, base: "pr-1"),
        ]
        #expect(output(entries).stacks == 1)
    }

    // MARK: Stacks

    @Test("A root on main and four PRs chained on it are one stack of five")
    func chainOfFive() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(472, created: created),
            pr(480, created: created, base: "pr-472"),
            pr(482, created: created, base: "pr-480"),
            pr(483, created: created, base: "pr-482"),
            pr(484, created: created, base: "pr-483"),
        ]
        #expect(output(entries).openedPRs == 5)
        #expect(output(entries).stacks == 1)
    }

    @Test("A PR GitHub moved onto main after the one below merged stays in the stack")
    func retargeted() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(1, created: created),
            pr(2, created: created, base: "pr-1"),
            pr(3, created: created, base: "main", previousBase: "pr-2"),
        ]
        #expect(output(entries).stacks == 1)
    }

    @Test("A previous base is ignored while the PR is not on the default branch")
    func previousBaseOnlyOnDefault() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(1, created: created),
            pr(2, created: created, base: "release", previousBase: "pr-1"),
        ]
        #expect(output(entries).stacks == 2)
    }

    @Test("A PR stacked on a root opened yesterday makes one stack opened today")
    func rootFromYesterday() {
        let entries = [
            pr(1, created: .local(2026, 10, 12, 15, 0)),
            pr(2, created: .local(2026, 10, 13, 10, 0), base: "pr-1"),
            pr(3, created: .local(2026, 10, 13, 11, 0), base: "pr-2"),
        ]
        #expect(output(entries).openedPRs == 2)
        #expect(output(entries).stacks == 1)
        #expect(output(entries, day: "2026-10-12").stacks == 1)
    }

    @Test("Two PRs on the same unknown branch are one stack; another repository is another")
    func unknownBranch() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(1, created: created, base: "spike"),
            pr(2, created: created, base: "spike"),
            pr(3, created: created, base: "spike", repoId: 2),
        ]
        #expect(output(entries).stacks == 2)
    }

    @Test("Branches pointing at each other end in one stack, not a hang")
    func cycle() {
        let created = Date.local(2026, 10, 13, 10, 0)
        let entries = [
            pr(1, created: created, base: "b", head: "a"),
            pr(2, created: created, base: "a", head: "b"),
            pr(3, created: created, base: "c", head: "c"),
        ]
        #expect(output(entries).stacks == 2)
    }

    // MARK: Exclusions

    @Test("An excluded repository counts neither today nor on any norm day")
    func excludedEverywhere() {
        let entries = day(0, landed: 3, stacks: 2, repoId: 1) + day(0, landed: 50, stacks: 5, repoId: 9)
            + day(1, landed: 4, stacks: 4, repoId: 1) + day(1, landed: 100, stacks: 9, repoId: 9)
        let result = summary(entries, worked: [key(1)], excluded: [9])
        #expect(result.today.landed == 3)
        #expect(result.today.openedPRs == 2 && result.today.stacks == 2)
        #expect(result.landedNorm == 4)
        #expect(result.stacksNorm == 4)

        let unfiltered = summary(entries, worked: [key(1)])
        #expect(unfiltered.today.landed == 53)
        #expect(unfiltered.landedNorm == 104)
    }

    // MARK: Norm

    @Test("The norm is the median of the last 14 worked days, today left out")
    func lastFourteenWorkedDays() {
        // The user's last ten weekdays, most recent first.
        let landed = [25, 6, 8, 22, 35, 4, 2, 0, 3, 13]
        let stacks = [13, 7, 4, 15, 27, 7, 2, 0, 1, 13]
        var entries = day(0, landed: 99, stacks: 99)
        var worked: Set<String> = [today]
        for index in 0..<10 {
            let daysBack = index + 1
            entries += day(daysBack, landed: landed[index], stacks: stacks[index])
            worked.insert(key(daysBack))
        }
        // Six more worked days with nothing, then older days beyond the window.
        for daysBack in 11...16 { worked.insert(key(daysBack)) }
        for daysBack in 17...20 {
            entries += day(daysBack, landed: 50, stacks: 50)
            worked.insert(key(daysBack))
        }
        let result = summary(entries, worked: worked)
        // The 14 most recent worked days are days 1–14: ten real ones and four empty.
        // Sorted, the middle pair is 3 and 4.
        #expect(result.landedNorm == 3.5)
        #expect(result.today.landed == 99)

        let tenDays = summary(entries, worked: Set((1...10).map(key)))
        #expect(tenDays.landedNorm == 7)
        #expect(tenDays.stacksNorm == 7)
    }

    @Test("Days without enough work don't drag the norm down")
    func skipsUnworkedDays() {
        var entries: [GitHubObservation] = []
        for daysBack in 1...6 {
            entries += day(daysBack, landed: daysBack.isMultiple(of: 2) ? 10 : 0, stacks: 0)
        }
        let worked = Set([2, 4, 6].map(key))
        #expect(summary(entries, worked: worked).landedNorm == 10)
        #expect(summary(entries, worked: Set((1...6).map(key))).landedNorm == 5)
    }

    @Test("An even number of worked days takes the mean of the middle two")
    func evenMedian() {
        let entries = day(1, landed: 1, stacks: 2) + day(2, landed: 2, stacks: 2)
            + day(3, landed: 5, stacks: 3) + day(4, landed: 9, stacks: 3)
        let result = summary(entries, worked: Set((1...4).map(key)))
        #expect(result.landedNorm == 3.5)
        #expect(result.stacksNorm == 2.5)
    }

    @Test("No worked days or a median of zero gives no norm")
    func noNorm() {
        let entries = day(0, landed: 2, stacks: 1) + day(1, landed: 0, stacks: 3)
            + day(2, landed: 0, stacks: 0) + day(3, landed: 4, stacks: 0)
        let zeroMedian = summary(entries, worked: Set((1...3).map(key)))
        #expect(zeroMedian.landedNorm == nil)
        #expect(zeroMedian.stacksNorm == nil)
        #expect(zeroMedian.today.landed == 2)

        let none = summary(entries, worked: [today])
        #expect(none.landedNorm == nil && none.stacksNorm == nil)
    }
}
