import AppKit
import Foundation

/// The words the pill uses.
///
/// Gathered here rather than inlined so the grammar is visible as a set: four
/// labels, all nouns, all upper-case, all naming a span of time. That
/// consistency is the point — the old pill said "today" after one number, "sat"
/// after another and nothing at all after the one that mattered most.
///
/// Localised from the start, which is what made the catalogue cheap when it
/// finally arrived: these are the first strings a second language needs, and
/// they are now in nineteen. `defaultValue` carries the English source text, so
/// a build with no bundle at all — the preview tool, a test — renders the real
/// words.
///
/// The four labels double as column identities in `HUDRenderState`, so no two
/// of them may be the same word. That is a constraint on every translation,
/// not just this one: several languages want one word for both `BREAK` and
/// `PAUSED`, and `LocalizationCatalogueTests` refuses them.
enum HUDStrings {
    static let work = String(localized: "hud.label.work", defaultValue: "WORK",
                             comment: "HUD column label: the running work session")
    static let restBreak = String(localized: "hud.label.break", defaultValue: "BREAK",
                                  comment: "HUD column label: a real break away from the desk")
    static let paused = String(localized: "hud.label.paused", defaultValue: "PAUSED",
                               comment: "HUD column label: idle, session not yet broken")
    static let today = String(localized: "hud.label.today", defaultValue: "TODAY",
                              comment: "HUD column label: total active time so far today")

    static func sessionSpoken(_ value: String) -> String {
        String(localized: "hud.spoken.session", defaultValue: "\(value) in this session",
               comment: "VoiceOver: how long the current sitting session has run")
    }

    static func breakSpoken(_ value: String) -> String {
        String(localized: "hud.spoken.break", defaultValue: "break \(value)",
               comment: "VoiceOver: how long the current break has run")
    }

    static func pausedSpoken(_ value: String) -> String {
        String(localized: "hud.spoken.paused", defaultValue: "paused \(value)",
               comment: "VoiceOver: how long the counter has been paused")
    }

    static func satSpoken(_ value: String) -> String {
        String(localized: "hud.spoken.sat", defaultValue: "after \(value) of sitting",
               comment: "VoiceOver: the session that the current break interrupted")
    }

    static func todaySpoken(_ value: String) -> String {
        String(localized: "hud.spoken.today", defaultValue: "today \(value)",
               comment: "VoiceOver: total active time so far today")
    }
}

/// Turns a snapshot into the columns the pill draws.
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

    /// `nil` when there is nothing to draw, which the caller reads as "leave
    /// whatever is on screen alone while it fades".
    func build(_ snapshot: EngineSnapshot,
               presentation: HUDPresentation,
               formatter: TimeFormatter) -> HUDContentView.Model? {
        switch presentation {
        case .hidden:
            return nil
        case .session:
            return sessionModel(snapshot, formatter: formatter)
        case .onBreak(let kind):
            return breakModel(snapshot, kind: kind, formatter: formatter)
        }
    }

    private func sessionModel(_ snapshot: EngineSnapshot,
                              formatter: TimeFormatter) -> HUDContentView.Model {
        let session = formatter.session(snapshot.continuousWorkSeconds)
        var columns = [HUDContentView.Column(
            label: HUDStrings.work,
            value: session,
            isPrimary: true,
            accessibility: HUDStrings.sessionSpoken(session))]

        appendToday(&columns, snapshot: snapshot, formatter: formatter)
        // No tile. The hourglass was on screen for eleven hours a day, which
        // is long enough that it stopped being a status and became furniture —
        // a mark that never changes carries no information, and this one was
        // the largest thing in the pill. The tile now belongs to the states
        // that are *events*: the pause and the break. Working is not an event,
        // it is the default, and the default earns no badge.
        return model(symbol: nil, columns: columns, accent: HUDAccent(.session))
    }

    private func breakModel(_ snapshot: EngineSnapshot,
                            kind: BreakKind,
                            formatter: TimeFormatter) -> HUDContentView.Model {
        let elapsed = formatter.breakElapsed(snapshot.breakSeconds)
        var columns = [HUDContentView.Column(
            label: kind == .paused ? HUDStrings.paused : HUDStrings.restBreak,
            value: elapsed,
            isPrimary: true,
            accessibility: kind == .paused ? HUDStrings.pausedSpoken(elapsed)
                                           : HUDStrings.breakSpoken(elapsed))]

        // The session that break interrupted, kept on screen after the counter
        // behind it has been zeroed — it is the other half of the sentence, and
        // it now wears the same label it had a moment ago rather than a new word.
        if snapshot.sessionBeforeBreak > 0 {
            let before = formatter.session(snapshot.sessionBeforeBreak)
            columns.append(HUDContentView.Column(
                label: HUDStrings.work,
                value: before,
                isPrimary: false,
                accessibility: HUDStrings.satSpoken(before)))
        }

        appendToday(&columns, snapshot: snapshot, formatter: formatter)
        return model(symbol: symbol(for: kind), columns: columns,
                     accent: HUDAccent(.onBreak(kind)))
    }

    /// The daily total as one more column, with no box of its own. A rounded
    /// backing inside a rounded pill was two radii and two fills across two
    /// hundred points of width, and it read as clutter rather than hierarchy —
    /// the label and the lighter face say everything the box was saying.
    private func appendToday(_ columns: inout [HUDContentView.Column],
                             snapshot: EngineSnapshot,
                             formatter: TimeFormatter) {
        guard let today = formatter.today(snapshot.todayActiveSeconds) else { return }
        columns.append(HUDContentView.Column(
            label: HUDStrings.today,
            value: today,
            isPrimary: false,
            accessibility: HUDStrings.todaySpoken(today)))
    }

    private func model(symbol: String?, columns: [HUDContentView.Column],
                       accent: HUDAccent) -> HUDContentView.Model {
        HUDContentView.Model(symbol: symbol, columns: columns, accent: accent,
                             scale: scale)
    }

    private func symbol(for kind: BreakKind) -> String {
        // The glyph does not change when the user comes back from a *break*: it
        // is still the same break, and a swap at that instant would read as a
        // new event. Coming back from a pause is the opposite case — there the
        // return is the event, and the engine drops the break pill entirely.
        kind == .paused ? "pause" : "coffee"
    }
}
