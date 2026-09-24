import AppKit
import SwiftUI

// MARK: - Calendar

/// A month, each day tinted by how much work it held.
///
/// Four steps of amber rather than a ramp — see `DayIntensity`. The day on
/// screen wears the accent's edge, today a dot, and days that have not
/// happened yet are drawn but cannot be picked.
struct CalendarCard: View {

    let model: HistoryModel
    let format: HistoryFormat

    /// `$elevated` at the four steps of `DayIntensity`, read off `design.pen`.
    static let fills: [Double] = [0, 0.08, 0.15, 0.24, 0.36]

    var body: some View {
        let month = model.month
        let weeks = model.calendar.weeks(of: month)

        Card(icon: "calendar", title: format.monthTitle(month)) {
            HStack(spacing: 6) {
                IconButton(icon: "chevron-left", label: HistoryStrings.previousMonth) {
                    model.showMonth(offset: -1)
                }
                IconButton(icon: "chevron-right", label: HistoryStrings.nextMonth) {
                    model.showMonth(offset: 1)
                }
                .disabled(!model.canShowNextMonth)
            }
        } content: {
            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(weeks.first ?? [], id: \.self) { key in
                        CaptionLabel(text: format.weekday(key))
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(.leading, 7)
                    }
                }
                .padding(.bottom, 2)
                .accessibilityHidden(true)

                ForEach(weeks, id: \.self) { week in
                    HStack(spacing: 4) {
                        ForEach(week, id: \.self) { key in
                            cell(key, inMonth: model.calendar.month(of: key) == month)
                        }
                    }
                }
            }
            .padding(EdgeInsets(top: 14, leading: 14, bottom: 12, trailing: 14))

            footer(month)
        }
    }

    private func cell(_ key: String, inMonth: Bool) -> some View {
        let future = key > model.today
        let total = model.total(for: key)
        let level = inMonth && !future ? DayIntensity.level(for: total) : 0
        let selected = key == model.selectedDay
        let dim = !inMonth || future

        return Button { model.select(key) } label: {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) {
                    Text(format.dayNumber(key))
                        .font(SettingsFonts.mono(10.5, weight: .regular))
                        .foregroundStyle(dim ? Color(white: 1, opacity: 0.2) : SettingsPalette.onGlass)
                    Spacer(minLength: 0)
                    if key == model.today {
                        Circle().fill(SettingsPalette.accent).frame(width: 5, height: 5)
                    }
                }
                Spacer(minLength: 0)
                if level > 0 {
                    Text(HistoryFormat.duration(total))
                        .font(SettingsFonts.mono(9, weight: .regular))
                        .foregroundStyle(SettingsPalette.onGlass2)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                }
            }
            .padding(EdgeInsets(top: 6, leading: 7, bottom: 6, trailing: 6))
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(SettingsPalette.accent.opacity(Self.fills[level]),
                        in: .rect(cornerRadius: 7, style: .continuous))
            .overlay {
                if selected {
                    RoundedRectangle(cornerRadius: 7, style: .continuous)
                        .strokeBorder(SettingsPalette.accent, lineWidth: 1.5)
                }
            }
            .contentShape(.rect(cornerRadius: 7, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(format.spokenDay(key))
        .accessibilityValue(level > 0 ? HistoryFormat.duration(total) : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    private func footer(_ month: HistoryCalendar.Month) -> some View {
        let summary = model.monthSummary(month)
        return HStack(alignment: .bottom, spacing: 22) {
            FooterStat(label: format.monthName(month), value: HistoryFormat.duration(summary.total))
            FooterStat(label: HistoryStrings.perDay, value: HistoryFormat.duration(summary.perDay))
            Spacer(minLength: 0)
            HStack(spacing: 3) {
                Text("0")
                    .padding(.trailing, 2)
                ForEach(0..<Self.fills.count, id: \.self) { level in
                    RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                        .fill(SettingsPalette.accent.opacity(Self.fills[level]))
                        .overlay {
                            if level == 0 {
                                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                                    .strokeBorder(WindowPalette.rule, lineWidth: 1)
                            }
                        }
                        .frame(width: 10, height: 10)
                }
                Text("6h+")
                    .padding(.leading, 2)
            }
            .font(SettingsFonts.mono(9, weight: .regular))
            .foregroundStyle(SettingsPalette.onGlass3)
            .accessibilityHidden(true)
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 14, trailing: 14))
        .overlay(alignment: .top) { Hairline() }
    }
}

private struct FooterStat: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 5) {
            CaptionLabel(text: label)
            Text(value)
                .font(SettingsFonts.mono(13, weight: .regular))
                .foregroundStyle(SettingsPalette.onGlass2)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Week

/// The week of the day on screen, as seven bars.
///
/// The scale never drops below eight hours, so a light week looks light
/// instead of being stretched to fill the card.
struct WeekCard: View {

    let model: HistoryModel
    let format: HistoryFormat

    private static let slot: CGFloat = 60
    private static let barMax: CGFloat = 46
    private static let floor: TimeInterval = 8 * 3600

    var body: some View {
        let keys = model.calendar.week(containing: model.selectedDay)
        let totals = keys.map(model.total(for:))
        let scale = max(Self.floor, totals.max() ?? 0)
        let current = keys.contains(model.today)
        let title = "\(current ? HistoryStrings.thisWeek : HistoryStrings.week) · \(format.weekRange(keys))"

        Card(icon: "chart-column", title: title) {
            Text(HistoryFormat.duration(totals.reduce(0, +)))
                .font(SettingsFonts.mono(11, weight: .regular))
                .foregroundStyle(SettingsPalette.onGlass2)
        } content: {
            HStack(spacing: 4) {
                ForEach(keys.indices, id: \.self) { index in
                    bar(keys[index], total: totals[index], scale: scale)
                }
            }
            .padding(14)
        }
    }

