import Foundation

/// One session as History draws it: when it ran and how much of it was work.
///
/// `end - start` and `seconds` are deliberately two numbers. A pause freezes the
/// counter without ending the session, so a session that ran from 10:00 to
/// 10:54 with a four-minute pause in the middle is fifty minutes of work spread
/// over fifty-four minutes of clock. The timeline draws the span; every total
/// adds the work.
struct WorkSession: Equatable, Sendable {
    var start: Date
    var end: Date
    var seconds: TimeInterval
    /// The session running right now, drawn from the engine rather than the log.
    var isLive = false
}

/// Rebuilds sessions from the event log.
///
/// The log was written to survive restarts, not to be read back as a diary, so
/// this is tolerant rather than strict. It has to be: a crash or a reboot across
/// the day boundary leaves a `sessionStarted` that nothing ever closes, and a
/// recovery launch writes its `sessionEnded` before the `appStarted` of the run
/// doing the writing.
enum SessionHistory {

    /// Every session in the log, oldest first.
    ///
    /// - Parameter live: the session the engine is counting right now, if any.
    ///   It replaces whatever the log says about its own still-open session —
    ///   the log only knows when that session began.
    static func sessions(from events: [SessionEvent],
                         live: WorkSession? = nil) -> [WorkSession] {
        // Chronological, with the append order kept for ties: a `breakStarted`
        // and the `sessionEnded` it caused share a timestamp, and so do a
        // `breakEnded` and the `sessionStarted` it opened.
        let ordered = events.enumerated()
            .sorted { ($0.element.at, $0.offset) < ($1.element.at, $1.offset) }
            .map(\.element)

        var result: [WorkSession] = []
        var openStart: Date?
        /// The last thing the log saw happen after the open session began —
        /// the best available guess at when a session nobody closed stopped.
        var lastSeen: Date?

        func closeOrphan() {
            guard let start = openStart else { return }
            let end = max(start, lastSeen ?? start)
            if end > start {
                result.append(WorkSession(start: start, end: end,
                                          seconds: end.timeIntervalSince(start)))
            }
            openStart = nil
        }

        for event in ordered {
            switch event.kind {
            case .sessionStarted:
                // A second start with the first still open: the first was lost
                // to a crash or a reboot. It ends where the log last heard of it.
                closeOrphan()
                openStart = event.at
                lastSeen = event.at
            case .sessionEnded:
                let seconds = max(0, event.seconds ?? 0)
                if let start = openStart {
                    // Work never exceeds the clock it ran on. The earliest logs
                    // say otherwise in places, and a bar longer than its own
                    // span would be a second, contradicting drawing of it.
                    let span = max(0, event.at.timeIntervalSince(start))
                    result.append(WorkSession(start: start, end: max(start, event.at),
                                              seconds: seconds > 0 ? min(seconds, span) : span))
                } else if seconds > 0 {
                    // Its start has been rotated away, or was never written.
                    // The length is known, so the start can be put back.
                    result.append(WorkSession(start: event.at.addingTimeInterval(-seconds),
                                              end: event.at, seconds: seconds))
                }
                openStart = nil
                lastSeen = nil
            case .appStarted:
                // Deliberately not evidence of anything: a clean restart keeps
                // the session going, and a launch after a crash is exactly the
                // moment that says nothing about when the lost session ended.
                break
            case .appStopped, .breakStarted, .breakEnded, .dayRolled:
                if openStart != nil { lastSeen = event.at }
            }
        }

        if let live {
            // The engine's session is the log's open one, seen from inside. An
            // open one with a different start was lost before this run began.
            if let start = openStart, sameSecond(start, live.start) { openStart = nil } else { closeOrphan() }
            result.append(live)
        } else {
            closeOrphan()
        }
        return result.filter { $0.isLive || $0.seconds >= minimumSession }
    }

    /// Below this a session is noise — a keypress on the way past the desk
    /// that the engine dutifully opened and closed — and counting it would
    /// make `SESSIONS` a number nobody recognises.
    static let minimumSession: TimeInterval = 60

