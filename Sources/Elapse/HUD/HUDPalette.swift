import AppKit

/// What colour the pill is speaking in. An enum rather than an `NSColor`, so
/// `HUDContentView.Model` stays a cheap value comparison — the per-second redraw
/// is free only because that diff is — and so colour policy lives in exactly one
/// file.
enum HUDAccent: Equatable, Sendable {
    /// Sitting, under the first threshold worth mentioning.
    case calm
    /// Past an hour.
    case elevated
    /// Past seventy-five minutes.
    case insistent
    /// Idle long enough to stop the counter, not long enough to be a break.
    case paused
    /// A real break.
    case rest

    init(_ presentation: HUDPresentation) {
        switch presentation {
        case .hidden:
            self = .calm
        case .session(let tier):
            switch tier {
            case .hidden, .normal: self = .calm
            case .elevated:        self = .elevated
            case .insistent:       self = .insistent
            }
        case .onBreak(let kind):
            self = kind == .paused ? .paused : .rest
        }
    }
}

/// Every colour the pill can draw, in one place.
///
/// Absolute sRGB rather than semantic colours. The panel is pinned to
/// `.darkAqua`, so system colours would in fact resolve correctly here — but
/// `systemOrange` is a *warning* colour, chosen by someone else for someone
/// else's purpose, and this ramp has to stay calm at seventy-five minutes.
/// Designing it means owning it.
///
/// The ramp is a shift in temperature, never towards red: white, then warm
/// cream, then amber. A break steps out of that ramp entirely into a cool blue,
/// because it is not a further stage of sitting — it is the opposite of one. A
/// pause is not a fourth hue but a draining of saturation out of the same
/// construction: grey, dimmer, still obviously the same object.
///
/// The accent lands on three things and nothing else — the status tile, the
/// glyph inside it, and the number it belongs to. The glass itself stays the
/// same neutral dark in every state. Colouring the largest surface on screen
/// was the old policy, and over a white editor it turned the whole pill into a
/// muddy grey smear instead of raising its voice.
@MainActor
enum HUDPalette {

    /// Every hue collapses to white and the context columns stop being dimmed: a
    /// tinted half-opacity number is precisely what this setting exists to
    /// remove, and honouring it half way is worse than not at all.
    static var increasedContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    /// The colour of the state: the tile's glyph and the number it explains.
    static func accent(_ accent: HUDAccent) -> NSColor {
        guard !increasedContrast else { return NSColor(white: 1, alpha: 1) }
        switch accent {
        case .calm:      return NSColor(srgbRed: 1.00, green: 1.00, blue: 1.00, alpha: 1)
        case .elevated:  return NSColor(srgbRed: 0.949, green: 0.761, blue: 0.459, alpha: 1)
        case .insistent: return NSColor(srgbRed: 1.00, green: 0.541, blue: 0.333, alpha: 1)
        case .paused:    return NSColor(srgbRed: 0.604, green: 0.604, blue: 0.627, alpha: 1)
        case .rest:      return NSColor(srgbRed: 0.357, green: 0.784, blue: 0.980, alpha: 1)
        }
    }

    /// The tile behind the glyph. The one place the state gets a *surface* and
    /// not just a stroke of colour, which is why it reads from the corner of the
    /// eye without the number having to shout.
    ///
    /// The alpha climbs with the tier — 0.10, 0.12, 0.14 — which is far too
    /// small a step to notice on its own and exactly right underneath a hue that
    /// is itself getting warmer.
    static func tileBackground(_ accent: HUDAccent) -> NSColor {
        guard !increasedContrast else { return NSColor(white: 1, alpha: 0.22) }
        switch accent {
        case .calm:      return self.accent(.calm).withAlphaComponent(0.10)
        case .elevated:  return self.accent(.elevated).withAlphaComponent(0.12)
        case .insistent: return self.accent(.insistent).withAlphaComponent(0.14)
        case .paused:    return self.accent(.paused).withAlphaComponent(0.10)
        case .rest:      return self.accent(.rest).withAlphaComponent(0.12)
        }
    }

    /// The word over the main number, in the state's own colour but stepped
    /// back: it names the number, it does not compete with it.
    static func primaryLabel(_ accent: HUDAccent) -> NSColor {
        self.accent(accent).withAlphaComponent(increasedContrast ? 1 : 0.70)
    }

    /// The context columns stay neutral in every state. Two levels of type,
    /// two levels of brightness, and the eye knows which number is the live one
    /// before it has read any of them.
    static var secondaryLabel: NSColor {
        NSColor(white: 1, alpha: increasedContrast ? 0.85 : 0.35)
    }

    static var secondaryValue: NSColor {
        NSColor(white: 1, alpha: increasedContrast ? 1 : 0.72)
    }

    /// The hairline between columns. Barely there on purpose — it is a comma,
    /// not a wall.
    static var rule: NSColor {
        NSColor(white: 1, alpha: increasedContrast ? 0.30 : 0.08)
    }

    /// The pill's own edge. The glass has no defined boundary of its own over a
    /// light backdrop, and without this the panel dissolves into a white editor.
    static var panelStroke: NSColor {
        NSColor(white: 1, alpha: increasedContrast ? 0.45 : 0.12)
    }

    /// The reduce-transparency panel, which carries its own legibility because
    /// it cannot borrow any from what is behind it. A fixed dark grey rather
    /// than `.windowBackgroundColor`: the HUD's own dark glass is the design,
    /// and a system colour would make it a different object on a different Mac.
    static var plainBackground: NSColor {
        NSColor(srgbRed: 0.110, green: 0.110, blue: 0.118, alpha: 1)
    }

}
