import Charts
import DesignSystem
import HabitCore
import SwiftUI

extension DayKey {
    /// Midnight at the start of this day in the device's calendar, for chart axes.
    var chartDate: Date {
        Calendar.current.date(from: DateComponents(year: year, month: month, day: day)) ?? .now
    }

    init(chartDate: Date) {
        let parts = Calendar.current.dateComponents([.year, .month, .day], from: chartDate)
        self.init(year: parts.year ?? 1970, month: parts.month ?? 1, day: parts.day ?? 1)
    }

    /// "Tue, Dec 8".
    var shortText: String {
        chartDate.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day())
    }

    /// "Week of Dec 7".
    var weekText: String {
        "Week of " + chartDate.formatted(.dateTime.month(.abbreviated).day())
    }
}

extension WeekRules {
    /// The device calendar with this week start, so charts bin weeks the
    /// same way the app does.
    var chartCalendar: Calendar {
        var calendar = Calendar.current
        calendar.firstWeekday = firstWeekday.rawValue
        return calendar
    }
}

/// A dashed reference line with a text label: a goal, an average, or 100%.
struct ReferenceRule: Hashable {
    var value: Double
    var label: String
}

// MARK: - Score trend

/// Daily score bars for short ranges and a weekly-mean line for long ones,
/// on a fixed 0–100 axis with a dashed average rule. Drag to read a day.
struct ScoreTrendChart: View {
    let scores: [DayScore]
    let weekly: [WeekAverage]
    let range: DayRange
    let showsWeekly: Bool
    let average: Int?
    let week: WeekRules

    @State private var selection: Date?

    var body: some View {
        VStack(alignment: .leading, spacing: Spacing.s) {
            Text(selectionText)
                .font(.dsRowSubtitle.monospacedDigit())
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)

            Chart {
                if showsWeekly {
                    ForEach(weekly) { point in
                        LineMark(
                            x: .value("Week", point.weekStart.chartDate, unit: .weekOfYear),
                            y: .value("Score", point.average))
                            .lineStyle(StrokeStyle(lineWidth: ChartStyle.lineWidth, lineCap: .round))
                            .foregroundStyle(Color.accentColor)
                            .interpolationMethod(.monotone)
                            .accessibilityLabel(point.weekStart.weekText)
                            .accessibilityValue("Average \(Int(point.average.rounded()))")
                        if weekly.count <= 26 {
                            PointMark(
                                x: .value("Week", point.weekStart.chartDate, unit: .weekOfYear),
                                y: .value("Score", point.average))
                                .symbolSize(ChartStyle.markerSize)
                                .foregroundStyle(Color.accentColor)
                                .accessibilityHidden(true)
                        }
                    }
                } else {
                    ForEach(scores, id: \.day) { score in
                        BarMark(
                            x: .value("Day", score.day.chartDate, unit: .day),
                            y: .value("Score", score.value))
                            .cornerRadius(ChartStyle.barCornerRadius)
                            .foregroundStyle(Color.accentColor)
                            .opacity(selectedDay == nil || selectedDay == score.day ? 1 : 0.4)
                            .accessibilityLabel(score.day.shortText)
                            .accessibilityValue("Score \(score.value)")
                    }
                }
                if let average {
                    RuleMark(y: .value("Average", average))
                        .foregroundStyle(ChartStyle.ruleColor)
                        .lineStyle(StrokeStyle(lineWidth: ChartStyle.ruleWidth, dash: ChartStyle.ruleDash))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Avg \(average)")
                                .font(.dsStatLabel)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityLabel("Average")
                        .accessibilityValue("\(average)")
                }
            }
            .chartYScale(domain: 0...100)
            .chartXScale(domain: xDomain)
            .chartYAxis {
                AxisMarks(position: .leading, values: [0, 50, 100]) { _ in
                    AxisGridLine().foregroundStyle(ChartStyle.gridColor)
                    AxisValueLabel()
                }
            }
            .chartXAxis {
                AxisMarks(values: .automatic(desiredCount: 5)) { _ in
                    AxisValueLabel(format: .dateTime.month(.abbreviated).day())
                }
            }
            .chartXSelection(value: $selection)
            .environment(\.calendar, week.chartCalendar)
            .frame(height: ChartStyle.plotHeight)
        }
    }

    /// The range, widened to whole weeks when plotting weekly means.
    private var xDomain: ClosedRange<Date> {
        guard showsWeekly else { return range.start.chartDate...range.end.adding(days: 1).chartDate }
        let start = week.startOfWeek(containing: range.start)
        let end = week.startOfWeek(containing: range.end).adding(days: 7)
        return start.chartDate...end.chartDate
    }

    private var selectedDay: DayKey? {
        selection.map { DayKey(chartDate: $0) }
    }

    private var selectionText: String {
        guard let selectedDay else {
            return showsWeekly ? "Weekly average · drag to read a week" : "Daily score · drag to read a day"
        }
        if showsWeekly {
            let start = week.startOfWeek(containing: selectedDay)
            guard let point = weekly.first(where: { $0.weekStart == start }) else { return start.weekText }
            return "\(start.weekText): \(Int(point.average.rounded()))"
        }
        guard let score = scores.first(where: { $0.day == selectedDay }) else {
            return "\(selectedDay.shortText): no score"
        }
        return "\(selectedDay.shortText): \(score.value)"
    }
}

