import Foundation
import Observation

/// User-facing preferences. These change rarely, so UserDefaults is the right
/// home — unlike the running counters, which live in their own JSON file.
@MainActor
@Observable
final class Settings {

    static let shared = Settings()

    private let defaults: UserDefaults

    init(defaults: UserDefaults = StorageLocation.defaults) {
        self.defaults = defaults
        defaults.register(defaults: [
            Key.showHUDAfterMinutes: 45.0,
            Key.pauseAfterIdleMinutes: 2.0,
            Key.resetAfterIdleMinutes: 5.0,
            Key.dayStartHour: 4,
            Key.showSeconds: true,
            Key.showTodayTotal: true,
            Key.showBreakTimer: true,
            Key.fontSize: 20.0,
            Key.reduceEffects: false,
            Key.showMenuBarItem: true,
            Key.showMenuBarTime: true,
        ])
    }

    private enum Key {
        static let showHUDAfterMinutes = "showHUDAfterMinutes"
        static let pauseAfterIdleMinutes = "pauseAfterIdleMinutes"
        static let resetAfterIdleMinutes = "resetAfterIdleMinutes"
        static let dayStartHour = "dayStartHour"
        static let showSeconds = "showSeconds"
        static let showTodayTotal = "showTodayTotal"
        static let showBreakTimer = "showBreakTimer"
        static let fontSize = "fontSize"
        static let reduceEffects = "reduceEffects"
        static let showMenuBarItem = "showMenuBarItem"
        static let showMenuBarTime = "showMenuBarTime"
        static let placement = "hudPlacement"
        static let hasLaunchedBefore = "hasLaunchedBefore"
    }

    var showHUDAfterMinutes: Double {
        get { access(keyPath: \.showHUDAfterMinutes); return defaults.double(forKey: Key.showHUDAfterMinutes) }
        set { withMutation(keyPath: \.showHUDAfterMinutes) { defaults.set(newValue, forKey: Key.showHUDAfterMinutes) } }
    }
    var pauseAfterIdleMinutes: Double {
        get { access(keyPath: \.pauseAfterIdleMinutes); return defaults.double(forKey: Key.pauseAfterIdleMinutes) }
        set { withMutation(keyPath: \.pauseAfterIdleMinutes) { defaults.set(newValue, forKey: Key.pauseAfterIdleMinutes) } }
    }
    var resetAfterIdleMinutes: Double {
        get { access(keyPath: \.resetAfterIdleMinutes); return defaults.double(forKey: Key.resetAfterIdleMinutes) }
        set { withMutation(keyPath: \.resetAfterIdleMinutes) { defaults.set(newValue, forKey: Key.resetAfterIdleMinutes) } }
    }
    var dayStartHour: Int {
        get { access(keyPath: \.dayStartHour); return defaults.integer(forKey: Key.dayStartHour) }
        set { withMutation(keyPath: \.dayStartHour) { defaults.set(newValue, forKey: Key.dayStartHour) } }
    }
    var showSeconds: Bool {
        get { access(keyPath: \.showSeconds); return defaults.bool(forKey: Key.showSeconds) }
        set { withMutation(keyPath: \.showSeconds) { defaults.set(newValue, forKey: Key.showSeconds) } }
    }
    var showTodayTotal: Bool {
        get { access(keyPath: \.showTodayTotal); return defaults.bool(forKey: Key.showTodayTotal) }
        set { withMutation(keyPath: \.showTodayTotal) { defaults.set(newValue, forKey: Key.showTodayTotal) } }
    }
    /// Whether stepping away gets a pill of its own.
    ///
    /// On by default, and it shows every break rather than only those that
    /// interrupted a session long enough to have been visible — the point is to
    /// answer "how long have I been up?", which is a question a short session
    /// raises just as often. The cost is that the pill now appears after two
    /// minutes of silence, including two minutes spent reading, so this is the
    /// switch for anyone who finds that chatty.
    var showBreakTimer: Bool {
        get { access(keyPath: \.showBreakTimer); return defaults.bool(forKey: Key.showBreakTimer) }
        set { withMutation(keyPath: \.showBreakTimer) { defaults.set(newValue, forKey: Key.showBreakTimer) } }
    }
    var fontSize: Double {
        get { access(keyPath: \.fontSize); return defaults.double(forKey: Key.fontSize) }
        set { withMutation(keyPath: \.fontSize) { defaults.set(newValue, forKey: Key.fontSize) } }
    }
    /// Swaps Liquid Glass for a plain material. Also the low-power path.
    var reduceEffects: Bool {
        get { access(keyPath: \.reduceEffects); return defaults.bool(forKey: Key.reduceEffects) }
        set { withMutation(keyPath: \.reduceEffects) { defaults.set(newValue, forKey: Key.reduceEffects) } }
    }
    var showMenuBarItem: Bool {
        get { access(keyPath: \.showMenuBarItem); return defaults.bool(forKey: Key.showMenuBarItem) }
        set { withMutation(keyPath: \.showMenuBarItem) { defaults.set(newValue, forKey: Key.showMenuBarItem) } }
    }
    /// The session counter beside the menu bar glyph. On by default: it is the
    /// one number that answers "how long have I been at this?" during the hour
    /// before the HUD has anything to say. Minutes only — `showSeconds` governs
    /// the HUD and deliberately does not reach the menu bar.
    var showMenuBarTime: Bool {
        get { access(keyPath: \.showMenuBarTime); return defaults.bool(forKey: Key.showMenuBarTime) }
        set { withMutation(keyPath: \.showMenuBarTime) { defaults.set(newValue, forKey: Key.showMenuBarTime) } }
    }

    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Key.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Key.hasLaunchedBefore) }
    }

    /// Where the HUD was last parked. Stored as an anchor rather than a point —
    /// see `HUDPlacement`.
    var placement: HUDPlacement? {
        get {
            guard let data = defaults.data(forKey: Key.placement) else { return nil }
            return try? JSONDecoder().decode(HUDPlacement.self, from: data)
        }
        set {
            guard let newValue, let data = try? JSONEncoder().encode(newValue) else {
                defaults.removeObject(forKey: Key.placement)
                return
            }
            defaults.set(data, forKey: Key.placement)
        }
    }

    /// `ELAPSE_FAST=1` shrinks every threshold by 60x so a full session cycle can
    /// be walked through by hand in about a minute. Such a run also keeps its
    /// counters, its log and these preferences somewhere else entirely — see
    /// `StorageLocation` for why that is not optional.
    static var accelerationFactor: Double {
        StorageLocation.isAccelerated ? 60 : 1
    }

    var timeFormatter: TimeFormatter {
        TimeFormatter(showSeconds: showSeconds)
    }

    var thresholds: Thresholds {
        var t = Thresholds()
        t.pause = pauseAfterIdleMinutes * 60
        t.realBreak = resetAfterIdleMinutes * 60
        t.hudShow = showHUDAfterMinutes * 60
        t.dayStartHour = dayStartHour
        return t.accelerated(by: Settings.accelerationFactor)
    }
}
