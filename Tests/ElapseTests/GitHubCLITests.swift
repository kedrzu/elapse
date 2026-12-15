import Foundation
import Synchronization
import Testing
@testable import Elapse

/// How Elapse reads the user's `gh`. Nothing here needs the real `gh`: the
/// mapping is pure, the locator takes its filesystem as a parameter, and the
/// runner is exercised on binaries every Mac has.
@Suite("GitHub CLI")
struct GitHubCLITests {

    private static func output(_ exitCode: Int32, stdout: String = "", stderr: String = "") -> GitHubCLIOutcome {
        .success(GitHubCLIOutput(exitCode: exitCode, stdout: stdout, stderr: stderr))
    }

    // MARK: - Outcome → status

    @Test("Exit 0 with a login on stdout is logged in")
    func loggedIn() {
        #expect(GitHubCLIStatus(Self.output(0, stdout: "kedrzu\n")) == .loggedIn(login: "kedrzu"))
    }

    @Test("Exit 4 is not logged in, whatever gh printed")
    func notLoggedIn() {
        let outcome = Self.output(4, stderr: "To get started with GitHub CLI, please run:  gh auth login\n")
        #expect(GitHubCLIStatus(outcome) == .notLoggedIn)
    }

    @Test("No binary is not installed")
    func notInstalled() {
        #expect(GitHubCLIStatus(.failure(.notInstalled)) == .notInstalled)
    }

    @Test("Any other exit fails with the first line of stderr, trimmed")
    func otherExitFails() {
        let outcome = Self.output(1, stderr: "\n  error connecting to api.github.com  \ncheck your internet connection\n")
        #expect(GitHubCLIStatus(outcome) == .failed("error connecting to api.github.com"))
    }

    @Test("A failure with nothing on stderr still says something")
    func silentFailure() {
        #expect(GitHubCLIStatus(Self.output(2)) == .failed("gh exited with status 2"))
        // Exit 0 without a login is not a login.
        #expect(GitHubCLIStatus(Self.output(0, stdout: " \n")) == .failed("gh exited with status 0"))
    }

    @Test("A timeout or a launch error fails")
    func runFailures() {
        #expect(GitHubCLIStatus(.failure(.timedOut)) == .failed("gh timed out"))
        #expect(GitHubCLIStatus(.failure(.launchFailed("denied"))) == .failed("denied"))
    }

    @Test("status() asks gh for the login of the authenticated user")
    func statusArguments() async {
        let gh = FakeGitHubCLI(Self.output(0, stdout: "kedrzu\n"))
        #expect(await gh.status() == .loggedIn(login: "kedrzu"))
        #expect(gh.receivedArguments == [["api", "user", "--jq", ".login"]])
    }

    // MARK: - Locating the binary

    @Test("The first executable candidate wins, without asking a shell")
    func firstCandidate() async {
        let fs = FakeFileSystem(["/usr/local/bin/gh"])
        let locator = fs.locator(shell: "/elsewhere/gh")
        #expect(await locator.locate() == "/usr/local/bin/gh")
        #expect(fs.shellLookups == 0)
    }

    @Test("A login shell is the last resort, and only an executable answer counts")
    func shellFallback() async {
        let fs = FakeFileSystem(["/Users/me/.local/bin/gh"])
        #expect(await fs.locator(shell: "/Users/me/.local/bin/gh").locate() == "/Users/me/.local/bin/gh")
        #expect(await fs.locator(shell: "/nowhere/gh").locate() == nil)
        #expect(await fs.locator(shell: nil).locate() == nil)
    }

    @Test("Shell profile noise around the path is ignored")
    func shellOutputParsing() {
        #expect(GitHubCLILocator.path(fromShellOutput: "Welcome!\n/opt/local/bin/gh\n") == "/opt/local/bin/gh")
        #expect(GitHubCLILocator.path(fromShellOutput: "gh not found\n") == nil)
        #expect(GitHubCLILocator.path(fromShellOutput: "") == nil)
    }

    @Test("The resolved path is cached while it still exists")
    func pathIsCached() async {
        let fs = FakeFileSystem(["/elsewhere/gh"])
        let cli = SystemGitHubCLI(locator: fs.locator(shell: "/elsewhere/gh"))
        #expect(await cli.executablePath() == "/elsewhere/gh")
        #expect(await cli.executablePath() == "/elsewhere/gh")
        #expect(fs.shellLookups == 1)
    }

