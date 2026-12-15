import AppKit
import SwiftUI

/// The window's own measurements: the frame, the sidebar and the page around
/// the cards. The cards and rows inside keep `SettingsMetrics`.
enum WindowMetrics {
    static let defaultSize = NSSize(width: 1120, height: 804)
    static let minimumSize = NSSize(width: 820, height: 640)

    /// Narrower below `narrowWindow`, so the content keeps the points it needs.
    static let sidebarWidth: CGFloat = 220
    static let sidebarNarrowWidth: CGFloat = 200
    static let narrowWindow: CGFloat = 960

    /// The width of everything right of the sidebar from which both pages lay
    /// their cards out in two columns. Below it, one column and a scroll —
    /// the size of the window changes the layout, never the scale.
    static let twoColumnsFrom: CGFloat = 860

    /// Where the traffic lights sit. The window has no visible titlebar, so the
    /// sidebar keeps this strip clear for them.
    static let titlebarHeight: CGFloat = 30

    static let pagePadding = EdgeInsets(top: 22, leading: 28, bottom: 28, trailing: 28)
    static let cardSpacing: CGFloat = 16

    static let navRowHeight: CGFloat = 30
    static let navRadius: CGFloat = 7
    static let navIcon: CGFloat = 15

    static func sidebarWidth(forWindow width: CGFloat) -> CGFloat {
        width < narrowWindow ? sidebarNarrowWidth : sidebarWidth
    }
}

@MainActor
enum WindowPalette {
    /// A step darker than the window, so the page reads as the thing in front.
    static var sidebar: Color {
        Color(nsColor: NSColor(srgbRed: 0.086, green: 0.086, blue: 0.094, alpha: 1))
    }
    static var navSelected: Color { Color(white: 1, opacity: SettingsPalette.increasedContrast ? 0.16 : 0.08) }
    static var navHover: Color { Color(white: 1, opacity: 0.04) }
    /// The pale rules between the numbers of a day, `#FFFFFF14`.
    static var rule: Color { Color(nsColor: HUDPalette.rule) }
    static var rest: Color { Color(nsColor: HUDPalette.accent(.rest)) }
}

/// The small upper-case caption over a number — `WORK`, `SESSIONS`, `TODAY`. The
/// same face and tracking as the pill's own labels, at window size.
struct CaptionLabel: View {
    let text: String
    var color: Color = SettingsPalette.onGlass3

    var body: some View {
        Text(text)
            .font(SettingsFonts.label(8.5))
            .tracking(0.8)
            .foregroundStyle(color)
            .lineLimit(1)
            .fixedSize()
    }
}

/// The top of a page: a title, the line under it, and the page's own controls
/// on the right.
struct PageHeader<Accessory: View>: View {
    let title: String
    let subtitle: String
    @ViewBuilder var accessory: () -> Accessory

    var body: some View {
        HStack(alignment: .bottom, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(title)
                    .font(.system(size: 22, weight: .semibold))
                    .foregroundStyle(SettingsPalette.onGlass)
                    .accessibilityAddTraits(.isHeader)
                Text(subtitle)
                    .font(.system(size: 12))
                    .foregroundStyle(SettingsPalette.onGlass3)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            accessory()
        }
        .padding(.bottom, 4)
    }
}

extension PageHeader where Accessory == EmptyView {
    init(title: String, subtitle: String) {
        self.init(title: title, subtitle: subtitle, accessory: { EmptyView() })
    }
}

/// A 24 × 24 button with one Lucide glyph in it — the arrows in the page
/// header and the calendar. The shape is `SettingsButtonStyle`'s, so it
/// behaves as every other button in the window does.
struct IconButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            LucideIcon(name: icon, tint: HUDPalette.secondaryValue)
        }
        .buttonStyle(SettingsButtonStyle(horizontalPadding: (SettingsMetrics.fieldHeight - SettingsMetrics.iconSide) / 2))
        .accessibilityLabel(label)
    }
}
