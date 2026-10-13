import AppKit
import Observation
import SwiftUI

/// What the GitHub card knows about `gh`: nothing while the integration is
/// off, and the answer of the last check while it is on.
///
/// The gate for "off means no `gh`" lives here rather than in the view, so
/// every path that could start a check — the switch, the page appearing, the
/// window coming back to the front, the "check again" button — goes through
/// the one `guard` that reads the setting.
///
/// Owned by the window rather than the page, so the answer outlives a trip to
/// History and back instead of flashing "checking" on every return.
@MainActor
@Observable
final class GitHubStatusModel {

    /// `nil` while there is nothing to show: switched off, or switched on and
    /// the first check not back yet.
    private(set) var status: GitHubCLIStatus?

    @ObservationIgnored private let cli: any GitHubCLI
    @ObservationIgnored private let settings: Settings
    /// One check at a time. The window becoming key and the page appearing
    /// arrive together, and two `gh` runs would answer the same question.
    @ObservationIgnored private var checking = false
    /// Bumped when the integration is switched off, so a check that was
    /// already running cannot land an answer on a card that has moved on.
    @ObservationIgnored private var generation = 0
    /// Every answer as it lands — the poller resumes on a `gh` found here.
    @ObservationIgnored var onAnswer: ((GitHubCLIStatus) -> Void)?

    init(cli: any GitHubCLI, settings: Settings) {
        self.cli = cli
        self.settings = settings
    }

    /// Asks `gh` again if the integration is on; forgets everything if not.
    /// The last answer stays up while the new one is on its way, so a window
    /// coming back to the front does not blink the note.
    func refresh() async {
        guard settings.githubEnabled else {
            generation += 1
            checking = false
            status = nil
            return
        }
        guard !checking else { return }
        checking = true
        let asked = generation
        let answer = await cli.status()
        guard asked == generation else { return }
        checking = false
        status = answer
        onAnswer?(answer)
    }

    /// The button: drops the last answer first, so a click that changes
    /// nothing still shows that it asked.
    func recheck() async {
        guard settings.githubEnabled else { return }
        status = nil
        await refresh()
    }
}

/// GITHUB: whether the day's output from GitHub is shown, and how `gh` is
/// doing.
///
/// Elapse borrows `gh`'s login and holds no token of its own (D13), so the
/// only thing to set up here is `gh` itself — the note under the switch says
/// what is missing and, where it can, offers the way to fix it.
struct GitHubCard: View {

    let settings: Settings
    let status: GitHubStatusModel
    var onChange: () -> Void

    private static let installPage = URL(string: "https://cli.github.com")!

    var body: some View {
        Card(icon: "git-pull-request", title: SettingsStrings.Section.github) {
            SettingsRow(SettingsStrings.GitHub.enabled, note: note) {
                SettingsToggle(isOn: Binding(
                    get: { settings.githubEnabled },
                    set: { enabled in
                        settings.githubEnabled = enabled
                        onChange()
                        Task { await status.refresh() }
                    }))
            }
            SettingsRow(SettingsStrings.GitHub.showLines) {
                SettingsToggle(isOn: Binding(
                    get: { settings.githubShowLines },
                    set: { settings.githubShowLines = $0; onChange() }))
            }
            .disabled(!settings.githubEnabled)
        }
        // Off, this only clears; on, it is the first check of the visit.
        .task { await status.refresh() }
    }

    private var note: SettingsNote? {
        guard settings.githubEnabled else { return nil }
        switch status.status {
        case nil:
            return SettingsNote(kind: .info, text: SettingsStrings.GitHub.checking)
        case .notInstalled:
            return SettingsNote(kind: .warning,
                                text: SettingsStrings.GitHub.notInstalled,
                                actionTitle: SettingsStrings.GitHub.howToInstall,
                                action: { NSWorkspace.shared.open(Self.installPage) })
        case .notLoggedIn:
            return SettingsNote(kind: .warning,
                                text: SettingsStrings.GitHub.notLoggedIn,
                                actionTitle: SettingsStrings.GitHub.checkAgain,
                                action: recheck)
        case .loggedIn(let login):
            return SettingsNote(kind: .info, text: SettingsStrings.GitHub.connected(as: login))
        case .failed(let message):
            return SettingsNote(kind: .error,
                                text: SettingsStrings.GitHub.failed(message),
                                actionTitle: SettingsStrings.GitHub.checkAgain,
                                action: recheck)
        }
    }

    private func recheck() {
        Task { await status.recheck() }
    }
}
