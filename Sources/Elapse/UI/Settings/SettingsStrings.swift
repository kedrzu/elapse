import Foundation

/// The words the Settings window uses.
///
/// Same idiom as `HUDStrings`: English in `defaultValue`, stable keys, and the
/// translations alongside them in `Resources/Localizable.xcstrings`. The
/// descriptions are the longest strings in the app and the ones a translator
/// has the most room to get wrong, which is the price of pairing every switch
/// with a sentence. The window was the last English surface in the app —
/// `docs/spec.md` called that out and deferred it, and this is that deferred
/// work.
///
/// Every option is a `Row`, which is a title *and* a sentence. Pairing them in
/// the type rather than at the call site is the whole point: a settings screen
/// that ships a new switch with no explanation is the failure this rewrite
/// exists to make impossible, and here it is a compile error.
enum SettingsStrings {

    /// A label and the one sentence under it.
    ///
    /// Not a tooltip. Half of what this window configures is a pill that is
    /// invisible for the first forty-five minutes of a session, so "what does
    /// this do" is not a question the user can answer by looking.
    struct Row: Sendable {
        let title: String
        let description: String
    }

    /// Not localised — it is a name, and the same one in every language.
    static let appName = "Elapse"

    // MARK: Sections

    /// Nouns, upper case — the grammar of the pill's own labels
    /// (`WORK` / `BREAK` / `PAUSED` / `TODAY`).
    enum Section {
        static let timing = String(
            localized: "settings.section.timing", defaultValue: "TIME",
            comment: "Settings section: the thresholds that drive when the pill appears")
        static let appearance = String(
            localized: "settings.section.appearance", defaultValue: "APPEARANCE",
            comment: "Settings section: what the pill shows and how large it is")
        static let general = String(
            localized: "settings.section.general", defaultValue: "GENERAL",
            comment: "Settings section: menu bar and launch behaviour")
        static let preview = String(
            localized: "settings.section.preview", defaultValue: "PREVIEW",
            comment: "Settings section: a live preview of the pill")
        static let exclusions = String(
            localized: "settings.section.exclusions", defaultValue: "EXCLUSIONS",
            comment: "Settings section: applications whose running counts as a break, not as work")
        static let updates = String(
            localized: "settings.section.updates", defaultValue: "UPDATES",
            comment: "Settings section: the app updating itself")
    }

    /// Under the preview. The real pill is peeking too while this page is up,
    /// so the sentence says which of the two is the stand-in.
    static let previewCaption = String(
        localized: "settings.preview.caption",
        defaultValue: "This is how the pill looks at the current size and settings. The real one is sitting in the corner of the screen right now anyway.",
        comment: "Under the pill preview: this is how the pill looks with the current size and settings; the real one is in the screen corner")

    // MARK: Units

    enum Unit {
        static let minutes = String(
            localized: "settings.unit.minutes", defaultValue: "min",
            comment: "Unit suffix inside a number field: minutes")
        static let hour = String(
            localized: "settings.unit.hour", defaultValue: ":00",
            comment: "Unit suffix for the day-start hour field — the hour is always on the hour")
        static let points = String(
            localized: "settings.unit.points", defaultValue: "pt",
            comment: "Unit suffix for the text-size readout: typographic points")
    }

    // MARK: Timing

    /// Wall-clock minutes, always — `ELAPSE_FAST` divides the thresholds by 60
    /// downstream in `Settings.thresholds`, and this field deliberately does
    /// not know about it.
    static let showHUDAfter = Row(
        title: String(
            localized: "settings.showHUDAfter.title", defaultValue: "Show the reminder after",
            comment: "Setting: how long a session runs before the pill shows itself"),
        description: String(
            localized: "settings.showHUDAfter.description",
            defaultValue: "How much unbroken work has to pass before the pill shows itself in the corner of the screen.",
            comment: "Setting description: how long a session runs before the pill shows itself"))

