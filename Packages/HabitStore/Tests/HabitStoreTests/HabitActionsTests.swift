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
        let defaults = try #require(UserDefaults(suiteName: "seed-\(UUID())"))
        HabitSeeder.ensureDefaultDrinks(in: context, defaults: defaults)
        HabitSeeder.ensureDefaultDrinks(in: context, defaults: defaults)
        let names = try context.fetch(FetchDescriptor<DrinkType>(sortBy: [SortDescriptor(\.sortOrder)])).map(\.name)
        #expect(names == ["Water", "Coffee", "Tea", "Sparkling Water", "Sports Drink", "Kombucha"])
    }

    @Test func topsUpNewDefaultDrinksOnce() throws {
        let defaults = try #require(UserDefaults(suiteName: "seed-\(UUID())"))
        // An install seeded before Sports Drink and Kombucha existed, with a custom drink.
        context.insert(DrinkType(name: "Water", symbol: "drop.fill", hydrationPercent: 100, servingAmount: 8, sortOrder: 0))
        context.insert(DrinkType(name: "Kombucha", symbol: "leaf.fill", hydrationPercent: 95, servingAmount: 12, sortOrder: 1))
        HabitSeeder.ensureDefaultDrinks(in: context, defaults: defaults)
        var drinks = try context.fetch(FetchDescriptor<DrinkType>(sortBy: [SortDescriptor(\.sortOrder)]))
        #expect(drinks.map(\.name) == ["Water", "Kombucha", "Sports Drink"])

        // Deleting a topped-up drink sticks.
        context.delete(drinks[2])
        HabitSeeder.ensureDefaultDrinks(in: context, defaults: defaults)
        drinks = try context.fetch(FetchDescriptor<DrinkType>())
        #expect(drinks.count == 2)
    }

    @Test func mergesDrinksSeededOnTwoDevices() throws {
        // Two devices each seeded "Water"; iCloud brings both into one store.
        let first = DrinkType(name: "Water", symbol: "drop.fill", hydrationPercent: 100, servingAmount: 8, sortOrder: 0)
        let second = DrinkType(name: "water", symbol: "drop.fill", hydrationPercent: 100, servingAmount: 8, sortOrder: 3)
        let coffee = DrinkType(name: "Coffee", symbol: "cup.and.saucer.fill", hydrationPercent: 90, servingAmount: 8, sortOrder: 1)
        [first, second, coffee].forEach(context.insert)
        let habit = makeHabit()
        let entry = HabitEntry(day: DayKey(year: 2026, month: 12, day: 2), value: 8)
        context.insert(entry)
        entry.habit = habit
        let keep = [first, second].min { $0.id.uuidString < $1.id.uuidString }!
        let drop = keep === first ? second : first
        entry.drinkType = drop

        #expect(HabitSeeder.mergeDuplicateDrinks(in: context) == 1)
        let drinks = try context.fetch(FetchDescriptor<DrinkType>(sortBy: [SortDescriptor(\.sortOrder)]))
        #expect(drinks.map(\.name).count == 2)
        #expect(drinks.first === keep)
        #expect(keep.sortOrder == 0)
        #expect(entry.drinkType === keep)
        #expect(HabitSeeder.mergeDuplicateDrinks(in: context) == 0)
    }

    @Test func weekdayMaskRoundTrips() {
        let days: Set<Weekday> = [.sunday, .wednesday, .saturday]
        #expect(Weekday.days(fromMask: Weekday.mask(for: days)) == days)
        #expect(Weekday.mask(for: Set(Weekday.allCases)) == 127)
    }
}