    private func bar(_ key: String, total: TimeInterval, scale: TimeInterval) -> some View {
        let selected = key == model.selectedDay
        let future = key > model.today

        return Button { model.select(key) } label: {
            VStack(spacing: 6) {
                VStack(spacing: 5) {
                    Spacer(minLength: 0)
                    if total >= 60 {
                        Text(HistoryFormat.duration(total))
                            .font(SettingsFonts.mono(9, weight: .regular))
                            .foregroundStyle(SettingsPalette.onGlass2)
                            .lineLimit(1)
                            .fixedSize()
                        RoundedRectangle(cornerRadius: 4, style: .continuous)
                            .fill(SettingsPalette.accent.opacity(selected ? 1 : 0.4))
                            .frame(width: 22, height: max(3, CGFloat(total / scale) * Self.barMax))
                    } else {
                        RoundedRectangle(cornerRadius: 1, style: .continuous)
                            .fill(WindowPalette.rule)
                            .frame(width: 22, height: 2)
                    }
                }
                .frame(height: Self.slot)

                HStack(spacing: 4) {
                    CaptionLabel(text: format.weekday(key),
                                 color: selected ? SettingsPalette.onGlass : SettingsPalette.onGlass3)
                    if key == model.today {
                        Circle().fill(SettingsPalette.accent).frame(width: 4, height: 4)
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .disabled(future)
        .accessibilityLabel(format.spokenDay(key))
        .accessibilityValue(total >= 60 ? HistoryFormat.duration(total) : "")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

// MARK: - Sessions

/// The day's sessions as a list, with the breaks between them.
///
/// Every bar is on one scale — twice the pill's threshold across the full
/// width, so the threshold is the line down the middle and a session that
/// crossed it is visibly past halfway.
struct SessionsCard: View {

    let stats: DayStats
    let format: HistoryFormat
    let thresholdMinutes: Double

    private static let rangeWidth: CGFloat = 92
    private static let durationWidth: CGFloat = 44

    var body: some View {
        Card(icon: "list", title: HistoryStrings.Stat.sessions) {
            Text("\(stats.count) · \(HistoryFormat.duration(stats.total))")
                .font(SettingsFonts.mono(11, weight: .regular))
                .foregroundStyle(SettingsPalette.onGlass2)
        } content: {
            if stats.count == 0 {
                Text(HistoryStrings.empty)
                    .font(SettingsFonts.rowDescription)
                    .foregroundStyle(SettingsPalette.onGlass3)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
            } else {
                VStack(spacing: 0) {
                    head
                    ForEach(Array(stats.entries.enumerated()), id: \.offset) { _, entry in
                        switch entry {
                        case .session(let session): row(session)
                        case .gap(let seconds): gap(seconds)
                        }
                    }
                }
                .padding(14)
            }
        }
    }

    private var head: some View {
        HStack(spacing: 12) {
            Color.clear.frame(width: Self.rangeWidth, height: 1)
            GeometryReader { geometry in
                CaptionLabel(text: HistoryStrings.thresholdMark(HistoryFormat.minutes(thresholdMinutes)))
                    .position(x: geometry.size.width / 2, y: 5)
            }
            .frame(height: 10)
            Color.clear.frame(width: Self.durationWidth, height: 1)
        }
        .padding(.bottom, 4)
        .accessibilityHidden(true)
    }

    private func row(_ session: WorkSession) -> some View {
        let long = stats.isLong(session)
        let scale = max(stats.threshold * 2, 1)

        return HStack(spacing: 12) {
            Text(format.range(session))
                .font(SettingsFonts.mono(11, weight: .regular))
                .tracking(-0.3)
                .foregroundStyle(SettingsPalette.onGlass2)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
                .frame(width: Self.rangeWidth, alignment: .leading)

            GeometryReader { geometry in
                let width = geometry.size.width
                ZStack(alignment: .leading) {
                    Rectangle()
                        .fill(WindowPalette.rule)
                        .frame(width: 1, height: 22)
                        .offset(x: width / 2)
                    RoundedRectangle(cornerRadius: 3, style: .continuous)
                        .fill(SettingsPalette.accent.opacity(long ? 1 : 0.4))
                        .frame(width: max(3, CGFloat(min(1, session.seconds / scale)) * width), height: 6)
                }
                .frame(width: width, height: 22, alignment: .leading)
            }
            .frame(height: 22)

            Text(HistoryFormat.duration(session.seconds))
                .font(SettingsFonts.mono(11, weight: .regular))
                .tracking(-0.3)
                .foregroundStyle(long ? SettingsPalette.onGlass : SettingsPalette.onGlass2)
                .lineLimit(1)
                .frame(width: Self.durationWidth, alignment: .trailing)
        }
        .frame(height: 22)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(format.range(session)), \(HistoryFormat.duration(session.seconds))")
    }

    private func gap(_ seconds: TimeInterval) -> some View {
        HStack(spacing: 6) {
            LucideIcon(name: "coffee", side: 10,
                       tint: HUDPalette.accent(.rest).withAlphaComponent(0.65))
            Text(HistoryStrings.gap(HistoryFormat.gap(seconds)))
                .font(.system(size: 10))
                .foregroundStyle(SettingsPalette.onGlass3)
            Spacer(minLength: 0)
        }
        .padding(.leading, 1)
        .frame(height: 18)
        .accessibilityElement(children: .combine)
    }
}
