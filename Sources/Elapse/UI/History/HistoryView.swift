import AppKit
import SwiftUI

/// The History page: one day on top, the context for it underneath.
///
/// The day's numbers and its timeline are the first thing on the page because
/// they answer the question the page is opened for — how did the day go.
/// Underneath, the calendar and the week put that day among its neighbours, and
/// the list says what the timeline drew, session by session, with the breaks
/// between them.
struct HistoryView: View {

    let model: HistoryModel
    /// Set by the window from its own width. One column hides the week and the
    /// two least important numbers of the day rather than squeezing them.
    let twoColumns: Bool

    private var format: HistoryFormat { HistoryFormat(calendar: model.calendar) }

    var body: some View {
        let format = self.format
        let stats = model.selected

        ScrollView {
            VStack(alignment: .leading, spacing: WindowMetrics.cardSpacing) {
                header(format)

                DayCard(stats: stats,
                        day: model.selectedDay,
                        calendar: model.calendar,
                        format: format,
                        thresholdMinutes: model.thresholdMinutes,
                        compact: !twoColumns)

                if twoColumns {
                    HStack(alignment: .top, spacing: WindowMetrics.cardSpacing) {
                        VStack(spacing: WindowMetrics.cardSpacing) {
                            CalendarCard(model: model, format: format)
                            WeekCard(model: model, format: format)
                        }
                        .frame(width: HistoryMetrics.sideColumn)

                        SessionsCard(stats: stats, format: format,
                                     thresholdMinutes: model.thresholdMinutes)
                    }
                } else {
                    CalendarCard(model: model, format: format)
                    SessionsCard(stats: stats, format: format,
                                 thresholdMinutes: model.thresholdMinutes)
                }
            }
            .padding(WindowMetrics.pagePadding)
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    private func header(_ format: HistoryFormat) -> some View {
        PageHeader(title: format.title(for: model.selectedDay),
                   subtitle: format.subtitle(for: model.selectedDay, today: model.today)) {
            HStack(spacing: 6) {
                IconButton(icon: "chevron-left", label: HistoryStrings.previousDay) {
                    model.step(days: -1)
                }
                IconButton(icon: "chevron-right", label: HistoryStrings.nextDay) {
                    model.step(days: 1)
                }
                .disabled(model.isOnToday)
                Button(HistoryStrings.today) { model.goToToday() }
                    .buttonStyle(SettingsButtonStyle())
                    .disabled(model.isOnToday)
            }
        }
    }
}

enum HistoryMetrics {
    /// The calendar and the week, side by side with the list.
    static let sideColumn: CGFloat = 400
    static let timelineHeight: CGFloat = 30
    static let timelineBar: CGFloat = 20
    /// The hours the timeline always shows, whatever the day held. A day that
    /// ran outside them stretches the axis; it never shrinks below them, so two
    /// days side by side put the same hour in the same place.
    static let firstHour = 9
    static let lastHour = 23
}

// MARK: - Day

/// The numbers of one day, and the day drawn as a line.
struct DayCard: View {

    let stats: DayStats
    let day: String
    let calendar: HistoryCalendar
    let format: HistoryFormat
    let thresholdMinutes: Double
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            numbers
            DayTimeline(stats: stats, day: day, calendar: calendar,
                        thresholdMinutes: thresholdMinutes)
        }
        .cardChrome()
    }

    private var numbers: some View {
        let empty = stats.count == 0
        let minutes = HistoryFormat.minutes(thresholdMinutes)

        return HStack(alignment: .bottom, spacing: 22) {
            Stat(label: HistoryStrings.Stat.work, value: HistoryFormat.duration(stats.total), primary: true)
            StatRule()
            Stat(label: HistoryStrings.Stat.sessions, value: "\(stats.count)")
            StatRule()
            Stat(label: HistoryStrings.Stat.overThreshold(minutes), value: "\(stats.overThreshold)")
            StatRule()
            Stat(label: HistoryStrings.Stat.longest,
                 value: empty ? "—" : HistoryFormat.duration(stats.longest))
            if !compact {
                StatRule()
                Stat(label: HistoryStrings.Stat.average,
                     value: empty ? "—" : HistoryFormat.duration(stats.average.rounded()))
                StatRule()
                Stat(label: HistoryStrings.Stat.span, value: format.span(stats))
            }
            Spacer(minLength: 0)
        }
        .padding(EdgeInsets(top: 18, leading: 14, bottom: 16, trailing: 14))
    }
}

