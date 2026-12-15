import Observation
import SwiftUI

/// What the UPDATES card shows and what its button does.
///
/// A plain model fed by `AppEnvironment` rather than the updater itself: the
/// updater is the one type that imports Sparkle, and the preview tools compile
/// this page with bare `swiftc`.
@MainActor
@Observable
final class UpdatesModel {

    var status: UpdateStatus
    /// `CFBundleShortVersionString` in the app; whatever the preview says there.
    let version: String
    /// `false` in Debug and fast builds, where the updater never starts. The
    /// card then keeps only the version — a "Check now" that does nothing
    /// would be a lie.
    let isEnabled: Bool

    @ObservationIgnored let checkForUpdates: () -> Void
    @ObservationIgnored let installNow: () -> Void

    init(status: UpdateStatus,
         version: String,
         isEnabled: Bool,
         checkForUpdates: @escaping () -> Void,
         installNow: @escaping () -> Void) {
        self.status = status
        self.version = version
        self.isEnabled = isEnabled
        self.checkForUpdates = checkForUpdates
        self.installNow = installNow
    }

    /// The running app's marketing version.
    static var bundleVersion: String {
        Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "—"
    }
}

/// UPDATES: the running version, and what the updater is up to.
///
/// Mostly there to be read rather than used — updates download and install by
/// themselves, in a break. The button is for the one who wants it now.
struct UpdatesCard: View {

    let model: UpdatesModel

    var body: some View {
        Card(icon: "refresh-cw", title: SettingsStrings.Section.updates) {
            SettingsRow(SettingsStrings.Updates.version) {
                Text(model.version)
                    .font(SettingsFonts.mono(12))
                    .foregroundStyle(SettingsPalette.onGlass)
            }
            if model.isEnabled {
                statusRow
            }
        }
    }

    /// Not a `SettingsRow`: the status is the row's title and has no sentence
    /// under it, and the long "ready" line needs the width a fixed control
    /// column would take.
    private var statusRow: some View {
        HStack(spacing: SettingsMetrics.rowGap) {
            // Once a minute is enough for "checked 12 min ago" to stay true
            // while the page is open; the phrase never names seconds.
            TimelineView(.periodic(from: .now, by: 60)) { context in
                Text(statusText(now: context.date))
                    .font(SettingsFonts.rowTitle)
                    // Dim, not red: a failed check costs nothing — the next
                    // scheduled one tries again by itself.
                    .foregroundStyle(model.status == .failed ? SettingsPalette.onGlass3 : SettingsPalette.onGlass)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 8)

            HStack(spacing: 8) {
                if model.status == .checking {
                    Spinner()
                }
                action
            }
            .frame(height: SettingsMetrics.fieldHeight)
        }
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .padding(.vertical, SettingsMetrics.rowPaddingV)
        .overlay(alignment: .bottom) { Hairline() }
    }

    @ViewBuilder
    private var action: some View {
        if case .ready = model.status {
            Button(SettingsStrings.Updates.installNow, action: model.installNow)
                .buttonStyle(SettingsButtonStyle())
        } else {
            Button(SettingsStrings.Updates.checkNow, action: model.checkForUpdates)
                .buttonStyle(SettingsButtonStyle())
                .disabled(model.status == .checking)
        }
    }

    private func statusText(now: Date) -> String {
        switch model.status {
        case .idle(lastChecked: nil):
            SettingsStrings.Updates.upToDate
        case .idle(lastChecked: let checked?):
            SettingsStrings.Updates.upToDate(checked: Self.relative(checked, now: now))
        case .checking:
            SettingsStrings.Updates.checking
        case .ready(let version):
            SettingsStrings.Updates.ready(version)
        case .failed:
            SettingsStrings.Updates.failed
        }
    }

    /// "12 min ago", in the user's language, rounded down to whole minutes —
    /// the text refreshes once a minute, so a count of seconds would sit
    /// frozen and wrong. Under a minute it is the formatter's own "now".
    static func relative(_ date: Date, now: Date) -> String {
        let minutes = max(0, (now.timeIntervalSince(date) / 60).rounded(.down))
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        formatter.dateTimeStyle = .named
        return formatter.localizedString(fromTimeInterval: -minutes * 60)
    }
}

/// Lucide's `loader-circle`, turning — the design's spinner, in the app's one
/// icon family rather than the system's progress wheel. Under Reduce Motion it
/// holds still: the open arc alone says "in progress".
private struct Spinner: View {

    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @State private var turning = false

    var body: some View {
        LucideIcon(name: "loader-circle", tint: HUDPalette.secondaryLabel)
            .rotationEffect(.degrees(turning && !reduceMotion ? 360 : 0))
            .animation(reduceMotion ? nil : .linear(duration: 1).repeatForever(autoreverses: false),
                       value: turning)
            .onAppear { turning = true }
    }
}
