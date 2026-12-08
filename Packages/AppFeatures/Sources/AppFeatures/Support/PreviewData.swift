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

    static func populate(_ context: ModelContext) {
        let today = DayKey(date: .now)
        let start = today.adding(days: -20)

        let morning = HabitGroup(name: "Morning", symbol: "sunrise.fill", colorToken: "orange", sortOrder: 0)
        let health = HabitGroup(name: "Health", symbol: "heart.fill", colorToken: "pink", sortOrder: 1)
        HabitSeeder.ensureDefaultDrinks(in: context)
        context.insert(morning)
        context.insert(health)

        func habit(_ name: String, _ symbol: String, _ tint: String, kind: HabitKind = .check,
                   group: HabitGroup?, order: Int) -> Habit {
            let habit = Habit(name: name, kind: kind, startDay: start, sortOrder: order)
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
        log(meditate, daysAgo: Array(1...9))

        let read = habit("Read 20 minutes", "book.fill", "orange", group: morning, order: 1)
        log(read, daysAgo: [0, 1, 2, 4, 5])

        let water = habit("Water", "drop.fill", "cyan", kind: .counter, group: health, order: 0)
        water.target = 64
        water.unit = "oz"
        water.quickAddAmount = 8
        water.isHydration = true
        log(water, daysAgo: [0, 0, 0], value: 8)

        let lift = habit("Lift", "dumbbell.fill", "green", group: health, order: 1)
        lift.schedule = .timesPerWeek(3)
        log(lift, daysAgo: [1, 3])

        let move = habit("Move ring", "flame.fill", "red", kind: .ring, group: health, order: 2)
        move.ring = .move
        for (offset, calories) in [(0, 320.0), (1, 540), (2, 610), (4, 505)] {
            let entry = HabitEntry(day: today.adding(days: -offset), value: calories / 500,
                                   rawAmount: calories, source: .health)
            entry.goalAmount = 500
            entry.unitLabel = "Cal"
            context.insert(entry)
            entry.habit = move
        }

        let floss = habit("Floss", "sparkles", "teal", group: nil, order: 0)
        floss.schedule = .weekdays([.monday, .wednesday, .friday])

        try? context.save()
    }
}
