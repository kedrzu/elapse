import AppKit
import Observation
import SwiftUI

/// What the GitHub card knows about `gh`: nothing while the integration is
/// off, and the answer of the last check while it is on. Also what the card
/// lists of the repositories the GitHub log has seen.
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
    /// Most recently seen first. Read on every look, not observed: names
    /// change rarely, and the add menu is built at the click.
    @ObservationIgnored private let seenRepositories: @MainActor () -> [SeenRepository]
    /// One check at a time. The window becoming key and the page appearing
    /// arrive together, and two `gh` runs would answer the same question.
    @ObservationIgnored private var checking = false
    /// Bumped when the integration is switched off, so a check that was
    /// already running cannot land an answer on a card that has moved on.
    @ObservationIgnored private var generation = 0
    /// Every answer as it lands — the poller resumes on a `gh` found here.
    @ObservationIgnored var onAnswer: ((GitHubCLIStatus) -> Void)?

    init(cli: any GitHubCLI, settings: Settings,
         repositories: @escaping @MainActor () -> [SeenRepository]) {
        self.cli = cli
        self.settings = settings
        self.seenRepositories = repositories
    }

    /// The excluded list, each under the name the log last saw its id by — a
    /// renamed or transferred repository is the same one — or the name it was
    /// added with, once the log has forgotten it.
    func excludedRepos() -> [ExcludedRepo] {
        let names = Dictionary(seenRepositories().map { ($0.id, $0.name) }, uniquingKeysWith: { first, _ in first })
        return settings.githubExcludedRepos.map { ExcludedRepo(id: $0.id, name: names[$0.id] ?? $0.name) }
    }

    /// What the add menu offers: the repositories the log has seen, most
    /// recently seen first, minus those already excluded.
    func exclusionCandidates() -> [ExcludedRepo] {
        let taken = Set(settings.githubExcludedRepos.map(\.id))
        return seenRepositories()
            .filter { !taken.contains($0.id) }
            .map { ExcludedRepo(id: $0.id, name: $0.name) }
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

/// GITHUB: whether the day's output from GitHub is shown, how `gh` is doing,
/// and which repositories do not count.
///
/// Elapse borrows `gh`'s login and holds no token of its own (D13), so the
/// only thing to set up here is `gh` itself — the note under the switch says
/// what is missing and, where it can, offers the way to fix it.
struct GitHubCard: View {

    let settings: Settings
    let status: GitHubStatusModel
    var onChange: () -> Void

    /// The view the add menu drops from — see `ExcludedAppsCard`.
    @State private var anchor = MenuAnchor.Holder()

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

            if settings.githubEnabled {
                excludedRepos
            }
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

    // MARK: Excluded repositories

    @ViewBuilder
    private var excludedRepos: some View {
        VStack(alignment: .leading, spacing: SettingsMetrics.descriptionGap) {
            Text(SettingsStrings.GitHub.Excluded.title)
                .font(SettingsFonts.rowTitle)
                .foregroundStyle(SettingsPalette.onGlass)
            Text(SettingsStrings.GitHub.Excluded.caption)
                .font(SettingsFonts.rowDescription)
                .foregroundStyle(SettingsPalette.onGlass3)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .padding(.vertical, SettingsMetrics.rowPaddingV)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .combine)

        let excluded = status.excludedRepos()
        if excluded.isEmpty {
            ListEmptyLine(text: SettingsStrings.GitHub.Excluded.empty)
        } else {
            ForEach(excluded, id: \.id) { repo in
                row(repo)
            }
        }

        HStack {
            Button(action: showAddMenu) {
                HStack(spacing: 5) {
                    Text(SettingsStrings.GitHub.Excluded.add)
                    LucideIcon(name: "chevron-down", side: 11, tint: HUDPalette.secondaryLabel)
                }
            }
            .buttonStyle(SettingsButtonStyle())
            .background(MenuAnchor(holder: anchor))
            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .padding(.vertical, 10)
    }

    private func row(_ repo: ExcludedRepo) -> some View {
        HStack(spacing: 10) {
            Text(repo.name)
                .font(SettingsFonts.rowTitle)
                .foregroundStyle(SettingsPalette.onGlass)
                .lineLimit(1)
                .truncationMode(.middle)
            Spacer(minLength: 8)
            Button(SettingsStrings.GitHub.Excluded.remove) { include(repo) }
                .buttonStyle(SettingsButtonStyle())
                .accessibilityLabel("\(SettingsStrings.GitHub.Excluded.remove) \(repo.name)")
        }
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .padding(.vertical, 8)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityElement(children: .contain)
    }

    private func showAddMenu() {
        let menu = NSMenu()
        let actions = MenuActions()
        let candidates = status.exclusionCandidates()
        for repo in candidates {
            menu.addItem(actions.item(repo.name, image: nil) { exclude(repo) })
        }
        if candidates.isEmpty {
            // No action, so the menu shows it disabled.
            menu.addItem(NSMenuItem(title: SettingsStrings.GitHub.Excluded.none, action: nil, keyEquivalent: ""))
        }
        anchor.popUp(menu, actions: actions)
    }

    private func exclude(_ repo: ExcludedRepo) {
        guard !settings.githubExcludedRepos.contains(where: { $0.id == repo.id }) else { return }
        settings.githubExcludedRepos.append(repo)
        onChange()
    }

    private func include(_ repo: ExcludedRepo) {
        settings.githubExcludedRepos.removeAll { $0.id == repo.id }
        onChange()
    }
}
