import AppKit
import SwiftUI

/// The only window Elapse has, and one most users should never need to open.
@MainActor
final class SettingsWindowController: NSWindowController {

    private let settings: Settings
    var onSettingsChanged: (() -> Void)?
    var onResetPosition: (() -> Void)?
    /// Called when the window goes on screen and again when it closes.
    ///
    /// The pill peeks for as long as this window is open. Half these controls
    /// describe it — size, the daily column, the material, where it sits — and a
    /// pill that is invisible for the first forty-five minutes of every session
    /// cannot be configured by looking at it.
    var onVisibilityChanged: ((Bool) -> Void)?

    init(settings: Settings) {
        self.settings = settings
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 440, height: 520),
                              styleMask: [.titled, .closable],
                              backing: .buffered,
                              defer: false)
        window.title = "Elapse Settings"
        window.isReleasedWhenClosed = false
        window.center()
        super.init(window: window)
        window.delegate = self

        let view = SettingsView(settings: settings,
                                onChange: { [weak self] in self?.onSettingsChanged?() },
                                onResetPosition: { [weak self] in self?.onResetPosition?() })
        window.contentView = NSHostingView(rootView: view)
    }

    required init?(coder: NSCoder) { fatalError("not used") }

    func present() {
        // An accessory app cannot bring a window forward by ordering it front
        // alone — nothing would give it focus. Activating for the duration of
        // the settings window is the least surprising behaviour.
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
        window?.orderFrontRegardless()
        // Announced every time, including on an already-open window. The peek
        // holds a set rather than a count, so saying it twice costs nothing.
        onVisibilityChanged?(true)
    }
}

extension SettingsWindowController: NSWindowDelegate {

    /// The window is kept alive between openings (`isReleasedWhenClosed` is
    /// false and the environment holds the controller), so this fires once per
    /// close and pairs with every `present()`.
    func windowWillClose(_ notification: Notification) {
        onVisibilityChanged?(false)
    }
}

private struct SettingsView: View {

    @Bindable var settings: Settings
    var onChange: () -> Void
    var onResetPosition: () -> Void

    @State private var loginItemError: String?
    @State private var launchAtLogin = LoginItem.isEnabled

    var body: some View {
        Form {
            Section("Timing") {
                minutesRow("Show reminder after", value: $settings.showHUDAfterMinutes,
                           range: 5...180, step: 5)
                minutesRow("Pause counting after idle", value: $settings.pauseAfterIdleMinutes,
                           range: 0.5...15, step: 0.5)
                minutesRow("Reset session after idle", value: $settings.resetAfterIdleMinutes,
                           range: 1...60, step: 1)
                Picker("Day starts at", selection: $settings.dayStartHour) {
                    ForEach(0..<12) { hour in
                        Text(String(format: "%02d:00", hour)).tag(hour)
                    }
                }
                .help("The daily total rolls over at this hour. 4am, so a session that runs past midnight is not zeroed mid-work.")
            }

            Section("Appearance") {
                Toggle("Show seconds", isOn: $settings.showSeconds)
                    .help("The session and break counters read as clocks — 52:13, then 1:22:05. Off drops to whole minutes.")
                Toggle("Show today's total", isOn: $settings.showTodayTotal)
                Toggle("Show break timer", isOn: $settings.showBreakTimer)
                    .help("Counts your break while you are away. It appears once the session counter freezes, so a long spell of reading brings it up too.")
                Slider(value: $settings.fontSize, in: 12...28, step: 1) {
                    Text("Text size")
                } minimumValueLabel: {
                    Text("12").font(.caption)
                } maximumValueLabel: {
                    Text("28").font(.caption)
                }
                .help("The size of the session counter. Everything else in the HUD \u{2014} the status tile, the labels, the daily total \u{2014} is a ratio of it.")
                Toggle("Reduce effects", isOn: $settings.reduceEffects)
                    .help("Replaces the glass with a plain capsule. Also the lower-power option.")
                Button("Reset HUD position", action: onResetPosition)
            }

            Section("General") {
                Toggle("Show menu bar item", isOn: $settings.showMenuBarItem)
                    .help("A handle for reaching these settings, and the session counter.")
                Toggle("Show time in menu bar", isOn: $settings.showMenuBarTime)
                    .disabled(!settings.showMenuBarItem)
                    .help("Minutes only, never seconds: the menu bar is the one strip of screen the eye keeps returning to. Clicking the icon raises the HUD, which carries both numbers.")
                Toggle("Launch at login", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, enabled in
                        do {
                            try LoginItem.setEnabled(enabled)
                            loginItemError = nil
                        } catch {
                            loginItemError = error.localizedDescription
                            launchAtLogin = LoginItem.isEnabled
                        }
                    }
                    .disabled(!LoginItem.isInstalledInApplications)

                if !LoginItem.isInstalledInApplications {
                    Text("Move Elapse to /Applications first — `make install`.")
                        .font(.caption).foregroundStyle(.secondary)
                }
                if LoginItem.needsApproval {
                    HStack {
                        Text("Login item needs approval.")
                            .font(.caption).foregroundStyle(.secondary)
                        Button("Open Login Items", action: LoginItem.openSystemSettings)
                            .buttonStyle(.link)
                    }
                }
                if let loginItemError {
                    Text(loginItemError).font(.caption).foregroundStyle(.red)
                }
            }
        }
        .formStyle(.grouped)
        .frame(width: 440)
        .onChange(of: settings.showHUDAfterMinutes) { _, _ in onChange() }
        .onChange(of: settings.pauseAfterIdleMinutes) { _, _ in onChange() }
        .onChange(of: settings.resetAfterIdleMinutes) { _, _ in onChange() }
        .onChange(of: settings.dayStartHour) { _, _ in onChange() }
        .onChange(of: settings.reduceEffects) { _, _ in onChange() }
        .onChange(of: settings.showMenuBarItem) { _, _ in onChange() }
        .onChange(of: settings.showMenuBarTime) { _, _ in onChange() }
        .onChange(of: settings.fontSize) { _, _ in onChange() }
        .onChange(of: settings.showSeconds) { _, _ in onChange() }
        .onChange(of: settings.showTodayTotal) { _, _ in onChange() }
        .onChange(of: settings.showBreakTimer) { _, _ in onChange() }
    }

    private func minutesRow(_ title: String, value: Binding<Double>,
                            range: ClosedRange<Double>, step: Double) -> some View {
        HStack {
            Text(title)
            Spacer()
            Stepper(value: value, in: range, step: step) {
                Text(format(value.wrappedValue))
                    .monospacedDigit()
                    .frame(minWidth: 62, alignment: .trailing)
            }
        }
    }

    private func format(_ minutes: Double) -> String {
        minutes < 1 ? "\(Int(minutes * 60)) s"
                    : (minutes == minutes.rounded() ? "\(Int(minutes)) min"
                                                    : String(format: "%.1f min", minutes))
    }
}
