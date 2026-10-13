import Foundation
import Synchronization

// The GitHub integration borrows the login of the user's own `gh` CLI, so
// Elapse never holds a token of its own. Everything here runs `gh` as a child
// process and hands back what it said; nothing blocks the caller's thread.

/// What one run of `gh` printed, and how it ended.
struct GitHubCLIOutput: Sendable, Equatable {
    var exitCode: Int32
    var stdout: String
    var stderr: String
}

/// Why a run produced no `GitHubCLIOutput` at all.
enum GitHubCLIFailure: Error, Sendable, Equatable {
    /// No `gh` binary could be found.
    case notInstalled
    /// The process did not finish in time and was terminated.
    case timedOut
    /// The binary was found but could not be started.
    case launchFailed(String)
}

typealias GitHubCLIOutcome = Result<GitHubCLIOutput, GitHubCLIFailure>

/// Whether `gh` is there and logged in, as Settings shows it.
enum GitHubCLIStatus: Sendable, Equatable {
    case notInstalled
    case notLoggedIn
    case loggedIn(login: String)
    case failed(String)

    /// Reads the outcome of `gh api user --jq .login`.
    init(_ outcome: GitHubCLIOutcome) {
        switch outcome {
        case .failure(.notInstalled):
            self = .notInstalled
        case .failure(.timedOut):
            self = .failed("gh timed out")
        case .failure(.launchFailed(let message)):
            self = .failed(message)
        // `gh help exit-codes`: a command that needs authentication exits with 4.
        case .success(let output) where output.exitCode == 4:
            self = .notLoggedIn
        case .success(let output):
            let login = Self.firstLine(output.stdout)
            if output.exitCode == 0, !login.isEmpty {
                self = .loggedIn(login: login)
            } else {
                let message = Self.firstLine(output.stderr)
                self = .failed(message.isEmpty ? "gh exited with status \(output.exitCode)" : message)
            }
        }
    }

    private static func firstLine(_ text: String) -> String {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        let line = trimmed.prefix { !$0.isNewline }
        return line.trimmingCharacters(in: .whitespaces)
    }
}

/// Runs `gh`. A seam, so tests and previews can answer without a real binary.
protocol GitHubCLI: Sendable {
    /// Runs `gh` with `arguments`, e.g. `["api", "graphql", "-f", "query=…"]`.
    func run(arguments: [String]) async -> GitHubCLIOutcome
}

extension GitHubCLI {
    func status() async -> GitHubCLIStatus {
        GitHubCLIStatus(await run(arguments: ["api", "user", "--jq", ".login"]))
    }
}

/// Finds the `gh` binary. An app started from Finder or as a login item has no
/// shell `PATH`, so the usual install locations are probed directly and a login
/// shell is asked only as a last resort.
struct GitHubCLILocator: Sendable {
    var candidates: [String] = ["/opt/homebrew/bin/gh", "/usr/local/bin/gh"]
    var isExecutable: @Sendable (String) -> Bool = { FileManager.default.isExecutableFile(atPath: $0) }
    var shellLookup: @Sendable () async -> String? = Self.loginShellLookup

    func locate() async -> String? {
        if let path = candidates.first(where: isExecutable) { return path }
        guard let path = await shellLookup(), isExecutable(path) else { return nil }
        return path
    }

    /// The path a login shell resolves `gh` to. Profiles may print their own
    /// output, so only the last line that is an absolute path counts.
    static func path(fromShellOutput output: String) -> String? {
        output.split(whereSeparator: \.isNewline)
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .last { $0.hasPrefix("/") }
    }

    @Sendable static func loginShellLookup() async -> String? {
        let outcome = await ChildProcess.run(
            executable: "/bin/zsh", arguments: ["-lc", "command -v gh"], timeout: 10)
        guard case .success(let output) = outcome, output.exitCode == 0 else { return nil }
        return path(fromShellOutput: output.stdout)
    }
}

