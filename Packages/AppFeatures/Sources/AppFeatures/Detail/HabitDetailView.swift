import DesignSystem
import HabitCore
import HabitStore
import HealthService
import SwiftData
import SwiftUI

/// Streaks, a history chart, the last five weeks, and back-filling past days.
struct HabitDetailView: View {
    let habit: Habit
    let day: DayContext

    @Environment(\.modelContext) private var context
    @Environment(\.healthStore) private var health
    @Environment(\.ringSync) private var ringSync
    @State private var isEditing = false
    @State private var isLogging = false

    private var tint: Color { HabitTint(token: habit.colorToken).color }

    var body: some View {
        let record = habit.record(asOf: day.today)
        let streak = day.streaks.streak(for: record, asOf: day.today)
        let unit = streak.unit == .days ? "day" : "week"

        List {
            Section {
                HStack(spacing: Spacing.m) {
                    if habit.kind == .ring {
                        ActivityRingsIcon(activity: ringSync?.activity[day.today], symbol: habit.symbol, tint: tint)
                    } else {
                        HabitIcon(symbol: habit.symbol, tint: tint)
                    }
                    Text(scheduleText)
                        .font(.dsRowSubtitle)
                        .foregroundStyle(.secondary)
                }
                .listRowBackground(Color.clear)
            }

            Section {
                Grid(horizontalSpacing: Spacing.s, verticalSpacing: Spacing.s) {
                    GridRow {
                        StatTile(value: "\(streak.current)", label: "Current \(unit) streak", tint: tint)
                        StatTile(value: "\(streak.best)", label: "Best \(unit) streak")
                    }
                    GridRow {
                        StatTile(value: completionRateText(record), label: "Last 30 days")
                        StatTile(value: totalText(record), label: totalLabel)
                    }
                }
                .listRowInsets(EdgeInsets())
                .listRowBackground(Color.clear)
            }

            Section {
                historyChart(record)
            }

            Section {
                DayGrid(habit: habit, record: record, day: day, tint: tint) { tapped in
                    guard habit.kind == .check else { return }
                    HabitActions(context: context, health: health).toggle(habit, on: tapped)
                }
            } header: {
                Text("Last 5 weeks")
            } footer: {
                if habit.kind == .check {
                    Text("Tap a past day to mark it done or not done.")
                }
            }

            if habit.kind == .counter {
                Section("Today") {
                    let entries = habit.entries(on: day.today)
                    if entries.isEmpty {
                        Text("Nothing logged yet").foregroundStyle(.secondary)
                    }
                    ForEach(entries) { entry in
                        EntryRow(entry: entry, unit: habit.unit)
                    }
                    .onDelete { offsets in
                        let actions = HabitActions(context: context, health: health)
                        for index in offsets { actions.delete(entries[index]) }
                    }
                    Button(habit.isHydration ? "Log a Drink" : "Log Amount", systemImage: "plus.circle.fill") {
                        isLogging = true
                    }
                }
            }
        }
        .navigationTitle(habit.name)
        .toolbar {
            Button("Edit") { isEditing = true }
        }
        .sheet(isPresented: $isEditing) {
            HabitEditorView(habit: habit, today: day.today, groups: groupsForEditor)
                .macSheetFrame()
        }
        .sheet(isPresented: $isLogging) {
            LogAmountView(habit: habit, day: day) { _ in }
                .presentationDetents([.medium, .large])
                .macSheetFrame()
        }
    }

    private var totalLabel: String {
        switch habit.kind {
        case .check: return "Days done"
        case .counter: return "Logged today"
        case .ring: return "Today"
        }
    }

    private var groupsForEditor: [HabitGroup] {
        let descriptor = FetchDescriptor<HabitGroup>(sortBy: [SortDescriptor(\.sortOrder)])
        return (try? context.fetch(descriptor)) ?? []
    }

    private var scheduleText: String {
        switch habit.schedule {
        case .daily:
            return "Every day"
        case .weekdays(let days):
            let names = Calendar.current.shortWeekdaySymbols
            return Weekday.allCases.filter(days.contains).map { names[$0.rawValue - 1] }.joined(separator: ", ")
        case .timesPerWeek(let count):
            return "\(count) \(count == 1 ? "time" : "times") a week"
        }
    }

    private func completionRateText(_ record: HabitRecord) -> String {
        guard let range = StatsRange.month.days(endingOn: day.today, earliest: record.startDay),
              let rate = day.stats.habitSummary(record, in: range, today: day.today).rate
        else { return "—" }
        return rate.formatted(.percent.precision(.fractionLength(0)))
    }

