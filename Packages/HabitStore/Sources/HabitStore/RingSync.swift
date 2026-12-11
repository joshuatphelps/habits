import Foundation
import HabitCore
import HealthService
import Observation
import os
import SwiftData

private let logger = Logger(subsystem: "Habits", category: "RingSync")

/// Keeps ring habits in step with Apple Health. It reads each day's ring
/// readings and saves them as `.health` entries (value = progress, 1 = closed),
/// so streaks, scores, history and widgets work offline and fast.
///
/// Every ring habit tracks all rings: it is done when every ring closes.
@MainActor
@Observable
public final class RingSync {
    @ObservationIgnored private let context: ModelContext
    @ObservationIgnored private let health: any HealthStoring
    @ObservationIgnored private var refreshTask: Task<Void, Never>?
    @ObservationIgnored private var isObserving = false

    /// How far back to read when refreshing.
    @ObservationIgnored public var lookbackDays = 60

    /// The full Move, Exercise and Stand readings from the last refresh, by day.
    /// Entries keep only the closed-ring count; this is for drawing the rings.
    public private(set) var activity: [DayKey: ActivityDay] = [:]

    public init(context: ModelContext, health: any HealthStoring) {
        self.context = context
        self.health = health
    }

    /// Starts listening for ring changes, including background deliveries.
    /// Call once at launch, as HealthKit expects observers to be registered early.
    public func startObserving() {
        guard !isObserving else { return }
        isObserving = true
        let health = self.health
        Task { [weak self] in
            await health.observeActivityChanges { [weak self] in
                Task { @MainActor in self?.scheduleRefresh() }
            }
        }
    }

    /// Coalesces bursts of changes (the watch syncs several samples at once).
    public func scheduleRefresh(after delay: Duration = .seconds(2)) {
        refreshTask?.cancel()
        refreshTask = Task { [weak self] in
            try? await Task.sleep(for: delay)
            guard !Task.isCancelled else { return }
            await self?.refresh()
        }
    }

    /// Reads rings from Health and updates entries. Returns how many entries changed.
    @discardableResult
    public func refresh(today: DayKey = DayKey(date: .now)) async -> Int {
        let habits = ringHabits()
        guard let earliest = habits.map(\.startDay).min() else { return 0 }
        let start = max(earliest, today.adding(days: -lookbackDays))
        guard start <= today else { return 0 }
        do {
            try await health.requestActivityAuthorization()
            let days = try await health.activity(from: start, through: today)
            let byDay = Dictionary(days.map { ($0.day, $0) }, uniquingKeysWith: { _, last in last })
            if byDay != activity { activity = byDay }
            return apply(days, to: habits)
        } catch {
            logger.error("Reading activity rings failed: \(error.localizedDescription, privacy: .public)")
            return 0
        }
    }

    /// Creates or updates one `.health` entry per ring habit per day with data.
    @discardableResult
    func apply(_ days: [ActivityDay], to habits: [Habit]) -> Int {
        var changes = 0
        for habit in habits where !habit.isDeleted {
            if habit.ring != .all {
                // Older habits tracked a single ring; re-read their history as all rings.
                removeReadings(for: habit)
                habit.ring = .all
                changes += 1
            }
            for activity in days where activity.day >= habit.startDay {
                guard let reading = activity.reading(for: .all), let progress = reading.progress else { continue }
                // Two devices reading the same Health data each save a reading;
                // after iCloud sync keep one (smallest id, so every device agrees).
                let readings = habit.entries(on: activity.day)
                    .filter { $0.source == .health }
                    .sorted { $0.id.uuidString < $1.id.uuidString }
                for extra in readings.dropFirst() {
                    context.delete(extra)
                    changes += 1
                }
                if let entry = readings.first {
                    guard entry.value != progress || entry.rawAmount != reading.value
                        || entry.goalAmount != reading.goal || entry.unitLabel != reading.unit
                    else { continue }
                    entry.value = progress
                    entry.rawAmount = reading.value
                    entry.goalAmount = reading.goal
                    entry.unitLabel = reading.unit
                } else {
                    let entry = HabitEntry(day: activity.day, value: progress, rawAmount: reading.value, source: .health)
                    entry.goalAmount = reading.goal
                    entry.unitLabel = reading.unit
                    context.insert(entry)
                    entry.habit = habit
                }
                changes += 1
            }
        }
        if changes > 0 { HabitActions(context: context).commit() }
        return changes
    }

    /// Drops cached readings, e.g. after a habit switches to a different ring.
    public func clearReadings(for habit: Habit) {
        removeReadings(for: habit)
        HabitActions(context: context).commit()
    }

    private func removeReadings(for habit: Habit) {
        for entry in habit.liveEntries where entry.source == .health {
            context.delete(entry)
        }
    }

    private func ringHabits() -> [Habit] {
        let ringKind = HabitKind.ring.rawValue
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate<Habit> { $0.kindRaw == ringKind && $0.archivedDayRaw == nil })
        return (try? context.fetch(descriptor)) ?? []
    }
}
