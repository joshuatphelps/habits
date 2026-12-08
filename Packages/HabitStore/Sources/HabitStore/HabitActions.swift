import Foundation
import HabitCore
import HealthService
import os
import SwiftData
#if canImport(WidgetKit)
import WidgetKit
#endif

/// Something the user can take back from the undo toast.
public struct UndoToken: Identifiable {
    public let id = UUID()
    public let message: String
    public let perform: @MainActor () -> Void

    public init(message: String, perform: @escaping @MainActor () -> Void) {
        self.message = message
        self.perform = perform
    }
}

private let logger = Logger(subsystem: "Habits", category: "HealthSync")

/// Every change to habit data goes through here, so saving, widget reloads,
/// Apple Health writes and (later) the iCloud Drive snapshot happen in one place.
@MainActor
public struct HabitActions {
    public let context: ModelContext
    /// nil in places that never touch Health (and in most tests).
    public let health: (any HealthStoring)?

    public init(context: ModelContext, health: (any HealthStoring)? = nil) {
        self.context = context
        self.health = health
    }

    // MARK: Logging

    /// Completes a check habit for `day`, or clears it if already complete.
    @discardableResult
    public func toggle(_ habit: Habit, on day: DayKey) -> UndoToken {
        let existing = habit.entries(on: day)
        if existing.isEmpty {
            let entry = insertEntry(for: habit, day: day, value: 1)
            commit()
            return UndoToken(message: "Completed \(habit.name)") { delete(entry) }
        }
        let snapshots = existing.map(EntrySnapshot.init)
        for entry in existing { context.delete(entry) }
        commit()
        return UndoToken(message: "Cleared \(habit.name)") { restore(snapshots, to: habit) }
    }

    /// Logs `amount` toward a counter habit. With a drink, only its hydrating
    /// share counts toward the goal; the logged amount is kept as `rawAmount`.
    ///
    /// Drink-tracking habits with `writesToHealth` also save the hydrating
    /// amount as water (plus any caffeine) to Apple Health, in the background.
    /// The sample IDs are kept on the entry so deleting it removes them again.
    @discardableResult
    public func add(
        _ amount: Double, to habit: Habit, on day: DayKey,
        drink: DrinkType? = nil, at time: Date = .now
    ) -> UndoToken {
        let counted = drink.map {
            DrinkMath.hydratingAmount(amount: amount, hydrationPercent: $0.hydrationPercent)
        } ?? amount
        let entry = insertEntry(for: habit, day: day, value: counted, rawAmount: amount, drink: drink)
        entry.createdAt = time
        commit()
        saveToHealth(entry, habit: habit, amount: amount, counted: counted, drink: drink, time: time)

        let what = drink.map { " of \($0.name.lowercased())" } ?? ""
        return UndoToken(message: "Added \(amount.formatted()) \(habit.unit)\(what)") { delete(entry) }
    }

    /// Removes the most recent entry for `day`; undo logs it again.
    @discardableResult
    public func removeLastEntry(of habit: Habit, on day: DayKey) -> UndoToken? {
        guard let last = habit.entries(on: day).last else { return nil }
        let amount = last.rawAmount ?? last.value
        let drink = last.drinkType
        let time = last.createdAt
        delete(last)
        return UndoToken(message: "Removed \(amount.formatted()) \(habit.unit)") {
            add(amount, to: habit, on: day, drink: drink, at: time)
        }
    }

    /// Deletes an entry and any Health samples it wrote.
    public func delete(_ entry: HabitEntry) {
        let sampleIDs = entry.healthSampleIDs
        context.delete(entry)
        commit()
        removeFromHealth(sampleIDs)
    }

    // MARK: Habits and groups

    public func nextHabitSortOrder() -> Int {
        var descriptor = FetchDescriptor<Habit>(sortBy: [SortDescriptor(\.sortOrder, order: .reverse)])
        descriptor.fetchLimit = 1
        return ((try? context.fetch(descriptor))?.first?.sortOrder ?? -1) + 1
    }

    public func nextGroupSortOrder() -> Int {
        var descriptor = FetchDescriptor<HabitGroup>(sortBy: [SortDescriptor(\.sortOrder, order: .reverse)])
        descriptor.fetchLimit = 1
        return ((try? context.fetch(descriptor))?.first?.sortOrder ?? -1) + 1
    }

