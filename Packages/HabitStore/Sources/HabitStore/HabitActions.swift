import Foundation
import HabitCore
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

/// Every change to habit data goes through here, so saving, widget reloads
/// and (later) the iCloud Drive snapshot and HealthKit writes happen in one place.
@MainActor
public struct HabitActions {
    public let context: ModelContext

    public init(context: ModelContext) {
        self.context = context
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
    @discardableResult
    public func add(_ amount: Double, to habit: Habit, on day: DayKey, drink: DrinkType? = nil) -> UndoToken {
        let counted = drink.map {
            DrinkMath.hydratingAmount(amount: amount, hydrationPercent: $0.hydrationPercent)
        } ?? amount
        let entry = insertEntry(for: habit, day: day, value: counted, rawAmount: amount, drink: drink)
        commit()
        let what = drink.map { " of \($0.name.lowercased())" } ?? ""
        return UndoToken(message: "Added \(amount.formatted()) \(habit.unit)\(what)") { delete(entry) }
    }

    public func delete(_ entry: HabitEntry) {
        context.delete(entry)
        commit()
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

    /// Deletes the habit and all of its history.
    public func deleteHabit(_ habit: Habit) {
        context.delete(habit)
        commit()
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