    @Test("A cached path that disappears is looked up again")
    func vanishedPathIsResolvedAgain() async {
        let fs = FakeFileSystem(["/opt/homebrew/bin/gh"])
        let cli = SystemGitHubCLI(locator: fs.locator(shell: nil))
        #expect(await cli.executablePath() == "/opt/homebrew/bin/gh")

        fs.set(["/usr/local/bin/gh"])
        #expect(await cli.executablePath() == "/usr/local/bin/gh")
    }

    @Test("gh installed while the app runs is found on the next check")
    func installedLaterIsFound() async {
        let fs = FakeFileSystem([])
        let cli = SystemGitHubCLI(locator: fs.locator(shell: nil))
        #expect(await cli.status() == .notInstalled)

        fs.set(["/opt/homebrew/bin/gh"])
        #expect(await cli.executablePath() == "/opt/homebrew/bin/gh")
    }

    // MARK: - Running a process

    @Test("The runner reports stdout and exit code")
    func runnerStdout() async {
        let outcome = await ChildProcess.run(executable: "/bin/echo", arguments: ["kedrzu"], timeout: 10)
        #expect(outcome == Self.output(0, stdout: "kedrzu\n"))
    }

    @Test("The runner reports stderr and a non-zero exit code")
    func runnerStderr() async {
        let outcome = await ChildProcess.run(
            executable: "/bin/sh", arguments: ["-c", "echo oops >&2; exit 4"], timeout: 10)
        #expect(outcome == Self.output(4, stderr: "oops\n"))
    }

    /// Far more than a pipe buffer holds: a runner that drained the pipes only
    /// after the exit would wait on a child that waits on it.
    @Test("Output larger than a pipe buffer does not stall the child")
    func runnerLargeOutput() async {
        let outcome = await ChildProcess.run(
            executable: "/bin/sh", arguments: ["-c", "yes x | head -c 1000000"], timeout: 10)
        guard case .success(let output) = outcome else {
            Issue.record("expected output, got \(outcome)")
            return
        }
        #expect(output.exitCode == 0)
        #expect(output.stdout.utf8.count == 1_000_000)
    }

    @Test("A binary that cannot be started is a launch failure")
    func runnerLaunchFailure() async {
        let outcome = await ChildProcess.run(executable: "/nonexistent/gh", arguments: [], timeout: 10)
        guard case .failure(.launchFailed) = outcome else {
            Issue.record("expected a launch failure, got \(outcome)")
            return
        }
    }

    @Test("A hung process is terminated at the timeout and reported as failed")
    func runnerTimeout() async {
        let cli = SystemGitHubCLI(locator: GitHubCLILocator(candidates: ["/bin/sleep"],
                                                            shellLookup: { nil }),
                                  timeout: 0.3)
        let start = ContinuousClock.now
        #expect(await cli.run(arguments: ["30"]) == .failure(.timedOut))
        #expect(ContinuousClock.now - start < .seconds(5))
    }

    @Test("A run in flight leaves the main actor free")
    @MainActor
    func runnerDoesNotBlockMainActor() async {
        let start = ContinuousClock.now
        let run = Task { await ChildProcess.run(executable: "/bin/sleep", arguments: ["1"], timeout: 10) }
        let mainActorTurn = await Task { @MainActor in ContinuousClock.now }.value
        #expect(mainActorTurn - start < .milliseconds(500))
        #expect(await run.value == Self.output(0))
    }
}

/// A set of executable paths a test can change, behind a locator.
private final class FakeFileSystem: Sendable {
    private let executables: Mutex<Set<String>>
    private let lookups = Mutex(0)

    init(_ executables: Set<String>) { self.executables = Mutex(executables) }

    var shellLookups: Int { lookups.withLock { $0 } }

    func set(_ paths: Set<String>) { executables.withLock { $0 = paths } }

    func locator(shell answer: String?) -> GitHubCLILocator {
        GitHubCLILocator(
            isExecutable: { [self] path in executables.withLock { $0.contains(path) } },
            shellLookup: { [self] in
                lookups.withLock { $0 += 1 }
                return answer
            })
    }
}