    /// Stores the order the user dragged habits into.
    public func setOrder(_ habits: [Habit]) {
        for (index, habit) in habits.enumerated() { habit.sortOrder = index }
        commit()
    }

    public func setOrder(_ groups: [HabitGroup]) {
        for (index, group) in groups.enumerated() { group.sortOrder = index }
        commit()
    }

    /// Hides the habit from `day` on and keeps its history.
    @discardableResult
    public func archive(_ habit: Habit, on day: DayKey) -> UndoToken {
        habit.archivedDay = day
        commit()
        return UndoToken(message: "Archived \(habit.name)") {
            habit.archivedDay = nil
            commit()
        }
    }

    public func unarchive(_ habit: Habit) {
        habit.archivedDay = nil
        commit()
    }

    /// Deletes the habit, all of its history, and the Health samples it wrote.
    public func deleteHabit(_ habit: Habit) {
        let sampleIDs = habit.liveEntries.flatMap(\.healthSampleIDs)
        context.delete(habit)
        commit()
        removeFromHealth(sampleIDs)
    }

    /// Deletes the group; its habits become ungrouped.
    public func deleteGroup(_ group: HabitGroup) {
        for habit in group.habits ?? [] { habit.group = nil }
        context.delete(group)
        commit()
    }

    // MARK: Saving

    public func commit() {
        do {
            if context.hasChanges { try context.save() }
        } catch {
            assertionFailure("Saving habits failed: \(error)")
        }
        #if canImport(WidgetKit)
        WidgetCenter.shared.reloadAllTimelines()
        #endif
    }

    // MARK: Apple Health

    private func saveToHealth(
        _ entry: HabitEntry, habit: Habit, amount: Double, counted: Double, drink: DrinkType?, time: Date
    ) {
        guard let health, habit.writesToHealth, let unit = habit.volumeUnit else { return }
        let sample = DrinkSample(
            water: counted,
            unit: unit,
            caffeineMilligrams: drink?.caffeine(in: amount, unit: unit) ?? 0,
            date: time,
            drinkName: drink?.name)
        Task {
            do {
                // Shows the permission sheet the first time; returns at once after that.
                try await health.requestDrinkAuthorization()
                let ids = try await health.save(sample)
                if entry.isDeleted || entry.modelContext == nil {
                    // Undone while the save was in flight.
                    try await health.deleteSamples(ids)
                    return
                }
                entry.healthSampleIDs = ids
                commit()
            } catch {
                logger.error("Saving a drink to Health failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    private func removeFromHealth(_ ids: [UUID]) {
        guard let health, !ids.isEmpty else { return }
        Task {
            do {
                try await health.deleteSamples(ids)
            } catch {
                logger.error("Deleting Health samples failed: \(error.localizedDescription, privacy: .public)")
            }
        }
    }

    // MARK: Private

    private func insertEntry(
        for habit: Habit, day: DayKey, value: Double,
        rawAmount: Double? = nil, drink: DrinkType? = nil, source: EntrySource = .manual
    ) -> HabitEntry {
        let entry = HabitEntry(day: day, value: value, rawAmount: rawAmount, source: source)
        context.insert(entry)
        entry.habit = habit
        entry.drinkType = drink
        return entry
    }

    private func restore(_ snapshots: [EntrySnapshot], to habit: Habit) {
        for snapshot in snapshots {
            let entry = HabitEntry(
                day: DayKey(rawValue: snapshot.dayRaw) ?? habit.startDay,
                value: snapshot.value,
                rawAmount: snapshot.rawAmount,
                source: snapshot.source)
            entry.createdAt = snapshot.createdAt
            entry.healthSampleIDsRaw = snapshot.healthSampleIDsRaw
            context.insert(entry)
            entry.habit = habit
            entry.drinkType = snapshot.drinkType
        }
        commit()
    }
}

/// Enough of a deleted entry to put it back.
private struct EntrySnapshot {
    let dayRaw: String
    let value: Double
    let rawAmount: Double?
    let createdAt: Date
    let source: EntrySource
    let healthSampleIDsRaw: String
    let drinkType: DrinkType?

    init(_ entry: HabitEntry) {
        dayRaw = entry.dayRaw
        value = entry.value
        rawAmount = entry.rawAmount
        createdAt = entry.createdAt
        source = entry.source
        healthSampleIDsRaw = entry.healthSampleIDsRaw
        drinkType = entry.drinkType
    }
}
