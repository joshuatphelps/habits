#if os(macOS)
import AppKit
import DesignSystem
import HabitCore
import HabitStore
import SwiftData
import SwiftUI

/// The Mac app's menu bar window: today's score and the habits due today,
/// each with the same one-click button as the Today list.
///
/// "+" on a drink habit logs your usual drink (the last one you picked, or
/// the first drink type) at its serving size. For other drinks or amounts,
/// right-click "+" and pick "Log a Drink…", which opens the main window.
public struct MenuBarChecklist: View {
    @Environment(\.modelContext) private var context
    @Environment(\.openWindow) private var openWindow

    @Query(sort: \HabitGroup.sortOrder) private var groups: [HabitGroup]
    @Query(filter: #Predicate<Habit> { $0.archivedDayRaw == nil }, sort: \Habit.sortOrder)
    private var habits: [Habit]
    @Query(sort: \DrinkType.sortOrder) private var drinks: [DrinkType]

    @AppStorage(SettingsKeys.dayStartHour) private var dayStartHour = 0
    @AppStorage(SettingsKeys.firstWeekday) private var firstWeekdayRaw = Calendar.current.firstWeekday
    @AppStorage("lastDrinkID") private var lastDrinkID = ""

    @State private var now = Date.now
    @State private var undo = UndoCenter()

    /// The id of the main window's scene, so "Open" can bring it forward.
    private let mainWindowID: String

    public init(mainWindowID: String) {
        self.mainWindowID = mainWindowID
    }

    private var day: DayContext {
        DayContext(now: now, dayStartHour: dayStartHour, firstWeekdayRaw: firstWeekdayRaw)
    }

    private var actions: HabitActions { HabitActions(context: context) }

    public var body: some View {
        let day = self.day
        let records = Dictionary(uniqueKeysWithValues: habits.map { ($0.persistentModelID, $0.record(asOf: day.today)) })
        let due = habits.filter { habit in
            guard let record = records[habit.persistentModelID] else { return false }
            return day.schedule.isScheduled(record, on: day.today) || record.isCompleted(on: day.today)
        }

        VStack(spacing: 0) {
            header(day: day, records: Array(records.values))
            Divider()
            if due.isEmpty {
                Text(habits.isEmpty ? "No habits yet" : "Nothing due today")
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, minHeight: 80)
            } else {
                ScrollView {
                    VStack(spacing: Spacing.s) {
                        ForEach(sections(of: due)) { section in
                            if let title = section.title {
                                Text(title)
                                    .font(.dsSectionTitle)
                                    .foregroundStyle(.secondary)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .padding(.top, Spacing.s)
                            }
                            ForEach(section.habits) { habit in
                                row(habit, day: day, record: records[habit.persistentModelID])
                            }
                        }
                    }
                    .padding(.horizontal, Spacing.m)
                    .padding(.vertical, Spacing.s)
                }
                .frame(maxHeight: 460)
            }
            Divider()
            footer
        }
        .frame(width: 340)
        .onAppear { now = .now }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            now = .now
        }
    }

    // MARK: Pieces

    private func header(day: DayContext, records: [HabitRecord]) -> some View {
        let score = day.scores.score(on: day.today, habits: records, dayIsOver: false)
        return HStack(spacing: Spacing.m) {
            ProgressRing(progress: Double(score?.value ?? 0) / 100, tint: .accentColor)
                .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("Today").font(.headline)
                if let score, score.countedHabits > 0 {
                    Text("\(score.completedHabits) of \(score.countedHabits) done · \(score.value)%")
                        .font(.dsRowSubtitle)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Spacer()
        }
        .padding(Spacing.m)
    }

    private func row(_ habit: Habit, day: DayContext, record: HabitRecord?) -> some View {
        HabitRow(
            habit: habit,
            record: record ?? habit.record(asOf: day.today),
            day: day,
            onToggle: { undo.show(actions.toggle(habit, on: day.today)) },
            onAdd: { quickAdd(habit, day: day) },
            onLogMore: openMainWindow,
            onRemoveLast: {
                if let token = actions.removeLastEntry(of: habit, on: day.today) { undo.show(token) }
            })
    }

    private var footer: some View {
        HStack {
            if let token = undo.current {
                Text(token.message)
                    .font(.dsRowSubtitle)
                    .lineLimit(1)
                Button("Undo") { withAnimation { undo.undo() } }
                    .buttonStyle(.link)
            }
            Spacer()
            Button("Open \(Bundle.main.displayName)", action: openMainWindow)
            Button("Quit") { NSApplication.shared.terminate(nil) }
        }
        .font(.callout)
        .padding(.horizontal, Spacing.m)
        .padding(.vertical, Spacing.s)
        .animation(.snappy, value: undo.current?.id)
    }

    // MARK: Logic

    private struct ChecklistSection: Identifiable {
        var id: String
        var title: String?
        var habits: [Habit]
    }

    /// Ungrouped habits first, then each group with any habits due, as in Today.
    private func sections(of due: [Habit]) -> [ChecklistSection] {
        var result: [ChecklistSection] = []
        let ungrouped = due.filter { $0.group == nil }
        if !ungrouped.isEmpty { result.append(ChecklistSection(id: "ungrouped", title: nil, habits: ungrouped)) }
        for group in groups {
            let items = due.filter { $0.group == group }
            if !items.isEmpty { result.append(ChecklistSection(id: "group-\(group.id)", title: group.name, habits: items)) }
        }
        return result
    }

    private func quickAdd(_ habit: Habit, day: DayContext) {
        guard habit.isHydration, let drink = usualDrink else {
            undo.show(actions.add(habit.quickAddAmount, to: habit, on: day.today))
            return
        }
        var amount = habit.quickAddAmount
        if let unit = habit.volumeUnit {
            amount = unit.tidy(drink.servingUnit.convert(drink.servingAmount, to: unit))
        }
        undo.show(actions.add(amount, to: habit, on: day.today, drink: drink))
    }

    /// The drink last picked in the drink sheet, else the first drink type.
    private var usualDrink: DrinkType? {
        drinks.first { $0.id.uuidString == lastDrinkID } ?? drinks.first
    }

    private func openMainWindow() {
        openWindow(id: mainWindowID)
        NSApplication.shared.activate()
    }
}

private extension Bundle {
    var displayName: String {
        object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
            ?? object(forInfoDictionaryKey: "CFBundleName") as? String
            ?? "Habits"
    }
}
#endif