    /// The break threshold comes before the pause one, against the clock.
    ///
    /// Chronologically the counter freezes first and the break is declared
    /// later, which is how the engine has to think about it. But "a break" is
    /// the idea this whole app is built on and it explains itself in a line,
    /// while the pause is a threshold on the way to it — leading with the
    /// smaller, more technical of the two made the section open on its own
    /// least interesting sentence.
    static let resetAfterIdle = Row(
        title: String(
            localized: "settings.resetAfterIdle.title", defaultValue: "Start a break after",
            comment: "Setting: how much silence counts as having left the desk, which ends the session"),
        description: String(
            localized: "settings.resetAfterIdle.description",
            defaultValue: "This much silence at the keyboard and Elapse takes it for having left the desk: the session ends, the counter goes back to zero, and the time worked lands in the day's total.",
            comment: "Setting description: how much silence counts as having left the desk"))

    static let pauseAfterIdle = Row(
        title: String(
            localized: "settings.pauseAfterIdle.title", defaultValue: "Stop the counter after",
            comment: "Setting: the shorter threshold, at which the counter freezes but the session lives"),
        description: String(
            localized: "settings.pauseAfterIdle.description",
            defaultValue: "A finer threshold than a break: after this many minutes of silence the session counter stops, but the session itself carries on. Reading a document is still work, so coming back picks up from the same place.",
            comment: "Setting description: the shorter threshold, at which the counter freezes"))

    static let dayStart = Row(
        title: String(
            localized: "settings.dayStart.title", defaultValue: "The day starts at",
            comment: "Setting: the hour at which the daily total rolls over"),
        description: String(
            localized: "settings.dayStart.description",
            defaultValue: "The hour at which the daily total resets. 4:00 by default, so a session running past midnight doesn't lose it mid-work.",
            comment: "Setting description: the hour at which the daily total rolls over"))

    // MARK: Appearance

    static let showSeconds = Row(
        title: String(
            localized: "settings.showSeconds.title", defaultValue: "Show seconds",
            comment: "Setting: seconds in the HUD counters"),
        description: String(
            localized: "settings.showSeconds.description",
            defaultValue: "The session and break counters read like a clock — 52:13, then 1:22:05. Switched off, they drop to whole minutes.",
            comment: "Setting description: seconds in the HUD counters"))

    static let fontSize = Row(
        title: String(
            localized: "settings.fontSize.title", defaultValue: "Text size",
            comment: "Setting: the size of the session counter, which everything else scales from"),
        description: String(
            localized: "settings.fontSize.description",
            defaultValue: "The size of the session counter. Everything else in the pill — the status tile, the labels, the day's total — is a proportion of it.",
            comment: "Setting description: the size of the session counter"))

    static let hudPosition = Row(
        title: String(
            localized: "settings.hudPosition.title", defaultValue: "Pill position",
            comment: "Setting: send the pill back to its default corner"),
        description: String(
            localized: "settings.hudPosition.description",
            defaultValue: "Puts the pill back in the top-right corner of the main screen — handy when it has wandered off onto a monitor you have unplugged.",
            comment: "Setting description: send the pill back to its default corner"))

    static let resetPositionButton = String(
        localized: "settings.hudPosition.button", defaultValue: "Restore default",
        comment: "Button: move the pill back to the top-right corner of the main screen")

    // MARK: General

    static let showMenuBarItem = Row(
        title: String(
            localized: "settings.showMenuBarItem.title", defaultValue: "Menu bar icon",
            comment: "Setting: the menu bar item"),
        description: String(
            localized: "settings.showMenuBarItem.description",
            defaultValue: "A handle for these settings and for the session counter.",
            comment: "Setting description: the menu bar item"))

    static let showMenuBarTime = Row(
        title: String(
            localized: "settings.showMenuBarTime.title", defaultValue: "Time in the menu bar",
            comment: "Setting: the session counter beside the menu bar glyph"),
        description: String(
            localized: "settings.showMenuBarTime.description",
            defaultValue: "Minutes only, never seconds: the menu bar is the strip of screen the eye returns to most often. Clicking the icon raises the pill, which carries both numbers.",
            comment: "Setting description: the session counter beside the menu bar glyph"))

    static let launchAtLogin = Row(
        title: String(
            localized: "settings.launchAtLogin.title", defaultValue: "Launch at login",
            comment: "Setting: register Elapse as a login item"),
        description: String(
            localized: "settings.launchAtLogin.description",
            defaultValue: "Elapse starts with the system and counts from the first minute at the desk.",
            comment: "Setting description: register Elapse as a login item"))

