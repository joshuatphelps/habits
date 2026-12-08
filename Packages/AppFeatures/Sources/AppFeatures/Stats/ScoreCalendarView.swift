import DesignSystem
import HabitCore
import SwiftUI

/// A month of daily scores. Each day is filled by its score bucket and
/// still shows its number; days without a score are outlined; tapping a
/// scored day opens its breakdown.
struct ScoreCalendarView: View {
    @Binding var month: DayKey
    let scores: [DayKey: DayScore]
    let week: WeekRules
    let today: DayKey
    let earliest: DayKey?
    let onSelect: (DayKey) -> Void

    @Environment(\.colorScheme) private var colorScheme

    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.xs), count: 7)

    var body: some View {
        VStack(spacing: Spacing.m) {
            header
            weekdayLabels
            LazyVGrid(columns: columns, spacing: Spacing.xs) {
                ForEach(0..<leadingBlanks, id: \.self) { _ in
                    Color.clear.aspectRatio(1, contentMode: .fit)
                        .accessibilityHidden(true)
                }
                ForEach(days, id: \.self) { day in
                    cell(day)
                }
            }
            ScaleLegend()
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, Spacing.xs)
    }

    private var header: some View {
        HStack {
            Button("Previous month", systemImage: "chevron.left") {
                month = month.adding(months: -1)
            }
            .labelStyle(.iconOnly)
            .disabled(!canGoBack)
            Spacer()
            Text(month.chartDate.formatted(.dateTime.month(.wide).year()))
                .font(.headline)
                .accessibilityAddTraits(.isHeader)
            Spacer()
            Button("Next month", systemImage: "chevron.right") {
                month = month.adding(months: 1)
            }
            .labelStyle(.iconOnly)
            .disabled(month >= today.startOfMonth)
        }
        .buttonStyle(.borderless)
        .frame(minHeight: Metrics.minTapTarget)
    }

    private var weekdayLabels: some View {
        let names = Calendar.current.veryShortWeekdaySymbols
        return HStack(spacing: Spacing.xs) {
            ForEach(0..<7, id: \.self) { offset in
                let raw = (week.firstWeekday.rawValue - 1 + offset) % 7
                Text(names[raw])
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity)
            }
        }
        .accessibilityHidden(true)
    }

    private var canGoBack: Bool {
        guard let earliest else { return false }
        return month > earliest.startOfMonth
    }

    private var days: [DayKey] {
        let count = DayKey.daysInMonth(year: month.year, month: month.month)
        return (0..<count).map { month.startOfMonth.adding(days: $0) }
    }

    private var leadingBlanks: Int {
        (month.startOfMonth.weekday.rawValue - week.firstWeekday.rawValue + 7) % 7
    }

    @ViewBuilder
    private func cell(_ day: DayKey) -> some View {
        let score = scores[day]
        let isToday = day == today
        let isTracked = day <= today && earliest.map { day >= $0 } == true

        Button {
            onSelect(day)
        } label: {
            ZStack {
                if let score {
                    let bucket = ScoreScale.bucket(for: score.value)
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .fill(ScoreScale.fill(forBucket: bucket, in: colorScheme))
                    Text("\(day.day)")
                        .foregroundStyle(ScoreScale.ink(forBucket: bucket, in: colorScheme))
                } else if isTracked {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(Color.secondary.opacity(0.4), lineWidth: 1)
                    Text("\(day.day)")
                        .foregroundStyle(.secondary)
                } else {
                    Text("\(day.day)")
                        .foregroundStyle(.tertiary)
                }
                if isToday {
                    RoundedRectangle(cornerRadius: Radius.small, style: .continuous)
                        .strokeBorder(Color.primary, lineWidth: 2)
                }
            }
            .font(.caption.weight(isToday ? .bold : .medium).monospacedDigit())
            .aspectRatio(1, contentMode: .fit)
        }
        .buttonStyle(.plain)
        .disabled(!isTracked)
        .accessibilityLabel(day.chartDate.formatted(.dateTime.weekday(.wide).month(.wide).day()))
        .accessibilityValue(score.map { "Score \($0.value)" } ?? (isTracked ? "No score" : "Not tracked"))
        .accessibilityHint(isTracked ? "Shows the day's breakdown" : "")
    }
}

