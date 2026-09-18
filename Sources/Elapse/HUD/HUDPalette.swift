import AppKit

/// What tints a row. An enum rather than an `NSColor`, so `HUDContentView.Model`
/// stays a cheap value comparison — the per-second redraw is free only because
/// that diff is — and so colour policy lives in exactly one file.
enum RowTone: Equatable, Sendable {
    case session(HUDIntensity)
    case secondary
    case onBreak(BreakKind)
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
/// because it is not a further stage of sitting — it is the opposite of one.
@MainActor
enum HUDPalette {

    /// Every hue collapses to white and the secondary row stops being dimmed: a
    /// tinted half-opacity number is precisely what this setting exists to
    /// remove, and honouring it half way is worse than not at all.
    static var increasedContrast: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldIncreaseContrast
    }

    static func text(for tone: RowTone) -> NSColor {
        guard !increasedContrast else {
            return NSColor(white: 1, alpha: tone == .secondary ? 0.92 : 1)
        }
        switch tone {
        case .session(let tier): return session(tier)
        case .secondary:         return NSColor(white: 1, alpha: 0.62)
        case .onBreak(let kind): return breakAccent(kind)
        }
    }

    private static func session(_ tier: HUDIntensity) -> NSColor {
        switch tier {
        case .hidden, .normal: return NSColor(white: 1, alpha: 0.95)
        case .elevated:        return NSColor(srgbRed: 1.00, green: 0.88, blue: 0.70, alpha: 1)
        case .insistent:       return NSColor(srgbRed: 1.00, green: 0.76, blue: 0.55, alpha: 1)
        }
    }

    /// A pause is provisional — the session is still alive and one keystroke
    /// takes it all back — so it speaks in a paler, cooler version of the same
    /// blue. By the time the break is real the colour has arrived properly, and
    /// that shift is the second thing saying so after the glyph.
    static func breakAccent(_ kind: BreakKind) -> NSColor {
        kind == .paused
            ? NSColor(srgbRed: 0.70, green: 0.80, blue: 0.87, alpha: 0.86)
            : breakAccent
    }

    static let breakAccent = NSColor(srgbRed: 0.55, green: 0.82, blue: 0.97, alpha: 1)

    /// What the glass is coloured with, if anything.
    ///
    /// Kept at or below 0.12: the pill floats over a white editor at 10:00 and a
    /// black terminal at 10:01, and a tint strong enough to read over the second
    /// is a tint that glows over the first. The first tier to arrive gets none
    /// at all — the arrival is already the event, and colouring it too would
    /// spend two signals on one moment.
    static func tint(for presentation: HUDPresentation) -> NSColor? {
        guard !increasedContrast else { return nil }
        switch presentation {
        case .hidden:
            return nil
        case .session(let tier):
            switch tier {
            case .hidden, .normal: return nil
            case .elevated:        return session(.elevated).withAlphaComponent(0.08)
            case .insistent:       return session(.insistent).withAlphaComponent(0.12)
            }
        case .onBreak(let kind):
            return kind == .paused ? breakAccent.withAlphaComponent(0.05)
                                   : breakAccent.withAlphaComponent(0.10)
        }
    }

    static var chipBackground: NSColor { NSColor(white: 1, alpha: increasedContrast ? 0.18 : 0.10) }
    static var separator: NSColor { NSColor(white: 1, alpha: increasedContrast ? 0.35 : 0.15) }

    /// The reduce-transparency capsule, which carries its own legibility because
    /// it cannot borrow any from what is behind it.
    static var plainBackground: NSColor { .windowBackgroundColor }
    static var plainBorder: NSColor { increasedContrast ? NSColor(white: 1, alpha: 0.5) : .separatorColor }
    static var plainBorderWidth: CGFloat { increasedContrast ? 1 : 0.5 }
}