    static let notInstalled = String(
        localized: "settings.launchAtLogin.notInstalled",
        defaultValue: "Move Elapse to /Applications and run it from there — make install.",
        comment: "Warning: a login item can only be registered from an app inside /Applications")

    static let needsApproval = String(
        localized: "settings.launchAtLogin.needsApproval",
        defaultValue: "The login item is waiting for approval.",
        comment: "Note: macOS has the login item registered but disabled until the user approves it")

    static let openLoginItems = String(
        localized: "settings.launchAtLogin.openSystemSettings",
        defaultValue: "Open System Settings",
        comment: "Button: reveal Elapse in System Settings > General > Login Items")

    // MARK: Exclusions

    /// Not a `Row`: the card is a list rather than one option, so its sentence
    /// heads the list the way `previewCaption` sits under the preview.
    enum Exclusions {
        static let caption = String(
            localized: "settings.exclusions.caption",
            defaultValue: "While one of these apps is running, Elapse does not count work and hides the pill: the session counter stops at once, and after the “Stop the counter after” threshold a break begins. To start counting again, quit the app (⌘Q).",
            comment: "Above the list of excluded apps: while one of them is running, no work is counted and the pill hides; the counter stops at once, a break begins after the pause threshold, quitting the app resumes counting")
        static let empty = String(
            localized: "settings.exclusions.empty",
            defaultValue: "No apps are excluded.",
            comment: "The list of excluded apps is empty")
        static let add = String(
            localized: "settings.exclusions.add", defaultValue: "Add app",
            comment: "Menu button: add an application to the excluded list")
        static let other = String(
            localized: "settings.exclusions.other", defaultValue: "Other…",
            comment: "Menu item under the running apps: pick any application from disk")
        static let remove = String(
            localized: "settings.exclusions.remove", defaultValue: "Remove",
            comment: "Button: take an application off the excluded list")
    }

    // MARK: Updates

    enum Updates {
        static let version = Row(
            title: String(
                localized: "settings.updates.version.title", defaultValue: "Version",
                comment: "Setting row: the version of Elapse that is running"),
            description: String(
                localized: "settings.updates.version.description",
                defaultValue: "Elapse updates itself. A new version downloads in the background and installs during your next break, so it never interrupts a session.",
                comment: "Setting description: Elapse updates itself, downloading in the background and installing during the next break"))

        static let upToDate = String(
            localized: "settings.updates.upToDate", defaultValue: "Up to date",
            comment: "Update status: the running version is the latest; no check has finished yet in this run")

        /// `%@` is the system's own relative phrase ("12 min ago"), so the
        /// plural rules are the formatter's and not this catalogue's.
        static func upToDate(checked relative: String) -> String {
            String(format: String(
                localized: "settings.updates.upToDateChecked", defaultValue: "Up to date · checked %@",
                comment: "Update status: the running version is the latest. %@ is how long ago the last check finished, already localised by the system, e.g. \"12 min ago\""),
                relative)
        }

        static let checking = String(
            localized: "settings.updates.checking", defaultValue: "Checking…",
            comment: "Update status: a check for a new version is under way")

        static func ready(_ version: String) -> String {
            String(format: String(
                localized: "settings.updates.ready",
                defaultValue: "Version %@ is ready — it installs during your next break",
                comment: "Update status: a new version is downloaded and installs in the next break. %@ is the version, e.g. 0.5.0"),
                version)
        }

        static let failed = String(
            localized: "settings.updates.failed", defaultValue: "Couldn't check for updates",
            comment: "Update status: the last check for a new version went wrong")

        static let checkNow = String(
            localized: "settings.updates.checkNow", defaultValue: "Check now",
            comment: "Button: check for a new version of Elapse now")

        static let installNow = String(
            localized: "settings.updates.installNow", defaultValue: "Install now",
            comment: "Button: install the downloaded update and relaunch now, without waiting for a break")
    }

    // MARK: Controls

    static let presets = String(
        localized: "settings.field.presets", defaultValue: "Common values",
        comment: "VoiceOver: the menu of suggested values beside a number field")

    static let increase = String(
        localized: "settings.stepper.increase", defaultValue: "Increase",
        comment: "VoiceOver: the up step of a number field")

    static let decrease = String(
        localized: "settings.stepper.decrease", defaultValue: "Decrease",
        comment: "VoiceOver: the down step of a number field")
}
