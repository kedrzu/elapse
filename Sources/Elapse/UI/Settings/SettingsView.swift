import AppKit
import SwiftUI

/// Everything the window shows: three cards in one scrolling column.
///
/// Not a `Form`. The grouped form style is macOS's own voice, and this app has
/// one of its own — dark, amber, JetBrains Mono on anything that counts — which
/// the user meets first in a pill floating over their editor and then, until
/// now, nowhere else.
struct SettingsView: View {

    let settings: Settings
    var onChange: () -> Void
    var onResetPosition: () -> Void

    @State private var launchAtLogin = LoginItem.isEnabled
    @State private var needsApproval = LoginItem.needsApproval
    @State private var loginItemError: String?

    /// Read, not merely consulted: `HUDPalette`'s accessibility branch is a
    /// function of the workspace, and SwiftUI re-evaluates on values changing.
    /// Touching this here is what makes the whole tree depend on it.
    @State private var display = DisplayAccessibility.shared

    var body: some View {
        let _ = display.increasedContrast

        ScrollView {
            VStack(spacing: SettingsMetrics.cardSpacing) {
                SettingsHeader()
                    .padding(.bottom, 4)
                timing
                appearance
                general
            }
            .padding(SettingsMetrics.pagePadding)
        }
        .scrollBounceBehavior(.basedOnSize)
        .background(SettingsPalette.background)
        .frame(width: SettingsMetrics.windowWidth)
        // The window outlives every closing of it, so a login item switched off
        // in System Settings meanwhile would otherwise leave this switch lying
        // for the rest of the session.
        .onReceive(NotificationCenter.default.publisher(for: NSWindow.didBecomeKeyNotification)) { _ in
            launchAtLogin = LoginItem.isEnabled
            needsApproval = LoginItem.needsApproval
        }
    }

    // MARK: Sections

    private var timing: some View {
        SettingsCard(icon: "hourglass", title: SettingsStrings.Section.timing) {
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
        SettingsCard(icon: "eye", title: SettingsStrings.Section.appearance) {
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

    private var general: some View {
        SettingsCard(icon: "sliders-horizontal", title: SettingsStrings.Section.general) {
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
