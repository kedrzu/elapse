import Foundation
import Testing
@testable import Elapse

private func at(_ d: Int, _ h: Int, _ m: Int, _ s: Int = 0) -> Date {
    Date.local(2026, 9, d, h, m, s)
}

private func started(_ date: Date) -> SessionEvent {
    SessionEvent(at: date, kind: .sessionStarted)
}

private func ended(_ date: Date, seconds: TimeInterval, reason: String = "break") -> SessionEvent {
    SessionEvent(at: date, kind: .sessionEnded, seconds: seconds, reason: reason)
}

@Suite("History: sessions from the event log")
struct SessionHistoryTests {

    @Test("A started and ended pair is one session, with the logged work as its length")
    func pairIsASession() {
        let sessions = SessionHistory.sessions(from: [
            started(at(21, 10, 0)),
            SessionEvent(at: at(21, 10, 20), kind: .breakStarted),
            SessionEvent(at: at(21, 10, 24), kind: .breakEnded, seconds: 240),
            ended(at(21, 10, 54), seconds: 50 * 60),
        ])
        #expect(sessions == [WorkSession(start: at(21, 10, 0), end: at(21, 10, 54), seconds: 50 * 60)])
    }

    /// Recovery writes a session's ending before the `appStarted` of the run
    /// doing the writing, so the file is not in timestamp order.
    @Test("Events are read in time order, not file order")
    func sortsByTime() {
        let sessions = SessionHistory.sessions(from: [
            SessionEvent(at: at(21, 11, 0), kind: .appStarted),
            ended(at(21, 10, 30), seconds: 1800, reason: "recovery"),
            started(at(21, 10, 0)),
        ])
        #expect(sessions.count == 1)
        #expect(sessions.first?.start == at(21, 10, 0))
    }

    /// The real log has one: a session started in the evening and a launch
    /// the next morning, with nothing in between to close it.
    @Test("A session nobody closed ends where the log last heard of it")
    func orphanEndsAtLastEvent() {
        let sessions = SessionHistory.sessions(from: [
            started(at(23, 21, 45)),
            SessionEvent(at: at(23, 21, 57), kind: .breakStarted),
            SessionEvent(at: at(23, 21, 59), kind: .breakEnded, seconds: 120),
            SessionEvent(at: at(24, 10, 41), kind: .appStarted),
            started(at(24, 10, 41)),
            ended(at(24, 11, 0), seconds: 19 * 60),
        ])
        #expect(sessions.count == 2)
        #expect(sessions[0].start == at(23, 21, 45))
        #expect(sessions[0].end == at(23, 21, 59))
        #expect(sessions[1].start == at(24, 10, 41))
    }

    @Test("A launch is not evidence of when a lost session ended")
    func appStartedDoesNotCloseAnything() {
        let sessions = SessionHistory.sessions(from: [
            started(at(21, 10, 0)),
            SessionEvent(at: at(21, 10, 30), kind: .appStopped, reason: "clean"),
            SessionEvent(at: at(21, 10, 31), kind: .appStarted),
            ended(at(21, 11, 0), seconds: 3600),
        ])
        #expect(sessions == [WorkSession(start: at(21, 10, 0), end: at(21, 11, 0), seconds: 3600)])
    }

    @Test("A session under a minute is noise and is left out")
    func shortSessionsDropped() {
        let sessions = SessionHistory.sessions(from: [
            started(at(21, 14, 18)),
            ended(at(21, 14, 18, 40), seconds: 40),
        ])
        #expect(sessions.isEmpty)
    }

    @Test("Logged work longer than its own span is cut to the span")
    func workNeverExceedsSpan() throws {
        let sessions = SessionHistory.sessions(from: [
            started(at(19, 12, 15)),
            ended(at(19, 12, 29), seconds: 78 * 60),
        ])
        let seconds = try #require(sessions.first?.seconds)
        #expect(abs(seconds - 840) < 0.001)
    }

    @Test("An ending whose start was rotated away is put back from its length")
    func endingWithoutStart() {
        let sessions = SessionHistory.sessions(from: [ended(at(21, 10, 0), seconds: 1200)])
        #expect(sessions == [WorkSession(start: at(21, 9, 40), end: at(21, 10, 0), seconds: 1200)])
    }

    @Test("The engine's running session replaces the log's open one")
    func liveReplacesOpen() {
        let live = WorkSession(start: at(24, 10, 0), end: at(24, 10, 30), seconds: 1700, isLive: true)
        let sessions = SessionHistory.sessions(from: [started(at(24, 10, 0))], live: live)
        #expect(sessions == [live])
    }

    /// 2026-09-24, 18:43: a session with two pauses in it showed up twice —
    /// `18:43 – 18:52` closed, and `18:43 – teraz` running. The log had read
    /// the start back without its fraction, and the engine had not.
    @Test("The live session is the log's open one even after the log dropped the fraction")
    func liveMatchesTruncatedStart() throws {
        let exact = at(24, 18, 43, 53).addingTimeInterval(0.7)
        let written = [
            started(exact),
            SessionEvent(at: at(24, 18, 48, 16), kind: .breakStarted),
            SessionEvent(at: at(24, 18, 52, 11), kind: .breakEnded, seconds: 235),
        ]
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        let read = try decoder.decode([SessionEvent].self, from: encoder.encode(written))
        #expect(read[0].at != exact)

        let live = WorkSession(start: exact, end: at(24, 18, 55), seconds: 7 * 60, isLive: true)
        #expect(SessionHistory.sessions(from: read, live: live) == [live])
    }

