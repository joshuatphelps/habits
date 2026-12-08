import Foundation
import HabitCore
import SwiftData
import Testing
@testable import HabitStore

@MainActor
@Suite("HabitActions")
struct HabitActionsTests {
    let container: ModelContainer
    let context: ModelContext
    let actions: HabitActions
    let today = DayKey(year: 2026, month: 12, day: 8)

    init() throws {
        container = try HabitStoreContainer.make(inMemory: true)
        context = container.mainContext
        actions = HabitActions(context: context)
    }

    private func makeHabit(_ kind: HabitKind = .check, target: Double = 1) -> Habit {
        let habit = Habit(name: "Read", kind: kind, startDay: DayKey(year: 2026, month: 12, day: 1))
        habit.target = target
        habit.unit = "oz"
        context.insert(habit)
        return habit
    }

    @Test func toggleCompletesAndClears() {
        let habit = makeHabit()
        actions.toggle(habit, on: today)
        #expect(habit.record().isCompleted(on: today))

        actions.toggle(habit, on: today)
        #expect(!habit.record().isCompleted(on: today))
        #expect(habit.entries(on: today).isEmpty)
    }

    @Test func undoReversesAToggle() {
        let habit = makeHabit()
        let completed = actions.toggle(habit, on: today)
        completed.perform()
        #expect(!habit.record().isCompleted(on: today))

        actions.toggle(habit, on: today)
        let cleared = actions.toggle(habit, on: today)
        cleared.perform()
        #expect(habit.record().isCompleted(on: today))
    }

    @Test func amountsAddUpPerDay() {
        let habit = makeHabit(.counter, target: 64)
        actions.add(8, to: habit, on: today)
        actions.add(16, to: habit, on: today)
        actions.add(8, to: habit, on: today.adding(days: -1))
        let record = habit.record()
        #expect(record.value(on: today) == 24)
        #expect(record.value(on: today.adding(days: -1)) == 8)
        #expect(record.progress(on: today) == 0.375)
    }

    @Test func drinksCountOnlyTheirHydratingShare() {
        let habit = makeHabit(.counter, target: 64)
        let coffee = DrinkType(name: "Coffee", symbol: "cup.and.saucer.fill",
                               hydrationPercent: 90, servingAmount: 8, caffeinePerServing: 95)
        context.insert(coffee)
        actions.add(10, to: habit, on: today, drink: coffee)
        let entry = habit.entries(on: today).first
        #expect(entry?.value == 9)
        #expect(entry?.rawAmount == 10)
        #expect(entry?.drinkType?.name == "Coffee")
    }

    @Test func undoRemovesAnAmount() {
        let habit = makeHabit(.counter, target: 64)
        actions.add(8, to: habit, on: today)
        actions.add(16, to: habit, on: today).perform()
        #expect(habit.record().value(on: today) == 8)
    }

    @Test func archiveSetsTheDayAndUndoClearsIt() {
        let habit = makeHabit()
        let token = actions.archive(habit, on: today)
        #expect(habit.archivedDay == today)
        #expect(!habit.record().isActive(on: today))
        token.perform()
        #expect(habit.archivedDay == nil)
    }

    @Test func scheduleRoundTripsThroughStoredFields() {
        let habit = makeHabit()
        habit.schedule = .weekdays([.monday, .friday])
        #expect(habit.schedule == .weekdays([.monday, .friday]))
        habit.schedule = .timesPerWeek(4)
        #expect(habit.schedule == .timesPerWeek(4))
        habit.schedule = .daily
        #expect(habit.schedule == .daily)
    }

    @Test func pausesRoundTrip() {
        let habit = makeHabit()
        let pause = DayRange(start: today, end: today.adding(days: 3))
        habit.pauses = [pause]
        #expect(habit.pauses == [pause])
        habit.pauses = []
        #expect(habit.pausesData == nil)
    }

    @Test func deletingAGroupUngroupsItsHabits() {
        let group = HabitGroup(name: "Morning")
        context.insert(group)
        let habit = makeHabit()
        habit.group = group
        actions.deleteGroup(group)
        #expect(habit.group == nil)
        #expect(!habit.isDeleted)
    }

    @Test func seedsDrinksOnce() throws {
        HabitSeeder.ensureDefaultDrinks(in: context)
        HabitSeeder.ensureDefaultDrinks(in: context)
        #expect(try context.fetchCount(FetchDescriptor<DrinkType>()) == 4)
    }

    @Test func weekdayMaskRoundTrips() {
        let days: Set<Weekday> = [.sunday, .wednesday, .saturday]
        #expect(Weekday.days(fromMask: Weekday.mask(for: days)) == days)
        #expect(Weekday.mask(for: Set(Weekday.allCases)) == 127)
    }
}