/// A caption over a number. The day's total is the one primary figure on the
/// page and the only one drawn large.
struct Stat: View {
    let label: String
    let value: String
    var primary = false

    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            CaptionLabel(text: label)
            Text(value)
                .font(primary ? SettingsFonts.mono(24) : SettingsFonts.mono(14, weight: .regular))
                .tracking(-0.3)
                .foregroundStyle(primary ? SettingsPalette.onGlass : SettingsPalette.onGlass2)
                .lineLimit(1)
                .fixedSize()
        }
        .accessibilityElement(children: .combine)
    }
}

private struct StatRule: View {
    var body: some View {
        Rectangle().fill(WindowPalette.rule).frame(width: 1, height: 34)
    }
}

/// The day on one line: each session a block where it happened on the clock,
/// solid when it ran long enough for the pill to show itself.
struct DayTimeline: View {

    let stats: DayStats
    let day: String
    let calendar: HistoryCalendar
    let thresholdMinutes: Double

    var body: some View {
        let (lower, upper) = hourRange
        let span = Double(upper - lower)
        let inner = Array((lower + 1)..<upper)

        VStack(alignment: .leading, spacing: 7) {
            GeometryReader { geometry in
                let width = geometry.size.width
                let x = { (hour: Double) in CGFloat((hour - Double(lower)) / span) * width }

                ZStack(alignment: .topLeading) {
                    RoundedRectangle(cornerRadius: 6, style: .continuous)
                        .fill(Color(white: 1, opacity: 0.03))

                    ForEach(inner, id: \.self) { hour in
                        Rectangle()
                            .fill(Color(white: 1, opacity: 0.043))
                            .frame(width: 1, height: HistoryMetrics.timelineHeight)
                            .offset(x: x(Double(hour)))
                    }

                    ForEach(Array(stats.sessions.enumerated()), id: \.offset) { _, session in
                        let start = x(calendar.hour(of: session.start, on: day))
                        let end = x(calendar.hour(of: session.end, on: day))
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(SettingsPalette.accent.opacity(stats.isLong(session) ? 1 : 0.4))
                            .frame(width: max(3, end - start), height: HistoryMetrics.timelineBar)
                            .offset(x: start,
                                    y: (HistoryMetrics.timelineHeight - HistoryMetrics.timelineBar) / 2)
                    }
                }
            }
            .frame(height: HistoryMetrics.timelineHeight)
            .accessibilityHidden(true)

            GeometryReader { geometry in
                ForEach(inner, id: \.self) { hour in
                    Text(String(hour % 24))
                        .font(SettingsFonts.mono(9, weight: .regular))
                        .foregroundStyle(SettingsPalette.onGlass3)
                        .frame(width: 24)
                        .position(x: CGFloat(Double(hour - lower) / span) * geometry.size.width, y: 5)
                }
            }
            .frame(height: 10)
            .accessibilityHidden(true)

            legend
                .padding(.top, 6)
        }
        .padding(EdgeInsets(top: 4, leading: 14, bottom: 14, trailing: 14))
    }

    private var hourRange: (Int, Int) {
        let starts = stats.sessions.map { calendar.hour(of: $0.start, on: day) }
        let ends = stats.sessions.map { calendar.hour(of: $0.end, on: day) }
        let lower = min(HistoryMetrics.firstHour, Int((starts.min() ?? 24).rounded(.down)))
        let upper = max(HistoryMetrics.lastHour, Int((ends.max() ?? 0).rounded(.up)))
        return (max(0, lower), max(upper, lower + 1))
    }

    private var legend: some View {
        HStack(spacing: 16) {
            key(opacity: 1, text: HistoryStrings.legendLong(HistoryFormat.minutes(thresholdMinutes)))
            key(opacity: 0.4, text: HistoryStrings.legendShort)
        }
    }

    private func key(opacity: Double, text: String) -> some View {
        HStack(spacing: 6) {
            RoundedRectangle(cornerRadius: 2, style: .continuous)
                .fill(SettingsPalette.accent.opacity(opacity))
                .frame(width: 10, height: 6)
            Text(text)
                .font(.system(size: 10))
                .foregroundStyle(SettingsPalette.onGlass3)
        }
    }
}