    /// Whether two instants are one as far as the log can tell.
    ///
    /// The log writes whole seconds and drops the fraction, so a start read
    /// back from disk is never `==` the engine's own copy of it unless that
    /// copy was whole to begin with. Exact equality here once turned every
    /// live session with a pause in it into two: the log's copy, closed at the
    /// pause as if lost, and the engine's, running on beside it.
    static func sameSecond(_ a: Date, _ b: Date) -> Bool {
        floor(a.timeIntervalSince1970) == floor(b.timeIntervalSince1970)
    }

    /// Sessions grouped by the logical day they *started* in.
    ///
    /// A session that runs across the day boundary stays whole on its first
    /// day. The engine splits the daily total at the boundary, but a list of
    /// sessions that cut one in half would show two sessions nobody took.
    static func byDay(_ sessions: [WorkSession],
                      boundary: DayBoundary) -> [String: [WorkSession]] {
        Dictionary(grouping: sessions) { boundary.dayKey(for: $0.start) }
    }
}

/// The numbers at the top of a day.
struct DayStats: Equatable, Sendable {

    let sessions: [WorkSession]
    /// The pill's own threshold: a session at least this long is one the pill
    /// showed itself for.
    let threshold: TimeInterval

    init(sessions: [WorkSession], threshold: TimeInterval) {
        self.sessions = sessions.sorted { $0.start < $1.start }
        self.threshold = threshold
    }

    var total: TimeInterval { sessions.reduce(0) { $0 + $1.seconds } }
    var count: Int { sessions.count }
    var overThreshold: Int { sessions.filter { isLong($0) }.count }
    var longest: TimeInterval { sessions.map(\.seconds).max() ?? 0 }
    var average: TimeInterval { count > 0 ? total / Double(count) : 0 }
    var first: Date? { sessions.first?.start }
    var last: Date? { sessions.map(\.end).max() }

    func isLong(_ session: WorkSession) -> Bool { session.seconds >= threshold }

    /// The session list as the card reads it: each session, and the gap before
    /// the next one.
    enum Entry: Equatable, Sendable {
        case session(WorkSession)
        case gap(TimeInterval)
    }

    var entries: [Entry] {
        var out: [Entry] = []
        for (index, session) in sessions.enumerated() {
            if index > 0 {
                let gap = session.start.timeIntervalSince(sessions[index - 1].end)
                if gap >= 60 { out.append(.gap(gap)) }
            }
            out.append(.session(session))
        }
        return out
    }
}

/// Calendar arithmetic over logical days, keyed the way `DayBoundary` keys them.
///
/// A key is a calendar date, and the logical day it names starts at
/// `dayStartHour` on that date. Everything here works on the date and leaves
/// the hour to `DayBoundary` — the calendar grid, the week strip and the
/// previous/next buttons all move in whole dates.
struct HistoryCalendar: Sendable {

    var boundary: DayBoundary
    var calendar: Calendar

    init(boundary: DayBoundary, firstWeekday: Int = Calendar.current.firstWeekday) {
        self.boundary = boundary
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = boundary.wallClock.timeZone
        calendar.firstWeekday = firstWeekday
        self.calendar = calendar
    }

    var todayKey: String { boundary.dayKey(for: boundary.wallClock.now()) }

    /// Local midnight of the key's date. The logical day starts
    /// `dayStartHour` hours later.
    func midnight(of key: String) -> Date {
        let parts = key.split(separator: "-").compactMap { Int($0) }
        guard parts.count == 3 else { return boundary.wallClock.now() }
        return calendar.date(from: DateComponents(year: parts[0], month: parts[1], day: parts[2]))
            ?? boundary.wallClock.now()
    }

    /// Noon of the key's date: a moment safely inside it for any formatter,
    /// whatever daylight saving did to the night before.
    func noon(of key: String) -> Date {
        midnight(of: key).addingTimeInterval(12 * 3600)
    }

