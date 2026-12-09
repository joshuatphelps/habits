import DesignSystem
import HabitCore
import HabitStore
import SwiftUI

/// One habit in the Today list. Only the trailing control is a tap target;
/// the rest of the row navigates to the habit's detail screen.
struct HabitRow: View {
    let habit: Habit
    let record: HabitRecord
    let day: DayContext
    let onToggle: () -> Void
    let onAdd: () -> Void
    let onLogMore: () -> Void
    let onRemoveLast: () -> Void

    @Environment(\.ringSync) private var ringSync

    private var tint: Color { HabitTint(token: habit.colorToken).color }
    private var isScheduledToday: Bool { day.schedule.isScheduled(record, on: day.today) }

    var body: some View {
        HabitRowContent(
            title: habit.name,
            subtitle: RowText.subtitle(habit: habit, record: record, day: day),
            tint: tint,
            isDimmed: !isScheduledToday && !record.isCompleted(on: day.today)
        ) {
            leading
        } trailing: {
            trailing
        }
    }

    @ViewBuilder private var leading: some View {
        if habit.kind == .ring {
            ActivityRingsIcon(activity: ringSync?.activity[day.today])
        } else {
            HabitIcon(symbol: habit.symbol, tint: tint)
        }
    }

    @ViewBuilder private var trailing: some View {
        switch habit.kind {
        case .check:
            CompletionButton(
                isComplete: record.isCompleted(on: day.today),
                tint: tint,
                accessibilityLabel: "Complete \(habit.name)",
                action: onToggle)
        case .counter:
            CounterButton(
                progress: record.progress(on: day.today),
                tint: tint,
                accessibilityLabel: habit.isHydration
                    ? "Log a drink to \(habit.name)"
                    : "Add \(habit.quickAddAmount.amountText) \(habit.unit) to \(habit.name)",
                action: onAdd)
            .contextMenu {
                Button(habit.isHydration ? "Log a Drink…" : "Log Amount…", systemImage: "plus.circle", action: onLogMore)
                if !habit.entries(on: day.today).isEmpty {
                    Button("Remove Last Entry", systemImage: "minus.circle", role: .destructive, action: onRemoveLast)
                }
            }
            .accessibilityAction(named: habit.isHydration ? "Log a drink" : "Log amount", onLogMore)
        case .ring:
            RingIndicator(
                progress: record.values[day.today] == nil ? nil : record.progress(on: day.today),
                tint: tint,
                accessibilityLabel: "Activity rings")
        }
    }
}

enum RowText {
    static func subtitle(habit: Habit, record: HabitRecord, day: DayContext) -> String? {
        var parts: [String] = []
        let today = day.today

        switch habit.kind {
        case .check:
            break
        case .counter:
            parts.append("\(record.value(on: today).amountText) of \(habit.target.amountText) \(habit.unit)")
        case .ring:
            if let reading = habit.ringReading(on: today) {
                parts.append("\(reading.value.amountText(maxFraction: 0)) of \(reading.goal.amountText(maxFraction: 0)) \(reading.unit)")
            } else {
                parts.append("No data yet")
            }
            // Days without watch data are paused, which isn't worth a "Not today".
            if let streak = ringStreakText(record: record, day: day) { parts.append(streak) }
            return parts.joined(separator: " · ")
        }

        if let week = day.schedule.weekProgress(record, weekContaining: today) {
            parts.append("\(week.completed) of \(week.target) this week")
        } else if !day.schedule.isScheduled(record, on: today) {
            parts.append("Not today")
        }

        let streak = day.streaks.streak(for: record, asOf: today)
        if streak.current >= 2 {
            let unit = streak.unit == .days ? "day" : "week"
            parts.append("\(streak.current)-\(unit) streak")
        }

        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private static func ringStreakText(record: HabitRecord, day: DayContext) -> String? {
        let streak = day.streaks.streak(for: record, asOf: day.today)
        return streak.current >= 2 ? "\(streak.current)-day streak" : nil
    }
}
