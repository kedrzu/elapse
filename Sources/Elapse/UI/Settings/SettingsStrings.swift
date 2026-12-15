import Foundation

/// The words the Settings window uses.
///
/// Same idiom as `HUDStrings`: Polish in `defaultValue`, stable keys, and the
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
    /// (`PRACA` / `PRZERWA` / `PAUZA` / `DZIŚ`).
    enum Section {
        static let timing = String(
            localized: "settings.section.timing", defaultValue: "CZAS",
            comment: "Settings section: the thresholds that drive when the pill appears")
        static let appearance = String(
            localized: "settings.section.appearance", defaultValue: "WYGLĄD",
            comment: "Settings section: what the pill shows and how large it is")
        static let general = String(
            localized: "settings.section.general", defaultValue: "OGÓLNE",
            comment: "Settings section: menu bar and launch behaviour")
        static let preview = String(
            localized: "settings.section.preview", defaultValue: "PODGLĄD",
            comment: "Settings section: a live preview of the pill")
        static let exclusions = String(
            localized: "settings.section.exclusions", defaultValue: "WYKLUCZENIA",
            comment: "Settings section: applications whose running counts as a break, not as work")
        /// A name rather than a noun, so the same word in every language.
        static let github = String(
            localized: "settings.section.github", defaultValue: "GITHUB",
            comment: "Settings section: the day's output read from GitHub. GitHub is a product name")
    }

    /// Under the preview. The real pill is peeking too while this page is up,
    /// so the sentence says which of the two is the stand-in.
    static let previewCaption = String(
        localized: "settings.preview.caption",
        defaultValue: "Tak pigułka wygląda przy obecnym rozmiarze i ustawieniach. Prawdziwa i tak stoi teraz w rogu ekranu.",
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
            localized: "settings.showHUDAfter.title", defaultValue: "Pokaż przypomnienie po",
            comment: "Setting: how long a session runs before the pill shows itself"),
        description: String(
            localized: "settings.showHUDAfter.description",
            defaultValue: "Ile nieprzerwanej pracy musi minąć, zanim pigułka sama pojawi się w rogu ekranu.",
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
            localized: "settings.resetAfterIdle.title", defaultValue: "Rozpocznij przerwę po",
            comment: "Setting: how much silence counts as having left the desk, which ends the session"),
        description: String(
            localized: "settings.resetAfterIdle.description",
            defaultValue: "Tyle ciszy przy klawiaturze i Elapse uznaje to za odejście od biurka: sesja się kończy, licznik wraca do zera, a przepracowany czas ląduje w sumie dnia.",
            comment: "Setting description: how much silence counts as having left the desk"))

    static let pauseAfterIdle = Row(
        title: String(
            localized: "settings.pauseAfterIdle.title", defaultValue: "Zatrzymaj licznik po",
            comment: "Setting: the shorter threshold, at which the counter freezes but the session lives"),
        description: String(
            localized: "settings.pauseAfterIdle.description",
            defaultValue: "Drobniejszy próg niż przerwa: po tylu minutach ciszy licznik sesji staje, ale sama sesja trwa dalej. Czytanie dokumentu to wciąż praca, więc po powrocie liczy się od tego samego miejsca.",
            comment: "Setting description: the shorter threshold, at which the counter freezes"))

    static let dayStart = Row(
        title: String(
            localized: "settings.dayStart.title", defaultValue: "Doba zaczyna się o",
            comment: "Setting: the hour at which the daily total rolls over"),
        description: String(
            localized: "settings.dayStart.description",
            defaultValue: "O tej godzinie zeruje się suma dzienna. Domyślnie 4:00, żeby sesja ciągnąca się po północy nie traciła jej w środku pracy.",
            comment: "Setting description: the hour at which the daily total rolls over"))

    // MARK: Appearance

    static let showSeconds = Row(
        title: String(
            localized: "settings.showSeconds.title", defaultValue: "Pokazuj sekundy",
            comment: "Setting: seconds in the HUD counters"),
        description: String(
            localized: "settings.showSeconds.description",
            defaultValue: "Licznik sesji i przerwy czyta się jak zegar — 52:13, potem 1:22:05. Wyłączony schodzi do pełnych minut.",
            comment: "Setting description: seconds in the HUD counters"))

    static let fontSize = Row(
        title: String(
            localized: "settings.fontSize.title", defaultValue: "Rozmiar tekstu",
            comment: "Setting: the size of the session counter, which everything else scales from"),
        description: String(
            localized: "settings.fontSize.description",
            defaultValue: "Rozmiar licznika sesji. Cała reszta pigułki — kafel stanu, etykiety, suma dnia — jest jego proporcją.",
            comment: "Setting description: the size of the session counter"))

    static let hudPosition = Row(
        title: String(
            localized: "settings.hudPosition.title", defaultValue: "Pozycja pigułki",
            comment: "Setting: send the pill back to its default corner"),
        description: String(
            localized: "settings.hudPosition.description",
            defaultValue: "Przywraca pigułkę do prawego górnego rogu głównego ekranu — przydatne, gdy zawędrowała na odłączony monitor.",
            comment: "Setting description: send the pill back to its default corner"))

    static let resetPositionButton = String(
        localized: "settings.hudPosition.button", defaultValue: "Przywróć domyślną",
        comment: "Button: move the pill back to the top-right corner of the main screen")

    // MARK: General

    static let showMenuBarItem = Row(
        title: String(
            localized: "settings.showMenuBarItem.title", defaultValue: "Ikona w pasku menu",
            comment: "Setting: the menu bar item"),
        description: String(
            localized: "settings.showMenuBarItem.description",
            defaultValue: "Uchwyt do tych ustawień i do licznika sesji.",
            comment: "Setting description: the menu bar item"))

    static let showMenuBarTime = Row(
        title: String(
            localized: "settings.showMenuBarTime.title", defaultValue: "Czas w pasku menu",
            comment: "Setting: the session counter beside the menu bar glyph"),
        description: String(
            localized: "settings.showMenuBarTime.description",
            defaultValue: "Tylko minuty, nigdy sekundy: pasek menu to ten skrawek ekranu, do którego oko wraca najczęściej. Kliknięcie ikony podnosi pigułkę, która niesie obie liczby.",
            comment: "Setting description: the session counter beside the menu bar glyph"))

    static let launchAtLogin = Row(
        title: String(
            localized: "settings.launchAtLogin.title", defaultValue: "Uruchamiaj przy logowaniu",
            comment: "Setting: register Elapse as a login item"),
        description: String(
            localized: "settings.launchAtLogin.description",
            defaultValue: "Elapse startuje razem z systemem i liczy od pierwszej minuty przy biurku.",
            comment: "Setting description: register Elapse as a login item"))

    static let notInstalled = String(
        localized: "settings.launchAtLogin.notInstalled",
        defaultValue: "Przenieś Elapse do /Applications i uruchom go stamtąd — make install.",
        comment: "Warning: a login item can only be registered from an app inside /Applications")

    static let needsApproval = String(
        localized: "settings.launchAtLogin.needsApproval",
        defaultValue: "Element logowania czeka na zgodę.",
        comment: "Note: macOS has the login item registered but disabled until the user approves it")

    static let openLoginItems = String(
        localized: "settings.launchAtLogin.openSystemSettings",
        defaultValue: "Otwórz Ustawienia systemowe",
        comment: "Button: reveal Elapse in System Settings > General > Login Items")

    // MARK: Exclusions

    /// Not a `Row`: the card is a list rather than one option, so its sentence
    /// heads the list the way `previewCaption` sits under the preview.
    enum Exclusions {
        static let caption = String(
            localized: "settings.exclusions.caption",
            defaultValue: "Dopóki któraś z tych aplikacji jest uruchomiona, Elapse nie liczy pracy i chowa pigułkę: licznik sesji staje od razu, a po progu „Zatrzymaj licznik po” zaczyna się przerwa. Żeby wrócić do liczenia, zamknij aplikację (⌘Q).",
            comment: "Above the list of excluded apps: while one of them is running, no work is counted and the pill hides; the counter stops at once, a break begins after the pause threshold, quitting the app resumes counting")
        static let empty = String(
            localized: "settings.exclusions.empty",
            defaultValue: "Żadna aplikacja nie jest wykluczona.",
            comment: "The list of excluded apps is empty")
        static let add = String(
            localized: "settings.exclusions.add", defaultValue: "Dodaj aplikację",
            comment: "Menu button: add an application to the excluded list")
        static let other = String(
            localized: "settings.exclusions.other", defaultValue: "Inna…",
            comment: "Menu item under the running apps: pick any application from disk")
        static let remove = String(
            localized: "settings.exclusions.remove", defaultValue: "Usuń",
            comment: "Button: take an application off the excluded list")
    }

    // MARK: GitHub

    /// `gh` and `gh auth login` are a program and a command, never translated.
    enum GitHub {
        static let enabled = Row(
            title: String(
                localized: "settings.github.enabled.title", defaultValue: "Dorobek dnia z GitHuba",
                comment: "Setting: show what the day produced on GitHub — work started and work landed"),
            description: String(
                localized: "settings.github.enabled.description",
                defaultValue: "Obok pigułki: ile rzeczy dziś zacząłeś i ile wylądowało na main. Korzysta z zalogowanego programu gh.",
                comment: "Setting description: beside the pill, how many things were started today and how many landed on main; uses the logged-in gh command-line tool. Keep 'main' and 'gh' as they are"))

        static let showLines = Row(
            title: String(
                localized: "settings.github.showLines.title", defaultValue: "Linie kodu",
                comment: "Setting: also show lines of code"),
            description: String(
                localized: "settings.github.showLines.description",
                defaultValue: "Dodane i usunięte linie w tym, co wylądowało.",
                comment: "Setting description: lines added and removed in the work that landed on main"))

        static let checking = String(
            localized: "settings.github.checking", defaultValue: "Sprawdzam gh…",
            comment: "Note: checking whether the gh command-line tool is installed and logged in")

        static let notInstalled = String(
            localized: "settings.github.notInstalled", defaultValue: "Nie znaleziono programu gh.",
            comment: "Warning: the gh command-line tool is not installed")

        static let howToInstall = String(
            localized: "settings.github.howToInstall", defaultValue: "Jak zainstalować",
            comment: "Button: open the gh install page in the browser")

        static let notLoggedIn = String(
            localized: "settings.github.notLoggedIn",
            defaultValue: "gh nie jest zalogowany. Uruchom w Terminalu: gh auth login",
            comment: "Warning: gh is installed but not logged in; run the command 'gh auth login' in Terminal. Keep the command as it is")

        static let checkAgain = String(
            localized: "settings.github.checkAgain", defaultValue: "Sprawdź ponownie",
            comment: "Button: check the gh command-line tool again")

        /// `%@` is the GitHub login, e.g. kedrzu.
        static func connected(as login: String) -> String {
            String(format: String(
                localized: "settings.github.connected", defaultValue: "Połączono jako %@.",
                comment: "Note: gh is logged in. %@ is the GitHub username"),
                login)
        }

        /// `%@` is what gh said, untranslated — its own first line of stderr,
        /// or an English sentence from `GitHubCLIStatus`.
        static func failed(_ message: String) -> String {
            String(format: String(
                localized: "settings.github.failed", defaultValue: "gh zgłosił błąd: %@",
                comment: "Error: running gh failed. %@ is gh's own message, in English"),
                message)
        }

        /// A list inside the GitHub card, so unlike `Exclusions` it needs its
        /// own heading: the card's title does not say what the rows are.
        enum Excluded {
            static let title = String(
                localized: "settings.github.excluded.title", defaultValue: "Wykluczone repozytoria",
                comment: "Heading of the list of GitHub repositories that do not count towards the day's output")
            static let caption = String(
                localized: "settings.github.excluded.caption",
                defaultValue: "Repozytoria, które nie liczą się do dorobku dnia — np. automatyczne kopie zapasowe.",
                comment: "Above the list of excluded GitHub repositories: their commits and pull requests do not count towards the day's output; e.g. a repository that backs itself up automatically")
            static let empty = String(
                localized: "settings.github.excluded.empty",
                defaultValue: "Żadne repozytorium nie jest wykluczone.",
                comment: "The list of excluded GitHub repositories is empty")
            static let add = String(
                localized: "settings.github.excluded.add", defaultValue: "Wyklucz repozytorium",
                comment: "Menu button: pick a GitHub repository to exclude from the day's output")
            static let none = String(
                localized: "settings.github.excluded.none", defaultValue: "Na razie brak repozytoriów",
                comment: "Disabled menu item: Elapse has not seen any GitHub repository yet, so there is nothing to exclude")
            static let remove = String(
                localized: "settings.github.excluded.remove", defaultValue: "Usuń",
                comment: "Button: take a GitHub repository off the excluded list")
        }
    }

    // MARK: Controls

    static let presets = String(
        localized: "settings.field.presets", defaultValue: "Typowe wartości",
        comment: "VoiceOver: the menu of suggested values beside a number field")

    static let increase = String(
        localized: "settings.stepper.increase", defaultValue: "Zwiększ",
        comment: "VoiceOver: the up step of a number field")

    static let decrease = String(
        localized: "settings.stepper.decrease", defaultValue: "Zmniejsz",
        comment: "VoiceOver: the down step of a number field")
}