    @Test("A live session with a different start leaves the lost one closed, not dropped")
    func liveAfterOrphan() {
        let live = WorkSession(start: at(24, 10, 0), end: at(24, 10, 30), seconds: 1800, isLive: true)
        let sessions = SessionHistory.sessions(from: [
            started(at(23, 20, 0)),
            SessionEvent(at: at(23, 20, 40), kind: .breakStarted),
        ], live: live)
        #expect(sessions.count == 2)
        #expect(sessions[0].end == at(23, 20, 40))
        #expect(sessions[1] == live)
    }

    @Test("A session belongs to the logical day it started in")
    func groupedByStart() {
        let boundary = DayBoundary(dayStartHour: 4, wallClock: FixedWallClock(at(24, 12, 0)))
        let sessions = [
            WorkSession(start: at(22, 3, 30), end: at(22, 4, 30), seconds: 3600),
            WorkSession(start: at(22, 23, 30), end: at(23, 0, 30), seconds: 3600),
        ]
        let days = SessionHistory.byDay(sessions, boundary: boundary)
        #expect(days["2026-09-21"]?.count == 1)
        #expect(days["2026-09-22"]?.count == 1)
    }
}

@Suite("History: a day's numbers")
struct DayStatsTests {

    private let stats = DayStats(sessions: [
        WorkSession(start: at(21, 11, 59), end: at(21, 12, 56), seconds: 57 * 60),
        WorkSession(start: at(21, 10, 0), end: at(21, 10, 54), seconds: 54 * 60),
        WorkSession(start: at(21, 11, 5), end: at(21, 11, 49), seconds: 44 * 60),
    ], threshold: 45 * 60)

    @Test("Totals, counts and extremes")
    func numbers() {
        #expect(stats.total == 9300)
        #expect(stats.count == 3)
        #expect(stats.overThreshold == 2)
        #expect(stats.longest == 3420)
        #expect(stats.first == at(21, 10, 0))
        #expect(stats.last == at(21, 12, 56))
    }

    @Test("The list puts each gap between the sessions it separates, in time order")
    func entries() {
        let s = stats.sessions
        let expected: [DayStats.Entry] = [.session(s[0]), .gap(660), .session(s[1]), .gap(600), .session(s[2])]
        #expect(stats.entries == expected)
    }

    @Test("An empty day is zeros, not a crash")
    func empty() {
        let none = DayStats(sessions: [], threshold: 2700)
        #expect(none.total == 0)
        #expect(none.average == 0)
        #expect(none.first == nil)
        #expect(none.entries.isEmpty)
    }
}

@Suite("History: calendar arithmetic")
struct HistoryCalendarTests {

    private let calendar = HistoryCalendar(
        boundary: DayBoundary(dayStartHour: 4, wallClock: FixedWallClock(at(24, 2, 0))),
        firstWeekday: 2)

    @Test("Before the day starts, today is still yesterday")
    func todayFollowsTheBoundary() {
        #expect(calendar.todayKey == "2026-09-23")
    }

    @Test("Weeks start on the locale's first weekday and pad the month with its neighbours")
    func monthGrid() {
        let weeks = calendar.weeks(of: .init(year: 2026, month: 9))
        #expect(weeks.count == 5)
        #expect(weeks.first?.first == "2026-08-31")
        #expect(weeks.last?.last == "2026-10-04")
        #expect(weeks.allSatisfy { $0.count == 7 })
    }

    @Test("Shifting crosses month and year ends")
    func shifting() {
        #expect(calendar.shift("2026-09-30", days: 1) == "2026-10-01")
        #expect(calendar.shift("2026-01-01", days: -1) == "2025-12-31")
        #expect(calendar.shift(.init(year: 2026, month: 12), by: 1) == .init(year: 2027, month: 1))
        #expect(calendar.days(from: "2026-09-24", to: "2026-09-21") == -3)
    }

    @Test("The week of a Sunday starts the Monday before")
    func weekOfSunday() {
        #expect(calendar.week(containing: "2026-09-27").first == "2026-09-21")
    }

    /// Spring forward: 29 March 2026 in Warsaw has 23 hours.
    @Test("Hours on the axis are wall-clock hours even across a DST change")
    func hoursAcrossDST() {
        let hour = calendar.hour(of: Date.local(2026, 3, 29, 10, 0), on: "2026-03-29")
        #expect(hour == 10)
    }

    @Test("A session after midnight sits past 24 on its logical day's axis")
    func afterMidnight() {
        #expect(calendar.hour(of: at(22, 1, 30), on: "2026-09-21") == 25.5)
    }
}

@Suite("History: calendar tint")
struct DayIntensityTests {

    @Test("Four steps, saturating at six hours")
    func steps() {
        #expect(DayIntensity.level(for: 0) == 0)
        #expect(DayIntensity.level(for: 30) == 0)
        #expect(DayIntensity.level(for: 48 * 60) == 1)
        #expect(DayIntensity.level(for: 3 * 3600) == 2)
        #expect(DayIntensity.level(for: 5 * 3600) == 3)
        #expect(DayIntensity.level(for: 9 * 3600) == 4)
    }
}
