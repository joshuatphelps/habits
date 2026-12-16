import Foundation
import HabitCore
import HabitStore
import SwiftData

/// Sample data for SwiftUI previews.
@MainActor
enum PreviewData {
    static func container() -> ModelContainer {
        do {
            let container = try HabitStoreContainer.make(inMemory: true)
            populate(container.mainContext)
            return container
        } catch {
            fatalError("Preview container failed: \(error)")
        }
    }

    /// About 90 days of history with realistic gaps, so Stats previews
    /// show real charts. Deterministic, so previews don't jump around.
    static func populate(_ context: ModelContext) {
        let today = DayKey(date: .now)
        let history = Array(0...90)

        let morning = HabitGroup(name: "Morning", symbol: "sunrise.fill", colorToken: "orange", sortOrder: 0)
        let health = HabitGroup(name: "Health", symbol: "heart.fill", colorToken: "pink", sortOrder: 1)
        let office = HabitGroup(name: "Office", symbol: "briefcase.fill", colorToken: "indigo", sortOrder: 2)
        office.area = .work
        HabitSeeder.ensureDefaultDrinks(in: context)
        context.insert(morning)
        context.insert(health)
        context.insert(office)

        func habit(_ name: String, _ symbol: String, _ tint: String, kind: HabitKind = .check,
                   group: HabitGroup?, order: Int, startDaysAgo: Int = 90) -> Habit {
            let habit = Habit(name: name, kind: kind, startDay: today.adding(days: -startDaysAgo), sortOrder: order)
            habit.symbol = symbol
            habit.colorToken = tint
            context.insert(habit)
            habit.group = group
            return habit
        }

        func log(_ habit: Habit, daysAgo: [Int], value: Double = 1) {
            for offset in daysAgo {
                let entry = HabitEntry(day: today.adding(days: -offset), value: value)
                context.insert(entry)
                entry.habit = habit
            }
        }

        let meditate = habit("Meditate", "figure.mind.and.body", "purple", group: morning, order: 0)
        // A strong recent run, patchier further back.
        log(meditate, daysAgo: history.filter { $0 >= 1 && ($0 <= 12 || $0 % 4 != 0) })

        let read = habit("Read 20 minutes", "book.fill", "orange", group: morning, order: 1)
        log(read, daysAgo: history.filter { $0 % 3 != 2 && !(40...47).contains($0) })

        let water = habit("Water", "drop.fill", "cyan", kind: .counter, group: health, order: 0)
        water.target = 64
        water.unit = "oz"
        water.quickAddAmount = 8
        water.isHydration = true
        for offset in history {
            // 3 to 9 glasses, varying through the week.
            let glasses = offset == 0 ? 3 : 3 + (offset * 7 + offset / 5) % 7
            log(water, daysAgo: Array(repeating: offset, count: glasses), value: 8)
        }

        let lift = habit("Lift", "dumbbell.fill", "green", group: health, order: 1, startDaysAgo: 60)
        lift.schedule = .timesPerWeek(3)
        log(lift, daysAgo: (1...60).filter { $0 % 7 == 1 || $0 % 7 == 3 || ($0 % 7 == 5 && $0 % 14 != 5) })

        let move = habit("Close rings", "flame.fill", "red", kind: .ring, group: health, order: 2)
        move.ring = .all
        // No watch data for a week in the middle: those days show as gaps.
        for offset in history where !(20...26).contains(offset) {
            let calories = 300 + Double((offset * 37) % 380)
            let entry = HabitEntry(day: today.adding(days: -offset), value: calories / 500,
                                   rawAmount: calories, source: .health)
            entry.goalAmount = 500
            entry.unitLabel = "Cal"
            context.insert(entry)
            entry.habit = move
        }

        let plan = habit("Plan the day", "list.bullet.clipboard", "indigo", group: office, order: 0, startDaysAgo: 45)
        log(plan, daysAgo: (1...45).filter { $0 % 7 != 0 && $0 % 5 != 3 })

        let floss = habit("Floss", "sparkles", "teal", group: nil, order: 0, startDaysAgo: 30)
        floss.schedule = .weekdays([.monday, .wednesday, .friday])
        log(floss, daysAgo: (1...30).filter { $0 % 2 == 0 })

        try? context.save()
    }
}

#if DEBUG
/// The preview sample data, for the app's `-UITesting` launch mode: three groups,
/// check habits, a Water drink habit, a ring habit and about 90 days of history.
@MainActor
public enum SampleData {
    public static func populate(_ context: ModelContext) {
        PreviewData.populate(context)
    }
}
#endif
