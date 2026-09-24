import AppKit
import SwiftUI

/// A section: a Lucide mark, one upper-case word, and whatever goes under it.
///
/// The mark sits on a tinted tile of its own — the same construction as the
/// pill's status tile, at window scale, because there is only one way this app
/// draws an icon. Both pages use it: the settings cards stack rows under the
/// header, the history cards a calendar, a week and a list.
struct Card<Accessory: View, Content: View>: View {

    /// A Lucide name, spelled as `design.pen` spells it.
    let icon: String
    /// Already upper case.
    let title: String
    /// The header's trailing end: a total, or a pair of arrows.
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content

    var body: some View {
        VStack(spacing: 0) {
            header
            content()
        }
        .cardChrome()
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
                .lineLimit(1)
                .truncationMode(.middle)
                .accessibilityHidden(true)

            Spacer(minLength: 0)

            accessory()
        }
        .frame(minHeight: SettingsMetrics.iconTile)
        .padding(.horizontal, SettingsMetrics.headerPaddingH)
        .padding(.vertical, SettingsMetrics.headerPaddingV)
        .overlay(alignment: .bottom) { Hairline() }
    }
}

extension Card where Accessory == EmptyView {
    init(icon: String, title: String, @ViewBuilder content: @escaping () -> Content) {
        self.init(icon: icon, title: title, accessory: { EmptyView() }, content: content)
    }
}

extension View {
    /// A card's surface: one flat step of white over the window, and its edge.
    /// `design.pen` calls a box inside a box the thing that made the old widget
    /// messy, and this is as far as that goes.
    @MainActor
    func cardChrome() -> some View {
        self
            // Clipped, so a row's bottom rule ends at the rounded corner rather
            // than running out past it.
            .clipShape(.rect(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
            .background(SettingsPalette.cardFill,
                        in: .rect(cornerRadius: SettingsMetrics.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: SettingsMetrics.cardRadius, style: .continuous)
                    .strokeBorder(SettingsPalette.hairline, lineWidth: 1)
            }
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
