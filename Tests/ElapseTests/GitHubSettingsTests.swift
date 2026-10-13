import Foundation
import Testing
@testable import Elapse

/// The GitHub card's promise: off by default, and while off not a single `gh`
/// is run — every path that could start a check goes through
/// `GitHubStatusModel`, so a fake that records its calls is the witness.
@MainActor
@Suite("GitHub in Settings")
struct GitHubSettingsTests {

    private static let loggedIn: GitHubCLIOutcome =
        .success(GitHubCLIOutput(exitCode: 0, stdout: "kedrzu\n", stderr: ""))

    private func withSettings(_ body: (Settings) async throws -> Void) async rethrows {
        let suite = "dev.kedrzu.Elapse.tests.\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        try await body(Settings(defaults: defaults))
    }

    @Test("Both switches are off out of the box")
    func offByDefault() async {
        await withSettings { settings in
            #expect(settings.githubEnabled == false)
            #expect(settings.githubShowLines == false)
        }
    }

    @Test("While off, neither a refresh nor the button runs gh")
    func offRunsNothing() async {
        await withSettings { settings in
            let cli = FakeGitHubCLI(Self.loggedIn)
            let model = GitHubStatusModel(cli: cli, settings: settings)

            await model.refresh()
            await model.recheck()

            #expect(cli.receivedArguments.isEmpty)
            #expect(model.status == nil)
        }
    }

    @Test("Switched on, a refresh asks gh who is logged in")
    func onChecks() async {
        await withSettings { settings in
            let cli = FakeGitHubCLI(Self.loggedIn)
            let model = GitHubStatusModel(cli: cli, settings: settings)
            settings.githubEnabled = true

            await model.refresh()

            #expect(cli.receivedArguments == [["api", "user", "--jq", ".login"]])
            #expect(model.status == .loggedIn(login: "kedrzu"))
        }
    }

    @Test("Switched off again, the answer is forgotten and gh is left alone")
    func offForgets() async {
        await withSettings { settings in
            let cli = FakeGitHubCLI(Self.loggedIn)
            let model = GitHubStatusModel(cli: cli, settings: settings)
            settings.githubEnabled = true
            await model.refresh()

            settings.githubEnabled = false
            await model.refresh()
            await model.refresh()

            #expect(cli.receivedArguments.count == 1)
            #expect(model.status == nil)
        }
    }

    @Test("A check still running when the switch goes off lands nowhere")
    func lateAnswerIsDropped() async {
        await withSettings { settings in
            let holder = ModelHolder()
            let cli = InterruptingGitHubCLI(outcome: Self.loggedIn) {
                settings.githubEnabled = false
                await holder.model?.refresh()
            }
            let model = GitHubStatusModel(cli: cli, settings: settings)
            holder.model = model
            settings.githubEnabled = true

            await model.refresh()
            #expect(model.status == nil)

            // And the dropped check does not keep the next one out.
            cli.interrupt = false
            settings.githubEnabled = true
            await model.refresh()
            #expect(model.status == .loggedIn(login: "kedrzu"))
        }
    }
}

@MainActor
private final class ModelHolder {
    var model: GitHubStatusModel?
}

/// A `gh` that, while it is "running", lets the test do something on the main
/// actor — here, switch the integration off.
@MainActor
private final class InterruptingGitHubCLI: GitHubCLI {
    let outcome: GitHubCLIOutcome
    let meanwhile: @MainActor () async -> Void
    var interrupt = true

    init(outcome: GitHubCLIOutcome, meanwhile: @escaping @MainActor () async -> Void) {
        self.outcome = outcome
        self.meanwhile = meanwhile
    }

    func run(arguments: [String]) async -> GitHubCLIOutcome {
        if interrupt { await meanwhile() }
        return outcome
    }
}