    /// Check habits: weekly completion over 12 weeks. Counters: daily totals
    /// against the goal over 30 days. Rings: daily progress over 30 days.
    @ViewBuilder
    private func historyChart(_ record: HabitRecord) -> some View {
        let stats = day.stats
        let last30 = DayRange(start: day.today.adding(days: -29), end: day.today)
        switch habit.kind {
        case .check:
            let weeks = stats.weeklyCompletion(record, weeks: 12, today: day.today)
            let points = weeks.map { ChartPoint(day: $0.weekStart, value: $0.rate * 100, bin: .week) }
            let format: (Double) -> String = { "\(Int($0.rounded()))%" }
            ChartCard("Weekly completion", caption: weeks.isEmpty ? "No weeks yet" : "Last \(weeks.count) weeks") {
                HabitBarChart(points: points, tint: tint, rule: nil, yDomain: 0...100, week: day.week, format: format)
            } footer: {
                DataTableDisclosure(rows: weeks.reversed().map {
                    DataRow(id: $0.weekStart.rawValue, label: $0.weekStart.weekText, value: "\($0.done) of \($0.due)")
                })
            }
        case .counter:
            let values = stats.dailyValues(record, in: last30, today: day.today)
            let points = values.map { ChartPoint(day: $0.day, value: $0.value, bin: .day) }
            let unit = habit.unit
            let format: (Double) -> String = { "\($0.amountText(maxFraction: 0)) \(unit)" }
            let met = values.filter(\.isCompleted).count
            ChartCard("Last 30 days", caption: "Goal met \(met) of \(values.count) days") {
                HabitBarChart(
                    points: points, tint: tint,
                    rule: ReferenceRule(value: record.goal.target, label: "Goal \(format(record.goal.target))"),
                    yDomain: nil, week: day.week, format: format)
            } footer: {
                DataTableDisclosure(rows: points.reversed().map { $0.dataRow(format) })
            }
        case .ring:
            let values = stats.dailyValues(record, in: last30, today: day.today)
            let points = values.map { ChartPoint(day: $0.day, value: $0.progress * 100, bin: .day) }
            let format: (Double) -> String = { "\(Int($0.rounded()))%" }
            let met = values.filter(\.isCompleted).count
            ChartCard("Last 30 days", caption: "Closed \(met) of \(values.count) days with data") {
                HabitBarChart(
                    points: points, tint: tint, rule: ReferenceRule(value: 100, label: "Closed"),
                    yDomain: nil, week: day.week, format: format)
            } footer: {
                DataTableDisclosure(rows: points.reversed().map { $0.dataRow(format) })
            }
        }
    }

    private func totalText(_ record: HabitRecord) -> String {
        if habit.kind == .counter {
            return "\(record.value(on: day.today).amountText) \(habit.unit)"
        }
        if habit.kind == .ring {
            guard let reading = habit.ringReading(on: day.today) else { return "—" }
            return "\(reading.value.amountText(maxFraction: 0)) \(reading.unit)"
        }
        return "\(record.values.keys.filter { record.isCompleted(on: $0) }.count)"
    }
}

/// Five weeks of days, aligned to the week start. Filled = done,
/// outlined = due and missed, faint = not due.
struct DayGrid: View {
    let habit: Habit
    let record: HabitRecord
    let day: DayContext
    let tint: Color
    let onTap: (DayKey) -> Void

    var body: some View {
        let start = day.week.startOfWeek(containing: day.today).adding(days: -28)
        let days = (0..<35).map { start.adding(days: $0) }
        let names = Calendar.current.veryShortWeekdaySymbols

        VStack(spacing: Spacing.s) {
            HStack {
                ForEach(0..<7, id: \.self) { index in
                    Text(names[days[index].weekday.rawValue - 1])
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .frame(maxWidth: .infinity)
                }
            }
            .accessibilityHidden(true)

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 7), spacing: Spacing.s) {
                ForEach(days, id: \.self) { cellDay in
                    cell(for: cellDay)
                }
            }
        }
        .padding(.vertical, Spacing.s)
    }

    @ViewBuilder
    private func cell(for cellDay: DayKey) -> some View {
        let isFuture = cellDay > day.today
        let isBeforeStart = cellDay < record.startDay
        let done = record.isCompleted(on: cellDay)
        let due = day.schedule.isScheduled(record, on: cellDay)
        let progress = record.progress(on: cellDay)

        Button {
            onTap(cellDay)
        } label: {
            ZStack {
                if done {
                    Circle().fill(tint)
                } else if progress > 0 {
                    ProgressRing(progress: progress, tint: tint, lineWidth: 3)
                } else if due && !isFuture {
                    Circle().strokeBorder(tint.opacity(0.6), lineWidth: 1.5)
                } else {
                    Circle().fill(Color.secondary.opacity(0.12))
                }
                Text("\(cellDay.day)")
                    .font(.caption2.weight(cellDay == day.today ? .bold : .regular))
                    .foregroundStyle(done ? Color.white : Color.primary)
            }
            .aspectRatio(1, contentMode: .fit)
            .opacity(isFuture || isBeforeStart ? 0.35 : 1)
        }
        .buttonStyle(.borderless)
        .disabled(isFuture || isBeforeStart || habit.kind != .check)
        .accessibilityLabel(cellDay.rawValue)
        .accessibilityValue(done ? "Done" : (due ? "Not done" : "Not due"))
    }
}
