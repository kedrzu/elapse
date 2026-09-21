import AppKit
import SwiftUI

/// A section: a Lucide mark, one upper-case word, and a stack of rows.
///
/// The mark sits on a tinted tile of its own — the same construction as the
/// pill's status tile, at settings scale, because there is only one way this
/// app draws an icon.
struct SettingsCard<Content: View>: View {

    /// A Lucide name, spelled as `design.pen` spells it.
    let icon: String
    /// Already upper case. `SettingsStrings.Section` holds them.
    let title: String
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            header
            content()
        }
        .background(SettingsPalette.cardFill,
                    in: .rect(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                .strokeBorder(SettingsPalette.hairline, lineWidth: 1)
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(title)
    }

    private var header: some View {
        HStack(spacing: SettingsMetrics.headerGap) {
            LucideIcon(name: icon, tint: HUDPalette.accent(.session))
                .frame(width: SettingsMetrics.iconTile, height: SettingsMetrics.iconTile)
                .background(SettingsPalette.accentSoft,
                            in: .rect(cornerRadius: SettingsMetrics.iconTileRadius, style: .continuous))

            Text(title)
                .font(SettingsFonts.sectionTitle)
                .tracking(SettingsMetrics.sectionTracking)
                .foregroundStyle(SettingsPalette.onGlass3)

            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.headerPaddingH)
        .padding(.vertical, SettingsMetrics.headerPaddingV)
        .overlay(alignment: .bottom) { Hairline() }
        .accessibilityHidden(true)
    }
}

/// One device-pixel rule, in the pill's own barely-there white.
///
/// Every `SettingsRow` and the card header draw one along their bottom edge,
/// and nothing draws one along a top edge. The last row's rule then lands
/// exactly on the card's border and disappears into it — which is the whole
/// trick that makes "a divider between rows but not after the last one" cost
/// nothing and need no knowledge of how many rows there are.
struct Hairline: View {
    var body: some View {
        Rectangle()
            .fill(SettingsPalette.hairline)
            .frame(height: 1)
            .accessibilityHidden(true)
    }
}

/// Who this window belongs to.
///
/// The window has no visible titlebar, so without this it opened straight onto
/// a card labelled `CZAS` and said nothing at all about which app was asking.
/// The icon carries most of it — it is the same mark that sits in the menu bar
/// — and the line under the name is the one from the README, because the app
/// has exactly one sentence and this is it.
struct SettingsHeader: View {

    var body: some View {
        HStack(spacing: 14) {
            icon

            VStack(alignment: .leading, spacing: 2) {
                Text(SettingsStrings.appName)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(SettingsPalette.onGlass)

                Text(SettingsStrings.tagline)
                    .font(SettingsFonts.rowDescription)
                    .foregroundStyle(SettingsPalette.onGlass3)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)
        }
        .padding(.horizontal, SettingsMetrics.rowPaddingH)
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(SettingsStrings.appName). \(SettingsStrings.tagline)")
    }

    /// The app's own icon, at the size the asset catalogue can still draw
    /// crisply. `make settings-preview` has no bundle and so no icon — it gets
    /// a hole of the right size rather than a collapsed layout.
    private var icon: some View {
        Group {
            if let image = NSApp?.applicationIconImage {
                Image(nsImage: image).resizable()
            } else {
                Color.clear
            }
        }
        .frame(width: 44, height: 44)
        .accessibilityHidden(true)
    }
}