// MARK: - Day breakdown

/// One day: its score, how it was made up, and each habit's result.
struct DaySummarySheet: View {
    let day: DayKey
    let score: DayScore?
    let habits: [StatsInput.Entry]
    let week: WeekRules
    let today: DayKey

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack(spacing: Spacing.l) {
                        Text(score.map { "\($0.value)" } ?? "—")
                            .font(.dsScore)
                        VStack(alignment: .leading, spacing: Spacing.xxs) {
                            Text(day == today ? "Today so far" : "Daily score")
                                .font(.headline)
                            Text(caption)
                                .font(.dsRowSubtitle)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .accessibilityElement(children: .combine)
                }

                if let score {
                    Section("How it adds up") {
                        if let ratio = score.completionRatio {
                            LabeledContent("Habits done", value: "\(score.completedHabits) of \(score.countedHabits)")
                            LabeledContent("Completion credit", value: ratio.formatted(.percent.precision(.fractionLength(0))))
                        }
                        if score.streaksAtStake > 0 {
                            LabeledContent("Streaks kept", value: "\(score.streaksKept) of \(score.streaksAtStake)")
                        }
                    }
                }

                Section("Habits") {
                    let rows = habitRows
                    if rows.isEmpty {
                        Text("No habits that day").foregroundStyle(.secondary)
                    }
                    ForEach(rows, id: \.meta.id) { row in
                        HStack(spacing: Spacing.m) {
                            HabitIcon(symbol: row.meta.symbol, tint: HabitTint(token: row.meta.tintToken).color)
                            Text(row.meta.name)
                            Spacer()
                            Label(row.status, systemImage: row.statusSymbol)
                                .labelStyle(.titleAndIcon)
                                .font(.dsRowSubtitle)
                                .foregroundStyle(.secondary)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            .navigationTitle(day.chartDate.formatted(.dateTime.weekday(.wide).month(.wide).day()))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private var caption: String {
        guard let score else { return "Nothing was due" }
        if score.countedHabits == 0 { return "Only streaks counted" }
        return "\(score.completedHabits) of \(score.countedHabits) habits done"
    }

    private struct Row {
        var meta: HabitMeta
        var status: String
        var statusSymbol: String
    }

    private var habitRows: [Row] {
        let schedule = ScheduleEngine(week: week)
        return habits.compactMap { entry -> Row? in
            let record = entry.record
            guard record.isActive(on: day) else { return nil }
            let done = record.isCompleted(on: day)
            let due: Bool
            switch record.schedule {
            case .timesPerWeek:
                due = schedule.isMustDo(record, on: day)
            case .daily, .weekdays:
                due = schedule.isScheduled(record, on: day)
            }

            switch entry.meta.kind {
            case .counter:
                let amount = "\(record.value(on: day).amountText) of \(record.goal.target.amountText) \(entry.meta.unit)"
                return Row(meta: entry.meta, status: amount, statusSymbol: done ? "checkmark.circle.fill" : "circle.dashed")
            case .ring:
                let percent = (record.value(on: day) / record.goal.target)
                    .formatted(.percent.precision(.fractionLength(0)))
                return Row(meta: entry.meta, status: done ? "Closed, \(percent)" : percent,
                           statusSymbol: done ? "checkmark.circle.fill" : "circle.dashed")
            case .check:
                if done { return Row(meta: entry.meta, status: "Done", statusSymbol: "checkmark.circle.fill") }
                if !due { return Row(meta: entry.meta, status: "Not due", statusSymbol: "minus.circle") }
                let pending = day == today
                return Row(meta: entry.meta, status: pending ? "Not yet" : "Missed",
                           statusSymbol: pending ? "circle" : "xmark.circle")
            }
        }
    }
}
