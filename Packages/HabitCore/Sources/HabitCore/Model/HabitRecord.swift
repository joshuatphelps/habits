import Foundation

/// When a habit is due. A habit is done at most once per day.
public enum Schedule: Hashable, Codable, Sendable {
    case daily
    case weekdays(Set<Weekday>)
    case timesPerWeek(Int)
}

/// What "done for the day" means.
public enum Goal: Hashable, Codable, Sendable {
    /// Tap to complete. Stored as a value of 1.
    case binary
    /// Done when the day's total reaches `target` (e.g. 64 oz of water).
    case quantity(target: Double)

    public var target: Double {
        switch self {
        case .binary:
            return 1
        case .quantity(let target):
            return max(target, .ulpOfOne)
        }
    }
}

/// An inclusive range of days, used for pauses and vacations.
public struct DayRange: Hashable, Codable, Sendable {
    public var start: DayKey
    public var end: DayKey

    public init(start: DayKey, end: DayKey) {
        self.start = min(start, end)
        self.end = max(start, end)
    }

    public func contains(_ day: DayKey) -> Bool {
        start <= day && day <= end
    }
}

/// A plain-value view of one habit and its daily totals: everything the
/// schedule, streak and score engines need, with no SwiftData or UI.
public struct HabitRecord: Hashable, Sendable, Identifiable {
    public var id: UUID
    public var schedule: Schedule
    public var goal: Goal
    /// How much this habit counts toward the daily score. 0 leaves it out.
    public var weight: Double
    /// How many consecutive misses a streak survives. Two in a row reset it when this is 1.
    public var graceMisses: Int
    /// The first day the habit exists.
    public var startDay: DayKey
    /// The first day the habit no longer exists, if archived.
    public var archivedDay: DayKey?
    public var pauses: [DayRange]
    /// Total logged per day: 1 for a completed binary habit, the amount for a quantity habit.
    public var values: [DayKey: Double]

    public init(
        id: UUID = UUID(),
        schedule: Schedule = .daily,
        goal: Goal = .binary,
        weight: Double = 1,
        graceMisses: Int = 1,
        startDay: DayKey,
        archivedDay: DayKey? = nil,
        pauses: [DayRange] = [],
        values: [DayKey: Double] = [:]
    ) {
        self.id = id
        self.schedule = schedule
        self.goal = goal
        self.weight = weight
        self.graceMisses = max(0, graceMisses)
        self.startDay = startDay
        self.archivedDay = archivedDay
        self.pauses = pauses
        self.values = values
    }

    public func value(on day: DayKey) -> Double {
        values[day] ?? 0
    }

    /// 0...1 progress toward the day's goal.
    public func progress(on day: DayKey) -> Double {
        min(max(value(on: day) / goal.target, 0), 1)
    }

    public func isCompleted(on day: DayKey) -> Bool {
        value(on: day) >= goal.target - 1e-9
    }

    /// False before the start day, from the archive day on, and while paused.
    public func isActive(on day: DayKey) -> Bool {
        guard day >= startDay else { return false }
        if let archivedDay, day >= archivedDay { return false }
        return !pauses.contains { $0.contains(day) }
    }
}
