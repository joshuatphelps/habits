import DesignSystem
import HabitCore
import HabitStore
import SwiftData
import SwiftUI

/// Score over time, a score calendar, each habit's completion rate, and
/// charts for amounts and activity rings.
public struct StatsView: View {
    @Query(sort: \Habit.sortOrder) private var allHabits: [Habit]
    @Query(sort: \HabitGroup.sortOrder) private var groups: [HabitGroup]
    @Environment(\.scenePhase) private var scenePhase

    @AppStorage(SettingsKeys.dayStartHour) private var dayStartHour = 0
    @AppStorage(SettingsKeys.firstWeekday) private var firstWeekdayRaw = Calendar.current.firstWeekday
    @AppStorage("stats.range") private var range: StatsRange = .month

    @State private var now = Date.now
    @State private var result: StatsResult?
    @State private var month: DayKey?
    @State private var selectedDay: SelectedDay?

    public init() {}

    private var day: DayContext {
        DayContext(now: now, dayStartHour: dayStartHour, firstWeekdayRaw: firstWeekdayRaw)
    }

    /// Habits in Today's order: by group, then within the group.
    private var orderedHabits: [Habit] {
        let groupOrder = Dictionary(uniqueKeysWithValues: groups.map { ($0.persistentModelID, $0.sortOrder) })
        return allHabits.sorted { lhs, rhs in
            let left = lhs.group.flatMap { groupOrder[$0.persistentModelID] } ?? Int.max
            let right = rhs.group.flatMap { groupOrder[$0.persistentModelID] } ?? Int.max
            return (left, lhs.sortOrder) < (right, rhs.sortOrder)
        }
    }

