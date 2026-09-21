import AppKit
import SwiftUI

/// The pill's colour policy, in SwiftUI's currency.
///
/// Every value routes through `HUDPalette` rather than re-declaring hex. The
/// window and the panel are the same object in two sizes, and the
/// `increasedContrast` branch — which `HUDPalette` already owns for every one
/// of these — has to exist in exactly one file or the two surfaces will drift
/// the first time either is touched.
@MainActor
enum SettingsPalette {

    /// Read through `DisplayAccessibility` in views, not directly: this is a
    /// function, and SwiftUI does not re-evaluate `body` because a function
    /// started returning something else.
    static var increasedContrast: Bool { HUDPalette.increasedContrast }

    /// The window itself. The same fixed dark grey the reduce-transparency pill
    /// wears, so the two really are one material and not two dark greys.
    static var background: Color { Color(nsColor: HUDPalette.plainBackground) }

    /// A section card: a hair lighter than the window, never a second material.
    /// `design.pen` calls a box inside a box the thing that made the old widget
    /// messy, and one flat step of white is as far as that goes.
    static var cardFill: Color { Color(white: 1, opacity: increasedContrast ? 0.10 : 0.04) }

    /// The card's edge and the rule between rows — `$hairline`, via the pill's
    /// own `panelStroke`.
    static var hairline: Color { Color(nsColor: HUDPalette.panelStroke) }

    static var onGlass: Color { .white }
    /// `$on-glass-2` — 0.72, the pill's secondary numbers.
    static var onGlass2: Color { Color(nsColor: HUDPalette.secondaryValue) }
    /// `$on-glass-3` — 0.35, the pill's context labels. Where descriptions live.
    static var onGlass3: Color { Color(nsColor: HUDPalette.secondaryLabel) }

    /// `$elevated`. Collapses to white under Increase Contrast, because
    /// `HUDPalette.accent` does — section marks, focus rings and switch tints
    /// all whiten together, which is the point.
    static var accent: Color { Color(nsColor: HUDPalette.accent(.session)) }
    static var accentSoft: Color { Color(nsColor: HUDPalette.tileBackground(.session)) }

    static var controlFill: Color { Color(white: 1, opacity: increasedContrast ? 0.12 : 0.05) }
    static var controlStroke: Color { Color(white: 1, opacity: increasedContrast ? 0.45 : 0.10) }

    /// The focus ring this window draws itself. `.plain` text fields have none,
    /// and a number you can only reach with the mouse is not an improvement on
    /// a stepper.
    static var focusStroke: Color { accent.opacity(increasedContrast ? 1 : 0.65) }

    /// The one colour in this window that is not in the pill's palette, because
    /// the pill never has to report a failure.
    static var danger: Color {
        Color(nsColor: increasedContrast
            ? NSColor(srgbRed: 1, green: 0.72, blue: 0.70, alpha: 1)
            : NSColor(srgbRed: 0.980, green: 0.451, blue: 0.420, alpha: 1))
    }
}

/// The two faces, borrowed from the pill. `Font(_: NSFont)` is the whole bridge.
///
/// Registration has already happened — `AppEnvironment.init` calls
/// `HUDFonts.registerBundled()` long before this window is built — and
/// `HUDFonts.value` falls back to SF Mono regardless, so a missing resource
/// costs a typeface rather than the window.
@MainActor
enum SettingsFonts {

    /// JetBrains Mono. Only Regular and Medium are bundled, so never ask for
    /// bold: the fallback is silent and would pass review unnoticed.
    static func mono(_ size: CGFloat, weight: NSFont.Weight = .medium) -> Font {
        Font(HUDFonts.value(size: size, weight: weight))
    }

    /// The system face, semibold — what words look like on this platform, as
    /// `HUDFonts.label` puts it.
    static func label(_ size: CGFloat) -> Font { Font(HUDFonts.label(size: size)) }

    static var sectionTitle: Font { label(9) }
    static var rowTitle: Font { .system(size: 13, weight: .medium) }
    static var rowDescription: Font { .system(size: 11) }
    static var note: Font { .system(size: 11) }
    static var buttonLabel: Font { .system(size: 12, weight: .medium) }
}

/// Every measurement in one struct, in the spirit of `HUDContentView.Metrics`
/// — except this window does not scale with a setting, so these are constants
/// rather than ratios off one.
enum SettingsMetrics {
    static let windowWidth: CGFloat = 520
    static let windowHeight: CGFloat = 720

    static let pagePadding: CGFloat = 20
    static let cardSpacing: CGFloat = 14
    static let cardRadius: CGFloat = 12

    static let headerPaddingH: CGFloat = 14
    static let headerPaddingV: CGFloat = 9
    static let headerGap: CGFloat = 9
    static let iconTile: CGFloat = 22
    static let iconTileRadius: CGFloat = 7
    static let iconSide: CGFloat = 13
    static let sectionTracking: CGFloat = 0.9

    static let rowPaddingH: CGFloat = 14
    static let rowPaddingV: CGFloat = 12
    static let rowGap: CGFloat = 16
    static let descriptionGap: CGFloat = 3
    /// The right-hand column, so every control in the window lines up on one
    /// edge however wide its own guts are.
    static let controlColumn: CGFloat = 156

    static let fieldWidth: CGFloat = 104
    static let fieldHeight: CGFloat = 24
    static let fieldRadius: CGFloat = 6
}

/// Lucide glyphs, baked for SwiftUI.
///
/// `HUDIcons.vector` hands back a *shared, cached* `NSImage` that the pill
/// draws from directly — tinting it in place would reach into the HUD's own
/// rendering. This bakes a copy instead, by the same recipe as
/// `HUDContentView.symbol`: the drawing handler is re-run per context, so the
/// source stays vector all the way to the rasteriser.
@MainActor
enum SettingsIcons {

    private struct Key: Hashable {
        let name: String
        let side: CGFloat
        let color: NSColor
    }

    private static var cache: [Key: NSImage] = [:]

    static func image(_ name: String, side: CGFloat, color: NSColor) -> NSImage? {
        let key = Key(name: name, side: side, color: color)
        if let hit = cache[key] { return hit }
        guard let vector = HUDIcons.vector(name) else { return nil }

        let box = NSSize(width: side, height: side)
        let tinted = NSImage(size: box, flipped: false) { rect in
            vector.draw(in: rect)
            color.set()
            rect.fill(using: .sourceAtop)
            return true
        }
        tinted.isTemplate = false
        cache[key] = tinted
        return tinted
    }
}

/// One Lucide glyph. A missing SVG leaves a hole of the right size rather than
/// collapsing the layout around it.
struct LucideIcon: View {

    let name: String
    var side: CGFloat = SettingsMetrics.iconSide
    var tint: NSColor

    var body: some View {
        Group {
            if let image = SettingsIcons.image(name, side: side, color: tint) {
                Image(nsImage: image)
            } else {
                Color.clear
            }
        }
        .frame(width: side, height: side)
        .accessibilityHidden(true)
    }
}