/// The real `gh`. The resolved path is cached; it is looked up again when the
/// cached binary disappears, and every time while none has been found, so
/// installing `gh` while Elapse runs is picked up on the next check.
actor SystemGitHubCLI: GitHubCLI {
    private let locator: GitHubCLILocator
    private let timeout: TimeInterval
    private var resolvedPath: String?

    init(locator: GitHubCLILocator = GitHubCLILocator(), timeout: TimeInterval = 20) {
        self.locator = locator
        self.timeout = timeout
    }

    func executablePath() async -> String? {
        if let path = resolvedPath, locator.isExecutable(path) { return path }
        resolvedPath = await locator.locate()
        return resolvedPath
    }

    func run(arguments: [String]) async -> GitHubCLIOutcome {
        guard let path = await executablePath() else { return .failure(.notInstalled) }
        return await ChildProcess.run(executable: path, arguments: arguments, timeout: timeout)
    }
}

/// One child process, awaited without blocking any thread the caller cares
/// about: the pipes are drained on background queues while it runs — so a
/// large output cannot fill a pipe buffer and stall it — and the caller is
/// resumed once both pipes are closed and the process has exited, or at the
/// timeout, whichever comes first.
enum ChildProcess {
    static func run(executable: String, arguments: [String], timeout: TimeInterval) async -> GitHubCLIOutcome {
        await withCheckedContinuation { continuation in
            let process = Process()
            process.executableURL = URL(fileURLWithPath: executable)
            process.arguments = arguments
            // The app's own environment, HOME included: `gh` finds its login there.
            process.standardInput = FileHandle.nullDevice
            let stdout = Pipe()
            let stderr = Pipe()
            process.standardOutput = stdout
            process.standardError = stderr

            let pending = PendingRun(continuation)
            process.terminationHandler = { pending.exited($0.terminationStatus) }
            do {
                try process.run()
            } catch {
                pending.finish(.failure(.launchFailed(error.localizedDescription)))
                return
            }

            let out = stdout.fileHandleForReading
            let err = stderr.fileHandleForReading
            DispatchQueue.global().async { pending.read(stdout: out.readDataToEndOfFile()) }
            DispatchQueue.global().async { pending.read(stderr: err.readDataToEndOfFile()) }

            let pid = process.processIdentifier
            DispatchQueue.global().asyncAfter(deadline: .now() + timeout) {
                guard pending.timeOut() else { return }
                kill(pid, SIGTERM)
                // Two seconds to exit after SIGTERM before SIGKILL.
                DispatchQueue.global().asyncAfter(deadline: .now() + 2) {
                    if !pending.hasExited { kill(pid, SIGKILL) }
                }
            }
        }
    }
}

/// The parts of a run that arrive on different queues, joined under a lock.
/// Resumes the caller exactly once.
private final class PendingRun: Sendable {
    private struct State {
        var continuation: CheckedContinuation<GitHubCLIOutcome, Never>?
        var stdout: Data?
        var stderr: Data?
        var exitCode: Int32?
    }

    private let state: Mutex<State>

    init(_ continuation: CheckedContinuation<GitHubCLIOutcome, Never>) {
        state = Mutex(State(continuation: continuation))
    }

    var hasExited: Bool { state.withLock { $0.exitCode != nil } }

    func read(stdout data: Data) { update { $0.stdout = data } }
    func read(stderr data: Data) { update { $0.stderr = data } }
    func exited(_ code: Int32) { update { $0.exitCode = code } }

    func finish(_ outcome: GitHubCLIOutcome) {
        state.withLock { $0.continuation.take() }?.resume(returning: outcome)
    }

    /// Ends the run as timed out. False if it had already finished.
    func timeOut() -> Bool {
        guard let continuation = state.withLock({ $0.continuation.take() }) else { return false }
        continuation.resume(returning: .failure(.timedOut))
        return true
    }

    private func update(_ change: (inout State) -> Void) {
        let ready: (CheckedContinuation<GitHubCLIOutcome, Never>, GitHubCLIOutput)? = state.withLock { state in
            change(&state)
            guard let out = state.stdout, let err = state.stderr, let code = state.exitCode,
                  let continuation = state.continuation.take() else { return nil }
            let output = GitHubCLIOutput(exitCode: code,
                                         stdout: String(decoding: out, as: UTF8.self),
                                         stderr: String(decoding: err, as: UTF8.self))
            return (continuation, output)
        }
        if let (continuation, output) = ready { continuation.resume(returning: .success(output)) }
    }
}
