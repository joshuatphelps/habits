import Foundation
import HabitCore
import HealthService
import SwiftData
import Testing
@testable import HabitStore

@MainActor
@Suite("Health sync")
struct HealthSyncTests {
    let container: ModelContainer
    let context: ModelContext
    let health = MockHealthStore()
    let actions: HabitActions
    let today = DayKey(year: 2026, month: 12, day: 8)

    init() throws {
        container = try HabitStoreContainer.make(inMemory: true)
        context = container.mainContext
        actions = HabitActions(context: context, health: health)
    }

    private func waterHabit(unit: VolumeUnit = .fluidOunces, writesToHealth: Bool = true) -> Habit {
        let habit = Habit(name: "Water", kind: .counter, startDay: today)
        habit.target = 64
        habit.unit = unit.rawValue
        habit.isHydration = true
        habit.writesToHealth = writesToHealth
        context.insert(habit)
        return habit
    }

    private func coffee() -> DrinkType {
        let drink = DrinkType(name: "Coffee", symbol: "cup.and.saucer.fill", hydrationPercent: 90,
                              servingAmount: 8, servingUnit: .fluidOunces, caffeinePerServing: 95)
        context.insert(drink)
        return drink
    }

    /// Health writes run in a background task; give them a moment.
    private func settle(until condition: () async -> Bool) async throws {
        for _ in 0..<100 {
            if await condition() { return }
            try await Task.sleep(for: .milliseconds(10))
        }
    }

    @Test func writesWaterAndKeepsTheSampleIDs() async throws {
        let habit = waterHabit()
        actions.add(8, to: habit, on: today)
        let entry = try #require(habit.entries(on: today).first)

        try await settle { !entry.healthSampleIDs.isEmpty }
        #expect(entry.healthSampleIDs.count == 1)
        let saved = await health.samples
        #expect(saved.count == 1)
        #expect(saved.values.first?.water == 8)
        #expect(saved.values.first?.unit == .fluidOunces)
        #expect(await health.authorizationRequests == 1)
    }

    @Test func writesHydratingShareAndCaffeine() async throws {
        let habit = waterHabit()
        actions.add(16, to: habit, on: today, drink: coffee())
        let entry = try #require(habit.entries(on: today).first)

        try await settle { entry.healthSampleIDs.count == 2 }
        let sample = try #require(await health.samples.values.first)
        #expect(sample.water == 14.4)
        #expect(sample.caffeineMilligrams == 190)
        #expect(sample.drinkName == "Coffee")
    }

    @Test func convertsCaffeineAcrossUnits() async throws {
        let habit = waterHabit(unit: .milliliters)
        actions.add(VolumeUnit.fluidOunces.convert(8, to: .milliliters), to: habit, on: today, drink: coffee())
        try await settle { await !health.samples.isEmpty }
        let sample = try #require(await health.samples.values.first)
        #expect(abs(sample.caffeineMilligrams - 95) < 0.001)
    }

    @Test func deletingAnEntryDeletesItsSamples() async throws {
        let habit = waterHabit()
        actions.add(8, to: habit, on: today)
        let entry = try #require(habit.entries(on: today).first)
        try await settle { !entry.healthSampleIDs.isEmpty }

        actions.delete(entry)
        try await settle { await health.samples.isEmpty }
        #expect(await health.samples.isEmpty)
    }

    @Test func undoRightAfterLoggingStillCleansUpHealth() async throws {
        let habit = waterHabit()
        let token = actions.add(8, to: habit, on: today)
        token.perform()  // before the save task has run
        try await Task.sleep(for: .milliseconds(200))
        #expect(await health.samples.isEmpty)
        #expect(habit.entries(on: today).isEmpty)
    }

    @Test func skipsHealthWhenTurnedOff() async throws {
        let habit = waterHabit(writesToHealth: false)
        actions.add(8, to: habit, on: today)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await health.samples.isEmpty)
        #expect(await health.authorizationRequests == 0)
    }

    @Test func skipsHealthForNonDrinkCounters() async throws {
        let habit = Habit(name: "Push-ups", kind: .counter, startDay: today)
        habit.unit = "reps"
        habit.writesToHealth = true
        context.insert(habit)
        actions.add(20, to: habit, on: today)
        try await Task.sleep(for: .milliseconds(100))
        #expect(await health.samples.isEmpty)
    }

    @Test func removeLastEntryAndUndo() async throws {
        let habit = waterHabit()
        actions.add(8, to: habit, on: today)
        actions.add(12, to: habit, on: today)
        try await settle { await health.samples.count == 2 }

        let token = try #require(actions.removeLastEntry(of: habit, on: today))
        #expect(habit.record().value(on: today) == 8)
        try await settle { await health.samples.count == 1 }

        token.perform()
        #expect(habit.record().value(on: today) == 20)
        try await settle { await health.samples.count == 2 }
        #expect(await health.samples.count == 2)
    }

    @Test func deletingAHabitDeletesItsSamples() async throws {
        let habit = waterHabit()
        actions.add(8, to: habit, on: today)
        actions.add(8, to: habit, on: today.adding(days: -1))
        try await settle { await health.samples.count == 2 }

        actions.deleteHabit(habit)
        try await settle { await health.samples.isEmpty }
        #expect(await health.samples.isEmpty)
    }

    @Test func failedSaveKeepsTheEntry() async throws {
        let failing = HabitActions(context: context, health: MockHealthStore(failSaves: true))
        let habit = waterHabit()
        failing.add(8, to: habit, on: today)
        try await Task.sleep(for: .milliseconds(100))
        #expect(habit.record().value(on: today) == 8)
        #expect(habit.entries(on: today).first?.healthSampleIDs.isEmpty == true)
    }
}
