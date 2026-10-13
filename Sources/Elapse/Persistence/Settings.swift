import Foundation
import Observation

/// An application whose running counts as a break rather than as work.
///
/// The name is stored alongside the identifier so the list still has something
/// to say about an app that has since been uninstalled.
struct ExcludedApp: Codable, Hashable, Sendable {
    let bundleID: String
    let name: String
}

/// A repository whose commits and pull requests do not count towards the
/// day's output.
///
/// Matched by GitHub's numeric id, so a rename or a transfer keeps it excluded.
/// The name is the one it had when it was added — shown only when the GitHub
/// log no longer knows a newer one.
struct ExcludedRepo: Codable, Hashable, Sendable {
    let id: Int64
    let name: String
}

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
            Key.fontSize: 20.0,
            Key.showMenuBarItem: true,
            Key.showMenuBarTime: true,
            Key.githubEnabled: false,
            Key.githubShowLines: false,
        ])
    }

    private enum Key {
        static let showHUDAfterMinutes = "showHUDAfterMinutes"
        static let pauseAfterIdleMinutes = "pauseAfterIdleMinutes"
        static let resetAfterIdleMinutes = "resetAfterIdleMinutes"
        static let dayStartHour = "dayStartHour"
        static let showSeconds = "showSeconds"
        static let fontSize = "fontSize"
        static let showMenuBarItem = "showMenuBarItem"
        static let showMenuBarTime = "showMenuBarTime"
        static let placement = "hudPlacement"
        static let hasLaunchedBefore = "hasLaunchedBefore"
        static let windowTab = "windowTab"
        static let excludedApps = "excludedApps"
        static let githubEnabled = "githubEnabled"
        static let githubShowLines = "githubShowLines"
        static let githubExcludedRepos = "githubExcludedRepos"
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
    var fontSize: Double {
        get { access(keyPath: \.fontSize); return defaults.double(forKey: Key.fontSize) }
        set { withMutation(keyPath: \.fontSize) { defaults.set(newValue, forKey: Key.fontSize) } }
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

    /// The day's output from GitHub, read through the user's own `gh`. Off by
    /// default and opt-in (D14): until it is switched on Elapse runs no `gh`,
    /// asks nothing of the network, and is the app it was without it.
    var githubEnabled: Bool {
        get { access(keyPath: \.githubEnabled); return defaults.bool(forKey: Key.githubEnabled) }
        set { withMutation(keyPath: \.githubEnabled) { defaults.set(newValue, forKey: Key.githubEnabled) } }
    }
    /// Lines added and removed in what landed, beside the output. Only stored
    /// for now; it means nothing while `githubEnabled` is off.
    var githubShowLines: Bool {
        get { access(keyPath: \.githubShowLines); return defaults.bool(forKey: Key.githubShowLines) }
        set { withMutation(keyPath: \.githubShowLines) { defaults.set(newValue, forKey: Key.githubShowLines) } }
    }

    /// Repositories left out of the day's output, in the order they were added.
    /// Applied when counting, never when logging, so taking one off the list
    /// brings its history back.
    var githubExcludedRepos: [ExcludedRepo] {
        get {
            access(keyPath: \.githubExcludedRepos)
            guard let data = defaults.data(forKey: Key.githubExcludedRepos) else { return [] }
            return (try? JSONDecoder().decode([ExcludedRepo].self, from: data)) ?? []
        }
        set {
            withMutation(keyPath: \.githubExcludedRepos) {
                guard let data = try? JSONEncoder().encode(newValue) else { return }
                defaults.set(data, forKey: Key.githubExcludedRepos)
            }
        }
    }

    /// Applications whose running counts as a break. Kept in the order they were
    /// added, which is the order the Settings card lists them in.
    var excludedApps: [ExcludedApp] {
        get {
            access(keyPath: \.excludedApps)
            guard let data = defaults.data(forKey: Key.excludedApps) else { return [] }
            return (try? JSONDecoder().decode([ExcludedApp].self, from: data)) ?? []
        }
        set {
            withMutation(keyPath: \.excludedApps) {
                guard let data = try? JSONEncoder().encode(newValue) else { return }
                defaults.set(data, forKey: Key.excludedApps)
            }
        }
    }

    var excludedBundleIDs: Set<String> {
        Set(excludedApps.map(\.bundleID))
    }

    var hasLaunchedBefore: Bool {
        get { defaults.bool(forKey: Key.hasLaunchedBefore) }
        set { defaults.set(newValue, forKey: Key.hasLaunchedBefore) }
    }

    /// The page the window showed last, as `WindowTab.rawValue`. A string
    /// rather than the enum so this file stays free of the UI's types.
    var windowTab: String? {
        get { defaults.string(forKey: Key.windowTab) }
        set { defaults.set(newValue, forKey: Key.windowTab) }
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
