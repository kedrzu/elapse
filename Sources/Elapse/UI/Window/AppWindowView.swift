import AppKit
import Observation
import SwiftUI

/// The two places in the window. Raw values are what `Settings.windowTab`
/// stores, so they are not free to change.
enum WindowTab: String, CaseIterable, Sendable {
    case history
    case settings
}

/// What the window shows that is not a setting and not history: which page is
/// up, and the engine's latest reading for the sidebar and the pill preview.
@MainActor
@Observable
final class AppWindowModel {

    var tab: WindowTab {
        didSet { if tab != oldValue { onTabChanged?(tab) } }
    }
    var snapshot = EngineSnapshot()
    var formatter = TimeFormatter()

    @ObservationIgnored var onTabChanged: ((WindowTab) -> Void)?

    init(tab: WindowTab = .history) {
        self.tab = tab
    }
}

/// Everything inside the window: the sidebar and the page it points at.
///
/// Its own layout rather than `NavigationSplitView`. The system sidebar brings
/// its own material, selection colour and collapse button, and all three are
/// macOS's voice — this window is the pill's surface at a larger size, and the
/// sidebar is a darker step of the same dark grey, not a vibrancy panel.
struct AppWindowView: View {

    let model: AppWindowModel
    let history: HistoryModel
    let settings: Settings
    let gitHub: GitHubStatusModel
    var onSettingsChanged: () -> Void
    var onResetPosition: () -> Void

    /// Read, not merely consulted: `HUDPalette`'s accessibility branch is a
    /// function of the workspace, and SwiftUI re-evaluates on values changing.
    /// Touching this here is what makes the whole tree depend on it.
    @State private var display = DisplayAccessibility.shared

    var body: some View {
        let _ = display.increasedContrast

        GeometryReader { geometry in
            let sidebarWidth = WindowMetrics.sidebarWidth(forWindow: geometry.size.width)
            let twoColumns = geometry.size.width - sidebarWidth >= WindowMetrics.twoColumnsFrom

            HStack(spacing: 0) {
                Sidebar(model: model)
                    .frame(width: sidebarWidth)

                Group {
                    switch model.tab {
                    case .history:
                        HistoryView(model: history, twoColumns: twoColumns)
                    case .settings:
                        SettingsView(settings: settings,
                                     window: model,
                                     gitHub: gitHub,
                                     twoColumns: twoColumns,
                                     onChange: onSettingsChanged,
                                     onResetPosition: onResetPosition)
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .background(SettingsPalette.background)
        // The titlebar is transparent and the content runs under it; the
        // sidebar keeps the traffic lights' strip clear by itself.
        .ignoresSafeArea()
    }
}

/// The app's name, the two places, and — at the bottom — the same two numbers
/// the pill carries, so the window answers "how long have I been at this"
/// without the pill having to. Under them, the way out.
struct Sidebar: View {

    let model: AppWindowModel

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Color.clear.frame(height: WindowMetrics.titlebarHeight)
            brand
            nav
            Spacer(minLength: 0)
            today
            quit
        }
        .frame(maxHeight: .infinity)
        .background(WindowPalette.sidebar)
        .overlay(alignment: .trailing) {
            Rectangle().fill(SettingsPalette.hairline).frame(width: 1)
        }
    }

    private var brand: some View {
        HStack(spacing: 10) {
            Group {
                if let image = NSApp?.applicationIconImage {
                    Image(nsImage: image).resizable()
                } else {
                    // `make settings-preview` has no bundle and so no icon — it
                    // gets a hole of the right size rather than a collapsed row.
                    Color.clear
                }
            }
            .frame(width: 30, height: 30)
            .accessibilityHidden(true)

            Text(SettingsStrings.appName)
                .font(.system(size: 15, weight: .semibold))
                .foregroundStyle(SettingsPalette.onGlass)
        }
        .padding(EdgeInsets(top: 26, leading: 18, bottom: 18, trailing: 18))
    }

    private var nav: some View {
        VStack(spacing: 2) {
            NavItem(icon: "calendar-days", title: WindowStrings.history,
                    selected: model.tab == .history) { model.tab = .history }
            NavItem(icon: "settings-2", title: WindowStrings.settings,
                    selected: model.tab == .settings) { model.tab = .settings }
        }
        .padding(.horizontal, 10)
    }

    /// The pill's two columns, in the pill's colours: the live counter on the
    /// left in its state's accent, the day's total on the right.
    private var today: some View {
        let snapshot = model.snapshot
        let (label, value, accent) = liveReading(snapshot)

        return HStack(alignment: .bottom) {
            VStack(alignment: .leading, spacing: 5) {
                CaptionLabel(text: label, color: Color(nsColor: HUDPalette.primaryLabel(accent)))
                Text(value)
                    .font(SettingsFonts.mono(15))
                    .foregroundStyle(Color(nsColor: HUDPalette.accent(accent)))
                    .monospacedDigit()
            }
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 5) {
                CaptionLabel(text: HUDStrings.today)
                Text(model.formatter.today(snapshot.todayActiveSeconds) ?? "0m")
                    .font(SettingsFonts.mono(11, weight: .regular))
                    .foregroundStyle(SettingsPalette.onGlass2)
            }
        }
        .padding(EdgeInsets(top: 14, leading: 18, bottom: 18, trailing: 18))
        .overlay(alignment: .top) { Hairline() }
        .accessibilityElement(children: .combine)
    }

    /// Quit, where it can be found. The menu bar item's left click now opens
    /// this window rather than the menu, so Quit is a right click away there —
    /// and a right click is not something everyone thinks to try. Drawn as an
    /// unselected sidebar row: the quietest control this window already has.
    /// `terminate` is the ⌘Q path, so the clean stop marker goes down as usual.
    private var quit: some View {
        NavItem(icon: "power", title: WindowStrings.quit, selected: false) {
            NSApp.terminate(nil)
        }
        .padding(EdgeInsets(top: 8, leading: 10, bottom: 10, trailing: 10))
        .overlay(alignment: .top) { Hairline() }
    }

    private func liveReading(_ snapshot: EngineSnapshot) -> (String, String, HUDAccent) {
        switch snapshot.presentation {
        case .onBreak(let kind):
            let value = model.formatter.breakElapsed(snapshot.breakSeconds)
            return kind == .paused ? (HUDStrings.paused, value, HUDAccent(.onBreak(kind)))
                                   : (HUDStrings.restBreak, value, HUDAccent(.onBreak(kind)))
        case .hidden, .session:
            return (HUDStrings.work, model.formatter.session(snapshot.continuousWorkSeconds),
                    HUDAccent(.session))
        }
    }
}

/// One place in the sidebar. A real `Button`, so it keeps keyboard access and
/// VoiceOver for free.
private struct NavItem: View {
    let icon: String
    let title: String
    let selected: Bool
    let action: () -> Void

    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            HStack(spacing: 9) {
                LucideIcon(name: icon, side: WindowMetrics.navIcon,
                           tint: selected ? HUDPalette.accent(.session) : HUDPalette.secondaryValue)
                Text(title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(selected ? SettingsPalette.onGlass : SettingsPalette.onGlass2)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 10)
            .frame(height: WindowMetrics.navRowHeight)
            .background(selected ? WindowPalette.navSelected : hovering ? WindowPalette.navHover : .clear,
                        in: .rect(cornerRadius: WindowMetrics.navRadius, style: .continuous))
            .contentShape(.rect(cornerRadius: WindowMetrics.navRadius, style: .continuous))
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
