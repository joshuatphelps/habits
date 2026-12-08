import DesignSystem
import HabitCore
import HabitStore
import SwiftData
import SwiftUI

/// Streaks, the last five weeks, and back-filling past days.
/// Full charts arrive with the stats phase.
struct HabitDetailView: View {
    let habit: Habit
    let day: DayContext

    @Environment(\.modelContext) private var context
    @Environment(\.healthStore) private var health
    @State private var isEditing = false
    @State private var isLogging = false

    private var tint: Color { HabitTint(token: habit.colorToken).color }

    var body: some View {
        let record = habit.record()
        let streak = day.streaks.streak(for: record, asOf: day.today)
        let unit = streak.unit == .days ? "day" : "week"

        List {
            Section {
                HStack(spacing: Spacing.m) {
                    HabitIcon(symbol: habit.symbol, tint: tint)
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
        }
        .sheet(isPresented: $isLogging) {
            LogAmountView(habit: habit, day: day) { _ in }
                .presentationDetents([.medium, .large])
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
        let days = DayKey.days(from: day.today.adding(days: -29), through: day.today)
            .filter { day.schedule.isScheduled(record, on: $0) }
        guard !days.isEmpty else { return "—" }
        let done = days.filter { record.isCompleted(on: $0) }.count
        let rate = Double(done) / Double(days.count)
        return rate.formatted(.percent.precision(.fractionLength(0)))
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
