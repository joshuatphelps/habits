import Foundation
import HabitCore
import HealthService
import SwiftData
import Testing
@testable import HabitStore

@MainActor
@Suite("RingSync")
struct RingSyncTests {
    let container: ModelContainer
    let context: ModelContext
    let health = MockHealthStore()
    let sync: RingSync
    let today = DayKey(year: 2026, month: 12, day: 8)

    init() throws {
        container = try HabitStoreContainer.make(inMemory: true)
        context = container.mainContext
        sync = RingSync(context: context, health: health)
    }

    private func ringHabit(_ ring: ActivityRing = .all, start: DayKey? = nil) -> Habit {
        let habit = Habit(name: "Close rings", kind: .ring, startDay: start ?? today.adding(days: -6))
        habit.ring = ring
        habit.graceMisses = 0
        context.insert(habit)
        try? context.save()
        return habit
    }

    /// Exercise and Stand default to closed, so `move` decides whether all rings close.
    private func day(_ offset: Int, move: Double = 0, moveGoal: Double = 500,
                     exercise: Double = 30, stand: Double = 12) -> ActivityDay {
        ActivityDay(
            day: today.adding(days: offset),
            move: RingReading(value: move, goal: moveGoal, unit: "Cal"),
            exercise: RingReading(value: exercise, goal: 30, unit: "min"),
            stand: RingReading(value: stand, goal: 12, unit: "hr"))
    }

    @Test func savesEachDaysProgress() async {
        let habit = ringHabit()
        await health.setActivity([day(-1, move: 520), day(0, move: 250, stand: 3)])
        let changes = await sync.refresh(today: today)

        #expect(changes == 2)
        let record = habit.record(asOf: today)
        #expect(record.isCompleted(on: today.adding(days: -1)))
        #expect(!record.isCompleted(on: today))
        #expect(habit.ringReading(on: today) == RingReading(value: 1, goal: 3, unit: "rings"))
        #expect(await health.activityAuthorizationRequests == 1)
    }

    @Test func updatesInPlaceWithoutDuplicates() async {
        let habit = ringHabit()
        await health.setActivity([day(0, move: 100)])
        await sync.refresh(today: today)
        await health.setActivity([day(0, move: 500)])
        await sync.refresh(today: today)
        #expect(habit.entries(on: today).count == 1)
        #expect(habit.ringReading(on: today)?.value == 3)
        // Nothing new: no changes.
        #expect(await sync.refresh(today: today) == 0)
    }

    @Test func completesOnlyWhenEveryRingCloses() async {
        let habit = ringHabit()
        await health.setActivity([
            day(-2, move: 500, exercise: 30, stand: 12),
            day(-1, move: 900, exercise: 60, stand: 11),
            day(0, move: 499),
        ])
        await sync.refresh(today: today)
        let record = habit.record(asOf: today)
        #expect(record.isCompleted(on: today.adding(days: -2)))
        #expect(!record.isCompleted(on: today.adding(days: -1)))
        #expect(!record.isCompleted(on: today))
    }

    @Test func singleRingHabitsMoveToAllRings() async {
        let habit = ringHabit(.move)
        // A reading cached the old way, for the Move ring only.
        let old = HabitEntry(day: today.adding(days: -10), value: 1, rawAmount: 500, source: .health)
        context.insert(old)
        old.habit = habit
        await health.setActivity([day(0, move: 500, stand: 2)])
        await sync.refresh(today: today)

        #expect(habit.ring == .all)
        #expect(habit.liveEntries.count == 1)
        #expect(!habit.record(asOf: today).isCompleted(on: today))
    }

    @Test func skipsDaysBeforeStart() async {
        let habit = ringHabit(start: today.adding(days: -1))
        await health.setActivity([
            day(-3, move: 500),
            day(-1, move: 300, moveGoal: 0),
            day(0, move: 500),
        ])
        // A ring without a goal is left out rather than skipping the day.
        await sync.refresh(today: today)
        #expect(habit.liveEntries.count == 2)
        #expect(habit.entries(on: today).count == 1)
        #expect(habit.record(asOf: today).isCompleted(on: today.adding(days: -1)))
    }

    @Test func ignoresArchivedAndOtherHabits() async {
        let archived = ringHabit()
        archived.archivedDay = today
        let check = Habit(name: "Read", kind: .check, startDay: today)
        context.insert(check)
        try? context.save()
        await health.setActivity([day(0, move: 500)])

        #expect(await sync.refresh(today: today) == 0)
        #expect(archived.liveEntries.isEmpty)
        #expect(check.liveEntries.isEmpty)
    }

    @Test func noRingHabitsMeansNoHealthRequest() async {
        await sync.refresh(today: today)
        #expect(await health.activityAuthorizationRequests == 0)
    }

    @Test func daysWithoutWatchDataAreNeitherDoneNorMissed() async {
        let habit = ringHabit(start: today.adding(days: -4))
        // Closed on days -4, -3 and -1; no watch on day -2; no data yet today.
        await health.setActivity([day(-4, move: 500), day(-3, move: 500), day(-1, move: 500)])
        await sync.refresh(today: today)

        let record = habit.record(asOf: today)
        #expect(!record.isActive(on: today.adding(days: -2)))
        #expect(!record.isActive(on: today))
        let streak = StreakEngine().streak(for: record, asOf: today, dayIsOver: true)
        #expect(streak.current == 3)
    }

    @Test func aRingThatStaysOpenIsAMiss() async {
        let habit = ringHabit(start: today.adding(days: -2))
        await health.setActivity([day(-2, move: 500), day(-1, move: 100), day(0, move: 500)])
        await sync.refresh(today: today)
        let streak = StreakEngine().streak(for: habit.record(asOf: today), asOf: today)
        #expect(streak.current == 1)
        #expect(streak.best == 1)
    }

    @Test func clearReadingsRemovesHealthEntriesOnly() async {
        let habit = ringHabit()
        await health.setActivity([day(0, move: 500)])
        await sync.refresh(today: today)
        let manual = HabitEntry(day: today.adding(days: -1), value: 1)
        context.insert(manual)
        manual.habit = habit

        sync.clearReadings(for: habit)
        #expect(habit.liveEntries.count == 1)
        #expect(habit.liveEntries.first?.source == .manual)
    }

    @Test func observedChangesTriggerARefresh() async throws {
        _ = ringHabit()
        sync.startObserving()
        try await Task.sleep(for: .milliseconds(50))  // let the observer register
        await health.simulateActivityChange()

        // The refresh is debounced by 2 seconds and uses the real "today",
        // so only check that it ran.
        for _ in 0..<100 {
            if await health.activityAuthorizationRequests > 0 { break }
            try await Task.sleep(for: .milliseconds(50))
        }
        #expect(await health.activityAuthorizationRequests == 1)
    }
}
