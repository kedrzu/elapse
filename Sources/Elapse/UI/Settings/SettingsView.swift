import AppKit
import SwiftUI

/// The Settings page: six cards, in two columns when the window has the room.
///
/// Not a `Form`. The grouped form style is macOS's own voice, and this app has
/// one of its own — dark, amber, JetBrains Mono on anything that counts — which
/// the user meets first in a pill floating over their editor.
///
/// CZAS on the left with the preview under it, WYGLĄD, OGÓLNE, WYKLUCZENIA and
/// GITHUB on the right.
/// The preview fills the room CZAS leaves, which is also where it earns its
/// place: the size slider finally has the thing it sizes beside it.
struct SettingsView: View {

    let settings: Settings
    let window: AppWindowModel
    let gitHub: GitHubStatusModel
    var twoColumns = true
    var onChange: () -> Void
    var onResetPosition: () -> Void

    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var needsApproval = LoginItem.needsApproval
    @State private var loginItemError: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: WindowMetrics.cardSpacing) {
                PageHeader(title: WindowStrings.settings, subtitle: WindowStrings.settingsSubtitle)

                if twoColumns {
                    HStack(alignment: .top, spacing: WindowMetrics.cardSpacing) {
                        VStack(spacing: WindowMetrics.cardSpacing) {
                            timing
                            preview
                        }
                        VStack(spacing: WindowMetrics.cardSpacing) {
                            appearance
                            general
                            exclusions
                            gitHubCard
                        }
                    }
                } else {
                    timing
                    preview
                    appearance
                    general
                    exclusions
                    gitHubCard
                }
            }
            .padding(WindowMetrics.pagePadding)
        }
        .scrollBounceBehavior(.basedOnSize)
        // The window outlives every closing of it, so a login item switched off
        // in System Settings meanwhile would otherwise leave this switch lying
        // for the rest of the session. The same goes for `gh`: the way to log it
        // in is `gh auth login` in Terminal, and coming back from there is
        // exactly this notification.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            launchAtLogin = LoginItem.isEnabled
            needsApproval = LoginItem.needsApproval
            Task { await gitHub.refresh() }
        }
    }

    // MARK: Sections

    private var timing: some View {
        Card(icon: "hourglass", title: SettingsStrings.Section.timing) {
            // Wall-clock minutes, always. `ELAPSE_FAST` divides every threshold
            // by sixty inside `Settings.thresholds`; these fields deliberately
            // do not know about it, so a fast run still reads as the real one.
            SettingsRow(SettingsStrings.showHUDAfter, controlDescribesItself: true) {
                minutes(\.showHUDAfterMinutes, SettingsStrings.showHUDAfter,
                        range: 5...180, step: 5,
                        presets: [20, 25, 30, 45, 60, 90, 120])
            }
            SettingsRow(SettingsStrings.resetAfterIdle, controlDescribesItself: true) {
                minutes(\.resetAfterIdleMinutes, SettingsStrings.resetAfterIdle,
                        range: 1...60, step: 1,
                        presets: [3, 5, 10, 15, 30])
            }
            SettingsRow(SettingsStrings.pauseAfterIdle, controlDescribesItself: true) {
                minutes(\.pauseAfterIdleMinutes, SettingsStrings.pauseAfterIdle,
                        range: 0.5...15, step: 0.5, decimals: 1,
                        presets: [0.5, 1, 2, 3, 5, 10])
            }
            SettingsRow(SettingsStrings.dayStart, controlDescribesItself: true) {
                HourField(hour: bind(\.dayStartHour),
                          label: SettingsStrings.dayStart.title,
                          hint: SettingsStrings.dayStart.description)
            }
        }
    }

    private var appearance: some View {
        Card(icon: "eye", title: SettingsStrings.Section.appearance) {
            SettingsRow(SettingsStrings.showSeconds) {
                SettingsToggle(isOn: bind(\.showSeconds))
            }
            SettingsRow(SettingsStrings.fontSize) {
                SettingsSlider(value: bind(\.fontSize), range: 12...28, step: 1,
                               unit: SettingsStrings.Unit.points)
            }
            SettingsRow(SettingsStrings.hudPosition) {
                Button(SettingsStrings.resetPositionButton, action: onResetPosition)
                    .buttonStyle(SettingsButtonStyle())
            }
        }
    }

    private var preview: some View {
        Card(icon: "scan-eye", title: SettingsStrings.Section.preview) {
            PillPreview(snapshot: window.snapshot,
                        formatter: settings.timeFormatter,
                        scale: settings.fontSize)
            Text(SettingsStrings.previewCaption)
                .font(SettingsFonts.rowDescription)
                .foregroundStyle(SettingsPalette.onGlass3)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 10, leading: 14, bottom: 12, trailing: 14))
        }
    }

    private var general: some View {
        Card(icon: "sliders-horizontal", title: SettingsStrings.Section.general) {
            SettingsRow(SettingsStrings.showMenuBarItem) {
                SettingsToggle(isOn: bind(\.showMenuBarItem))
            }
            SettingsRow(SettingsStrings.showMenuBarTime) {
                SettingsToggle(isOn: bind(\.showMenuBarTime))
            }
            .disabled(!settings.showMenuBarItem)

            SettingsRow(SettingsStrings.launchAtLogin, note: loginItemNote) {
                SettingsToggle(isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in setLaunchAtLogin(enabled) }
            }
            .disabled(!LoginItem.isInstalledInApplications)
        }
    }

    private var exclusions: some View {
        ExcludedAppsCard(settings: settings, onChange: onChange)
    }

    private var gitHubCard: some View {
        GitHubCard(settings: settings, status: gitHub, onChange: onChange)
    }

    // MARK: Wiring

    /// The one door every control in this window goes through.
    ///
    /// What it replaces was eleven hand-listed `.onChange` modifiers — a list
    /// that had to be extended by hand for every new setting, and whose failure
    /// mode when it was not was that the setting quietly did nothing until the
    /// next launch. A control that is not wired through here has no value to
    /// show, so the list cannot fall behind any more.
    ///
    /// `@MainActor` is load-bearing under complete concurrency checking:
    /// `body` is main-actor by protocol but a plain method on a `View` is not,
    /// and `Settings` is a main-actor class.
    @MainActor
    private func bind<Value>(_ keyPath: ReferenceWritableKeyPath<Settings, Value>) -> Binding<Value> {
        Binding(get: { settings[keyPath: keyPath] },
                set: { settings[keyPath: keyPath] = $0; onChange() })
    }

    private func minutes(_ keyPath: ReferenceWritableKeyPath<Settings, Double>,
                         _ row: SettingsStrings.Row,
                         range: ClosedRange<Double>,
                         step: Double,
                         decimals: Int = 0,
                         presets: [Double] = []) -> some View {
        NumberField(value: bind(keyPath),
                    range: range,
                    step: step,
                    decimals: decimals,
                    unit: SettingsStrings.Unit.minutes,
                    presets: presets,
                    label: row.title,
                    hint: row.description)
    }

    /// The login item is not a `Settings` property and nothing in
    /// `AppEnvironment` reacts to it, so it keeps its own state and its own
    /// error handling rather than going through `bind`.
    private func setLaunchAtLogin(_ enabled: Bool) {
        do {
            try LoginItem.setEnabled(enabled)
            loginItemError = nil
        } catch {
            loginItemError = error.localizedDescription
            launchAtLogin = LoginItem.isEnabled
        }
        needsApproval = LoginItem.needsApproval
    }

    private var loginItemNote: SettingsNote? {
        if let loginItemError {
            return SettingsNote(kind: .error, text: loginItemError)
        }
        if !LoginItem.isInstalledInApplications {
            return SettingsNote(kind: .warning, text: SettingsStrings.notInstalled)
        }
        if needsApproval {
            return SettingsNote(kind: .info,
                                text: SettingsStrings.needsApproval,
                                actionTitle: SettingsStrings.openLoginItems,
                                action: LoginItem.openSystemSettings)
        }
        return nil
    }
}