    public var body: some View {
        let day = self.day
        let input = StatsInput(habits: orderedHabits, today: day.today, week: day.week, range: range)

        NavigationStack {
            List {
                Section {
                    Picker("Range", selection: $range) {
                        ForEach(StatsRange.allCases) { range in
                            Text(range.title).tag(range)
                                .accessibilityLabel(range.spokenTitle)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }

                if let result {
                    if result.range == nil {
                        ContentUnavailableView(
                            "No stats yet", systemImage: "chart.bar.xaxis",
                            description: Text("Add a habit on Today and your stats will build up here."))
                            .listRowBackground(Color.clear)
                    } else {
                        content(result, input: input, day: day)
                    }
                } else {
                    ProgressView()
                        .frame(maxWidth: .infinity)
                        .listRowBackground(Color.clear)
                }
            }
            .groupedList()
            .navigationTitle("Stats")
            .navigationDestination(for: Habit.self) { habit in
                HabitDetailView(habit: habit, day: day)
            }
            .sheet(item: $selectedDay) { selected in
                DaySummarySheet(
                    day: selected.day, score: result?.scoresByDay[selected.day],
                    habits: input.habits, week: day.week, today: day.today)
                    .presentationDetents([.medium, .large])
                    .macSheetFrame()
            }
        }
        .task(id: input) {
            let computed = await Task.detached(priority: .userInitiated) {
                StatsResult.compute(input)
            }.value
            guard !Task.isCancelled else { return }
            result = computed
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active { now = .now }
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            now = .now
        }
    }

    // MARK: Sections

    @ViewBuilder
    private func content(_ result: StatsResult, input: StatsInput, day: DayContext) -> some View {
        Section {
            summaryTiles(result)
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
        }

        if let range = result.range {
            Section {
                ChartCard(
                    "Score",
                    value: result.summary.averageScore.map { "\($0) average" } ?? "No scored days",
                    caption: rangeCaption(range)
                ) {
                    ScoreTrendChart(
                        scores: result.scores, weekly: result.weekly, range: range,
                        showsWeekly: range.start.days(until: range.end) >= 60,
                        average: result.summary.averageScore, week: day.week)
                } footer: {
                    DataTableDisclosure(rows: result.scores.reversed().map {
                        DataRow(id: $0.day.rawValue, label: $0.day.shortText, value: "\($0.value)")
                    })
                }
            }
        }

        Section("Calendar") {
            ScoreCalendarView(
                month: Binding(
                    get: { month ?? day.today.startOfMonth },
                    set: { month = $0 }),
                scores: result.scoresByDay,
                week: day.week,
                today: day.today,
                earliest: StatsEngine.earliestStart(of: input.habits.map(\.record))
            ) { tapped in
                selectedDay = SelectedDay(day: tapped)
            }
        }

        if !result.habits.isEmpty {
            Section {
                ForEach(result.habits) { stat in
                    if let habit = allHabits.first(where: { $0.id == stat.meta.id }) {
                        NavigationLink(value: habit) {
                            habitMeter(stat)
                        }
                    }
                }
            } header: {
                Text("Habits")
            } footer: {
                Text("Share of due days done (or weeks met, for habits done a few times a week). Today counts once it's done.")
            }
        }

        if !result.amounts.isEmpty {
            Section("Amounts") {
                ForEach(result.amounts) { stat in
                    amountCard(stat, week: day.week)
                }
            }
        }

        if !result.rings.isEmpty {
            Section {
                ForEach(result.rings) { stat in
                    ringCard(stat, week: day.week)
                }
            } header: {
                Text("Activity rings")
            } footer: {
                Text("Days without Apple Watch data are left blank.")
            }
        }
    }

    private func summaryTiles(_ result: StatsResult) -> some View {
        let summary = result.summary
        let top = result.topStreak
        return Grid(horizontalSpacing: Spacing.s, verticalSpacing: Spacing.s) {
            GridRow {
                StatTile(value: summary.averageScore.map(String.init) ?? "—", label: "Average score", tint: .accentColor)
                StatTile(value: "\(summary.perfectDays)", label: summary.perfectDays == 1 ? "Perfect day" : "Perfect days")
            }
            GridRow {
                StatTile(value: percentText(summary.completionRate), label: "Habits done")
                StatTile(
                    value: top.map { streakText($0.summary.streak) } ?? "—",
                    label: top.map { "Top streak · \($0.meta.name)" } ?? "Top streak")
            }
        }
    }

    private func habitMeter(_ stat: HabitStat) -> some View {
        let summary = stat.summary
        let streak = summary.streak.current > 0 ? "\(streakText(summary.streak)) streak" : "No streak"
        let figure = summary.rate == nil ? "—" : "\(percentText(summary.rate)) · \(summary.completed)/\(summary.opportunities)"
        return MeterRow(
            title: stat.meta.name,
            symbol: stat.meta.symbol,
            tint: HabitTint(token: stat.meta.tintToken).color,
            ratio: summary.rate,
            figure: figure,
            detail: streak + " · best \(streakText(count: summary.streak.best, unit: summary.streak.unit))")
    }

    private func amountCard(_ stat: SeriesStat, week: WeekRules) -> some View {
        let unit = stat.meta.unit
        let format: (Double) -> String = { "\($0.amountText(maxFraction: 0)) \(unit)" }
        return ChartCard(
            stat.meta.name,
            value: stat.average.map { "\(format($0)) a day" },
            caption: "Goal met \(stat.daysMet) of \(stat.daysMeasured) days"
        ) {
            HabitBarChart(
                points: stat.points, tint: HabitTint(token: stat.meta.tintToken).color,
                rule: ReferenceRule(value: stat.goal, label: "Goal \(format(stat.goal))"),
                yDomain: nil, week: week, format: format)
        } footer: {
            DataTableDisclosure(rows: stat.points.reversed().map { $0.dataRow(format) })
        }
    }

    private func ringCard(_ stat: SeriesStat, week: WeekRules) -> some View {
        let format: (Double) -> String = { "\(Int($0.rounded()))%" }
        return ChartCard(
            stat.meta.name,
            value: stat.average.map { "\(format($0)) average" },
            caption: "Closed \(stat.daysMet) of \(stat.daysMeasured) days with data"
        ) {
            HabitBarChart(
                points: stat.points, tint: HabitTint(token: stat.meta.tintToken).color,
                rule: ReferenceRule(value: 100, label: "Closed"),
                yDomain: nil, week: week, format: format)
        } footer: {
            DataTableDisclosure(rows: stat.points.reversed().map { $0.dataRow(format) })
        }
    }

    // MARK: Text

    private func rangeCaption(_ range: DayRange) -> String {
        let days = range.start.days(until: range.end) + 1
        return "\(range.start.shortText) – \(range.end.shortText) · \(days) \(days == 1 ? "day" : "days")"
    }

    private func percentText(_ ratio: Double?) -> String {
        ratio?.formatted(.percent.precision(.fractionLength(0))) ?? "—"
    }

    private func streakText(_ streak: Streak) -> String {
        streakText(count: streak.current, unit: streak.unit)
    }

    private func streakText(count: Int, unit: StreakUnit) -> String {
        let word = unit == .days ? (count == 1 ? "day" : "days") : (count == 1 ? "week" : "weeks")
        return "\(count) \(word)"
    }
}

extension StatsRange {
    var spokenTitle: String {
        switch self {
        case .week: return "7 days"
        case .month: return "30 days"
        case .quarter: return "90 days"
        case .all: return "All time"
        }
    }
}

/// A tapped calendar day, as a sheet item.
private struct SelectedDay: Identifiable {
    var day: DayKey
    var id: String { day.rawValue }
}

#Preview {
    StatsView()
        .modelContainer(PreviewData.container())
}
