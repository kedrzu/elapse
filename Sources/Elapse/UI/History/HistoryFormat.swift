import Foundation

/// Every string the History page builds out of a number or a date.
///
/// Durations wear the pill's settled-total grammar — `5h 16m`, `54m` — because
/// nothing on this page is ticking but the one live session, and even that
/// reads as a total here. Clock times are `HH:mm` in every language: they sit
/// in a mono column that is exactly as wide as `00:00 – 00:00`.
struct HistoryFormat {

    let calendar: HistoryCalendar
    var locale: Locale = .current

    // MARK: Durations

    /// `5h 16m`, `54m`, `0m`. Never empty: an empty day still says so.
    static func duration(_ seconds: TimeInterval) -> String {
        let s = max(0, Int(seconds.rounded(.down)))
        let hours = s / 3600, minutes = (s % 3600) / 60
        if hours >= 1 { return String(format: "%dh %02dm", hours, minutes) }
        // A session under a minute still happened; `0m` would say it did not.
        return "\(s > 0 ? max(1, minutes) : 0)m"
    }

    /// The gap between sessions: `11 min` under an hour, `2h 55m` past it.
    static func gap(_ seconds: TimeInterval) -> String {
        guard seconds >= 3600 else {
            return "\(max(1, Int(seconds / 60))) \(SettingsStrings.Unit.minutes)"
        }
        return duration(seconds)
    }

    /// `45`, or `0.5` for a threshold typed with a decimal.
    static func minutes(_ value: Double) -> String {
        value.rounded() == value ? String(Int(value)) : String(format: "%.1f", value)
    }

    // MARK: Clock

    func clock(_ date: Date) -> String {
        formatter("HH:mm", template: false).string(from: date)
    }

    func range(_ session: WorkSession) -> String {
        "\(clock(session.start)) – \(session.isLive ? HistoryStrings.now : clock(session.end))"
    }

    func span(_ stats: DayStats) -> String {
        guard let first = stats.first, let last = stats.last else { return "—" }
        let end = stats.sessions.last?.isLive == true ? HistoryStrings.now : clock(last)
        return "\(clock(first)) – \(end)"
    }

    // MARK: Days

    /// `Poniedziałek, 21 września`.
    func title(for key: String) -> String {
        capitalisedFirst(formatter("EEEEdMMMM").string(from: calendar.noon(of: key)))
    }

    /// `2026 · trzy dni temu`.
    func subtitle(for key: String, today: String) -> String {
        let year = formatter("y").string(from: calendar.noon(of: key))
        let relative = RelativeDateTimeFormatter()
        relative.locale = locale
        relative.dateTimeStyle = .named
        relative.unitsStyle = .spellOut
        let days = calendar.days(from: today, to: key)
        return "\(year) · \(relative.localizedString(from: DateComponents(day: days)))"
    }

    /// `WRZESIEŃ 2026`.
    func monthTitle(_ month: HistoryCalendar.Month) -> String {
        formatter("LLLLy").string(from: calendar.noon(of: calendar.firstDay(of: month)))
            .uppercased(with: locale)
    }

    /// `WRZESIEŃ` — the calendar footer, where the year would be noise.
    func monthName(_ month: HistoryCalendar.Month) -> String {
        formatter("LLLL").string(from: calendar.noon(of: calendar.firstDay(of: month)))
            .uppercased(with: locale)
    }

    /// `PN`, `WT` — the shortest name the locale gives a weekday that is still
    /// more than one letter, because `P` would name two of them.
    func weekday(_ key: String) -> String {
        formatter("EEEEEE", template: false).string(from: calendar.noon(of: key))
            .uppercased(with: locale)
    }

    func dayNumber(_ key: String) -> String {
        String(Int(key.suffix(2)) ?? 0)
    }

    /// `21–27 WRZEŚNIA`. The full month: the abbreviated template comes out
    /// all digits in Polish (`21.09–27.09`), which reads as a date format
    /// rather than a week.
    func weekRange(_ keys: [String]) -> String {
        guard let first = keys.first, let last = keys.last else { return "" }
        let interval = DateIntervalFormatter()
        interval.locale = locale
        interval.timeZone = calendar.calendar.timeZone
        interval.dateTemplate = "dMMMM"
        return interval.string(from: calendar.noon(of: first), to: calendar.noon(of: last))
            .uppercased(with: locale)
    }

    /// Spoken form of a day, for VoiceOver on a calendar cell.
    func spokenDay(_ key: String) -> String {
        formatter("EEEEdMMMMy").string(from: calendar.noon(of: key))
    }

    // MARK: Plumbing

    private func formatter(_ pattern: String, template: Bool = true) -> DateFormatter {
        let f = DateFormatter()
        f.locale = locale
        f.timeZone = calendar.calendar.timeZone
        if template {
            f.setLocalizedDateFormatFromTemplate(pattern)
        } else {
            f.dateFormat = pattern
        }
        return f
    }

    private func capitalisedFirst(_ text: String) -> String {
        guard let first = text.first else { return text }
        return String(first).uppercased(with: locale) + text.dropFirst()
    }
}
