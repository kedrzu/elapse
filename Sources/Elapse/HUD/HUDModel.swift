import AppKit

/// Turns a snapshot into the rows the pill draws.
///
/// Split out of `HUDController` so that what the pill *says* has no opinions
/// about windows, fades or hover — and so `make hud-preview` renders the real
/// composition rather than a copy of it. A copy is exactly the drift the
/// menu-bar preview was written to avoid, and this composition has more moving
/// parts than that glyph ever did.
@MainActor
struct HUDModel {

    /// What every metric scales from — `Settings.fontSize`.
    var scale: CGFloat
    var showsTodayTotal: Bool

    /// `nil` when there is nothing to draw, which the caller reads as "leave
    /// whatever is on screen alone while it fades".
    func build(_ snapshot: EngineSnapshot,
               presentation: HUDPresentation,
               formatter: TimeFormatter) -> HUDContentView.Model? {
        switch presentation {
        case .hidden:
            return nil
        case .session(let tier):
            return sessionModel(snapshot, tier: tier, formatter: formatter)
        case .onBreak(let kind):
            return breakModel(snapshot, kind: kind, formatter: formatter)
        }
    }

    private func sessionModel(_ snapshot: EngineSnapshot,
                              tier: HUDIntensity,
                              formatter: TimeFormatter) -> HUDContentView.Model {
        let session = formatter.session(snapshot.continuousWorkSeconds)
        // No caption on the hero: a large clock above a chip that says "today"
        // needs no word to say what it is, and the width would come out of the
        // number itself.
        var rows = [HUDContentView.Row(
            symbol: "hourglass",
            text: session,
            caption: nil,
            fontSize: fontSize(for: tier),
            weight: weight(for: tier),
            tone: .session(tier),
            accessibility: "\(session) this session")]

        let separator = appendToday(&rows, snapshot: snapshot, formatter: formatter)
        return HUDContentView.Model(rows: rows,
                                    separatorAfter: separator,
                                    scale: scale,
                                    tint: HUDPalette.tint(for: .session(tier)))
    }

    private func breakModel(_ snapshot: EngineSnapshot,
                            kind: BreakKind,
                            formatter: TimeFormatter) -> HUDContentView.Model {
        let elapsed = formatter.breakElapsed(snapshot.breakSeconds)
        let word = caption(for: kind)
        var rows = [HUDContentView.Row(
            symbol: symbol(for: kind),
            text: elapsed,
            caption: word,
            fontSize: fontSize(for: .normal),
            weight: .semibold,
            tone: .onBreak(kind),
            accessibility: "\(elapsed) \(word)")]

        // The session that break interrupted, kept on screen after the counter
        // behind it has been zeroed — it is the other half of the sentence.
        if snapshot.sessionBeforeBreak > 0 {
            let before = formatter.session(snapshot.sessionBeforeBreak)
            rows.append(HUDContentView.Row(
                // The same glyph the session hero wears: this is the same kind
                // of number, and the pill should say so without a sentence.
                symbol: "hourglass",
                text: before,
                caption: "sat",
                fontSize: secondaryFontSize,
                weight: .regular,
                tone: .secondary,
                accessibility: "after \(before) sitting"))
        }

        let separator = appendToday(&rows, snapshot: snapshot, formatter: formatter)
        return HUDContentView.Model(rows: rows,
                                    separatorAfter: separator,
                                    scale: scale,
                                    tint: HUDPalette.tint(for: .onBreak(kind)))
    }

    /// Adds the daily total as a chip of its own and returns the index the
    /// hairline goes under, if there is one.
    private func appendToday(_ rows: inout [HUDContentView.Row],
                             snapshot: EngineSnapshot,
                             formatter: TimeFormatter) -> Int? {
        guard showsTodayTotal,
              let today = formatter.today(snapshot.todayActiveSeconds) else { return nil }
        let separator = rows.count - 1
        rows.append(HUDContentView.Row(
            symbol: "calendar",
            text: today,
            caption: "today",
            fontSize: secondaryFontSize,
            weight: .regular,
            tone: .secondary,
            chip: true,
            accessibility: "\(today) today"))
        return separator
    }

    private func symbol(for kind: BreakKind) -> String {
        // The glyph does not change when the user comes back: it is still the
        // same break, and a swap at that instant would read as a new event.
        kind == .paused ? "pause.circle.fill" : "figure.walk"
    }

    private func caption(for kind: BreakKind) -> String {
        kind == .paused ? "paused" : "break"
    }

    private var secondaryFontSize: CGFloat {
        max(10, (scale * 0.60).rounded())
    }

    private func fontSize(for intensity: HUDIntensity) -> CGFloat {
        let base = scale
        return intensity >= .elevated ? base + 1 : base
    }

    private func weight(for intensity: HUDIntensity) -> NSFont.Weight {
        switch intensity {
        case .hidden:    return .medium
        case .normal:    return .semibold
        case .elevated:  return .semibold
        case .insistent: return .bold
        }
    }
}
