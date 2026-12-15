import Foundation

/// The words the window's own chrome uses — the sidebar and the two page
/// headers. Same idiom as `SettingsStrings`: English in `defaultValue`, stable
/// keys, translations in `Resources/Localizable.xcstrings`.
enum WindowStrings {

    /// Not localised — it is a name. Hidden in the chrome, but read by the
    /// Window menu and VoiceOver's window rotor.
    static let windowTitle = "Elapse"

    static let history = String(
        localized: "window.nav.history", defaultValue: "History",
        comment: "Sidebar item and page: past days, sessions and breaks")
    static let settings = String(
        localized: "window.nav.settings", defaultValue: "Settings",
        comment: "Sidebar item and page title: the settings")
    /// Its own key rather than the menu's: this file is built into the window
    /// preview tool, which does not compile `MenuBarController`.
    static let quit = String(
        localized: "window.nav.quit", defaultValue: "Quit Elapse",
        comment: "Sidebar button at the bottom of the window: quit the app")

    static let settingsSubtitle = String(
        localized: "window.settings.subtitle",
        defaultValue: "Changes apply immediately. While this tab is open, the pill stays on top.",
        comment: "Under the Settings page title: changes apply at once, and the pill stays up while this tab is open")
}

/// The words the History page uses.
enum HistoryStrings {

    static let today = String(
        localized: "history.button.today", defaultValue: "Today",
        comment: "Button: jump back to today in History")
    static let previousDay = String(
        localized: "history.button.previousDay", defaultValue: "Previous day",
        comment: "VoiceOver: the button that moves History one day back")
    static let nextDay = String(
        localized: "history.button.nextDay", defaultValue: "Next day",
        comment: "VoiceOver: the button that moves History one day forward")
    static let previousMonth = String(
        localized: "history.button.previousMonth", defaultValue: "Previous month",
        comment: "VoiceOver: the button that shows the previous month in the calendar")
    static let nextMonth = String(
        localized: "history.button.nextMonth", defaultValue: "Next month",
        comment: "VoiceOver: the button that shows the next month in the calendar")

    // MARK: Day

    /// Upper case, the grammar of the pill's own labels.
    enum Stat {
        static let work = String(
            localized: "history.stat.work", defaultValue: "WORK",
            comment: "History stat label: total work on the day")
        static let sessions = String(
            localized: "history.stat.sessions", defaultValue: "SESSIONS",
            comment: "History stat label and card title: the sessions of the day")
        static let longest = String(
            localized: "history.stat.longest", defaultValue: "LONGEST",
            comment: "History stat label: the longest session of the day")
        static let average = String(
            localized: "history.stat.average", defaultValue: "AVERAGE",
            comment: "History stat label: the average session length on the day")
        static let span = String(
            localized: "history.stat.span", defaultValue: "FROM – TO",
            comment: "History stat label: when the first session began and the last one ended")

        /// `%@` is the pill's threshold in minutes, e.g. 45.
        static func overThreshold(_ minutes: String) -> String {
            String(format: String(
                localized: "history.stat.overThreshold", defaultValue: "OVER %@ MIN",
                comment: "History stat label: sessions at least as long as the pill's threshold. %@ is minutes, e.g. 45"),
                minutes)
        }
    }

    /// `%@` is the pill's threshold in minutes.
    static func legendLong(_ minutes: String) -> String {
        String(format: String(
            localized: "history.legend.long", defaultValue: "over %@ min — the pill showed up",
            comment: "Timeline legend: a session long enough for the pill to show itself. %@ is minutes, e.g. 45"),
            minutes)
    }

    static let legendShort = String(
        localized: "history.legend.short", defaultValue: "shorter",
        comment: "Timeline legend: a session shorter than the pill's threshold")

    // MARK: Calendar and week

    static let perDay = String(
        localized: "history.month.perDay", defaultValue: "AVG / DAY",
        comment: "Calendar footer label: average work per day worked, this month")
    static let thisWeek = String(
        localized: "history.week.this", defaultValue: "THIS WEEK",
        comment: "Week card title when it shows the current week")
    static let week = String(
        localized: "history.week.other", defaultValue: "WEEK",
        comment: "Week card title when it shows any other week")

    // MARK: Sessions

    /// `%@` is a duration, e.g. `11 min` or `2h 55m`.
    static func gap(_ duration: String) -> String {
        String(format: String(
            localized: "history.sessions.gap", defaultValue: "break %@",
            comment: "Session list: the break between two sessions. %@ is its length, e.g. 11 min"),
            duration)
    }

    /// `%@` is the pill's threshold in minutes, in the list's scale header.
    static func thresholdMark(_ minutes: String) -> String {
        String(format: String(
            localized: "history.sessions.threshold", defaultValue: "%@ MIN",
            comment: "Session list header: marks the pill's threshold on the bar scale. %@ is minutes"),
            minutes)
    }

    static let now = String(
        localized: "history.sessions.now", defaultValue: "now",
        comment: "Session list: the end of the session still running")
    static let empty = String(
        localized: "history.sessions.empty", defaultValue: "No sessions on this day.",
        comment: "Session list: shown for a day with no sessions")
}