    func key(for date: Date) -> String {
        let parts = calendar.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }

    func shift(_ key: String, days: Int) -> String {
        guard let date = calendar.date(byAdding: .day, value: days, to: noon(of: key)) else { return key }
        return self.key(for: date)
    }

    /// Whole days from `from` to `to`, negative when `to` is earlier.
    func days(from: String, to: String) -> Int {
        calendar.dateComponents([.day], from: noon(of: from), to: noon(of: to)).day ?? 0
    }

    /// The wall-clock hour of `date`, counted from the key's date — past 24
    /// for a session that ran on after midnight, which on a logical day it may.
    ///
    /// Read off the clock face rather than measured from midnight: on the day
    /// daylight saving starts, ten o'clock is nine hours after midnight, and the
    /// axis labelled `10` has to put it under the `10`.
    func hour(of date: Date, on key: String) -> Double {
        let parts = calendar.dateComponents([.hour, .minute, .second], from: date)
        let hour = Double(parts.hour ?? 0) + Double(parts.minute ?? 0) / 60 + Double(parts.second ?? 0) / 3600
        return Double(days(from: key, to: self.key(for: date))) * 24 + hour
    }

    // MARK: Month

    struct Month: Equatable, Hashable, Sendable {
        var year: Int
        var month: Int
    }

    func month(of key: String) -> Month {
        let parts = calendar.dateComponents([.year, .month], from: noon(of: key))
        return Month(year: parts.year ?? 2000, month: parts.month ?? 1)
    }

    func shift(_ month: Month, by months: Int) -> Month {
        let first = calendar.date(from: DateComponents(year: month.year, month: month.month, day: 15))
        guard let first, let moved = calendar.date(byAdding: .month, value: months, to: first) else { return month }
        let parts = calendar.dateComponents([.year, .month], from: moved)
        return Month(year: parts.year ?? month.year, month: parts.month ?? month.month)
    }

    func firstDay(of month: Month) -> String {
        String(format: "%04d-%02d-01", month.year, month.month)
    }

    /// Every date in the month, in order.
    func days(in month: Month) -> [String] {
        let first = firstDay(of: month)
        let count = calendar.range(of: .day, in: .month, for: noon(of: first))?.count ?? 30
        return (0..<count).map { shift(first, days: $0) }
    }

    /// The month as the grid shows it: whole weeks, starting on the locale's
    /// first weekday, padded with the neighbouring months' dates.
    func weeks(of month: Month) -> [[String]] {
        let days = days(in: month)
        guard let first = days.first, let last = days.last else { return [] }
        let start = weekStart(of: first)
        let end = shift(weekStart(of: last), days: 6)
        let count = self.days(from: start, to: end) + 1
        let all = (0..<count).map { shift(start, days: $0) }
        return stride(from: 0, to: all.count, by: 7).map { Array(all[$0..<min($0 + 7, all.count)]) }
    }

    // MARK: Week

    func weekStart(of key: String) -> String {
        let weekday = calendar.component(.weekday, from: noon(of: key))
        let back = (weekday - calendar.firstWeekday + 7) % 7
        return shift(key, days: -back)
    }

    func week(containing key: String) -> [String] {
        let start = weekStart(of: key)
        return (0..<7).map { shift(start, days: $0) }
    }
}

/// How strongly a calendar cell is tinted: four steps of amber over nothing.
///
/// Steps rather than a continuous ramp, because a ramp makes five hours and
/// five and a half look like two different days, and they are not. Six hours
/// saturates: past that, the calendar has made its point.
enum DayIntensity {
    static let steps: [TimeInterval] = [1, 2 * 3600, 4 * 3600, 6 * 3600]

    static func level(for seconds: TimeInterval) -> Int {
        guard seconds >= 60 else { return 0 }
        return steps.lastIndex { seconds >= $0 }.map { $0 + 1 } ?? 0
    }
}
