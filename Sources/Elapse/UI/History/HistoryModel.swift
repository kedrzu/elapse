import Foundation
import Observation

/// Everything the History page reads: sessions by day, the day on screen and
/// the month the calendar shows.
///
/// Built from the event log once, when the window opens, and then kept current
/// by the events themselves and by the engine's live session — reading the log
/// on every tick would parse the whole file once a second for a clock.
@MainActor
@Observable
final class HistoryModel {

    private(set) var calendar: HistoryCalendar
    /// The pill's threshold, in engine seconds — what makes a session "long".
    private(set) var threshold: TimeInterval
    /// The same threshold as the user typed it, for labels. Differs from
    /// `threshold / 60` only under `ELAPSE_FAST`.
    private(set) var thresholdMinutes: Double

    private(set) var days: [String: [WorkSession]] = [:]
    private(set) var today: String
    private(set) var selectedDay: String
    var month: HistoryCalendar.Month

    @ObservationIgnored private let loadEvents: @MainActor () -> [SessionEvent]
    @ObservationIgnored private var events: [SessionEvent] = []
    @ObservationIgnored private var live: WorkSession?

    init(calendar: HistoryCalendar,
         threshold: TimeInterval,
         thresholdMinutes: Double,
         loadEvents: @escaping @MainActor () -> [SessionEvent]) {
        self.calendar = calendar
        self.threshold = threshold
        self.thresholdMinutes = thresholdMinutes
        self.loadEvents = loadEvents
        let today = calendar.todayKey
        self.today = today
        self.selectedDay = today
        self.month = calendar.month(of: today)
    }

    // MARK: Feeding

    /// Re-reads the whole log. Once per opening of the window.
    func reload() {
        events = loadEvents()
        rebuild()
    }

    /// One more line of the log, as it is written.
    func record(_ event: SessionEvent) {
        events.append(event)
        rebuild()
    }

    /// The engine's running session, or `nil` between sessions.
    ///
    /// The same session ticking on is patched in place; a different one — or
    /// none — means the day's list changed shape and is rebuilt.
    func setLive(_ session: WorkSession?) {
        refreshToday()
        if let session, let current = live, current.start == session.start {
            let key = calendar.boundary.dayKey(for: session.start)
            if var list = days[key], let index = list.lastIndex(where: \.isLive) {
                live = session
                list[index] = session
                days[key] = list
                return
            }
        }
        guard session != live else { return }
        live = session
        rebuild()
    }

    /// The day boundary moved, or the threshold did.
    func configure(calendar: HistoryCalendar, threshold: TimeInterval, thresholdMinutes: Double) {
        let boundaryMoved = calendar.boundary.dayStartHour != self.calendar.boundary.dayStartHour
        self.calendar = calendar
        self.threshold = threshold
        self.thresholdMinutes = thresholdMinutes
        if boundaryMoved {
            rebuild()
            refreshToday()
        }
    }

    private func rebuild() {
        let sessions = SessionHistory.sessions(from: events, live: live)
        days = SessionHistory.byDay(sessions, boundary: calendar.boundary)
    }

    /// Follows the day boundary: a page left on today stays on today.
    private func refreshToday() {
        let now = calendar.todayKey
        guard now != today else { return }
        let wasOnToday = selectedDay == today
        today = now
        if wasOnToday { select(now) }
    }

    // MARK: Reading

    func stats(for key: String) -> DayStats {
        DayStats(sessions: days[key] ?? [], threshold: threshold)
    }

    func total(for key: String) -> TimeInterval {
        (days[key] ?? []).reduce(0) { $0 + $1.seconds }
    }

    var selected: DayStats { stats(for: selectedDay) }

    var isOnToday: Bool { selectedDay == today }

    /// Month total, and the average over the days that had any work at all — a
    /// weekend of nothing is not a day the average should be diluted by.
    func monthSummary(_ month: HistoryCalendar.Month) -> (total: TimeInterval, perDay: TimeInterval) {
        let totals = calendar.days(in: month).map(total(for:)).filter { $0 >= 60 }
        let sum = totals.reduce(0, +)
        return (sum, totals.isEmpty ? 0 : sum / Double(totals.count))
    }

    // MARK: Moving

    func select(_ key: String) {
        guard key <= today else { return }
        selectedDay = key
        month = calendar.month(of: key)
    }

    func step(days offset: Int) {
        select(calendar.shift(selectedDay, days: offset))
    }

    func goToToday() {
        refreshToday()
        select(today)
    }

    func showMonth(offset: Int) {
        month = calendar.shift(month, by: offset)
    }

    var canShowNextMonth: Bool {
        calendar.firstDay(of: calendar.shift(month, by: 1)) <= today
    }
}