// MARK: - Bars for one habit

/// One habit's values as bars in its own colour, with an optional dashed
/// reference rule. Used for amounts, ring progress and weekly completion.
struct HabitBarChart: View {
    let points: [ChartPoint]
    let tint: Color
    let rule: ReferenceRule?
    let yDomain: ClosedRange<Double>?
    let week: WeekRules
    let format: (Double) -> String

    var body: some View {
        Chart {
            ForEach(points) { point in
                BarMark(
                    x: .value("Day", point.day.chartDate, unit: point.bin == .week ? .weekOfYear : .day),
                    y: .value("Value", point.value))
                    .cornerRadius(ChartStyle.barCornerRadius)
                    .foregroundStyle(tint)
                    .accessibilityLabel(point.bin == .week ? point.day.weekText : point.day.shortText)
                    .accessibilityValue(format(point.value))
            }
            if let rule {
                RuleMark(y: .value("Goal", rule.value))
                    .foregroundStyle(ChartStyle.ruleColor)
                    .lineStyle(StrokeStyle(lineWidth: ChartStyle.ruleWidth, dash: ChartStyle.ruleDash))
                    .annotation(position: .top, alignment: .leading) {
                        Text(rule.label)
                            .font(.dsStatLabel)
                            .foregroundStyle(.secondary)
                    }
                    .accessibilityLabel(rule.label)
            }
        }
        .chartYScale(domain: domain)
        .chartYAxis {
            AxisMarks(position: .leading, values: .automatic(desiredCount: 3)) { value in
                AxisGridLine().foregroundStyle(ChartStyle.gridColor)
                AxisValueLabel {
                    if let number = value.as(Double.self) { Text(format(number)) }
                }
            }
        }
        .chartXAxis {
            AxisMarks(values: .automatic(desiredCount: 4)) { _ in
                AxisValueLabel(format: .dateTime.month(.abbreviated).day())
            }
        }
        .environment(\.calendar, week.chartCalendar)
        .frame(height: ChartStyle.compactPlotHeight)
    }

    /// The given domain, or zero to just above the larger of the data and the rule.
    private var domain: ClosedRange<Double> {
        if let yDomain { return yDomain }
        let top = max(rule?.value ?? 0, points.map(\.value).max() ?? 0, 1)
        return 0...(top * 1.1)
    }
}

extension ChartPoint {
    func dataRow(_ format: (Double) -> String) -> DataRow {
        DataRow(id: day.rawValue, label: bin == .week ? day.weekText : day.shortText, value: format(value))
    }
}
