import Foundation
import HabitCore
import SwiftData

// CloudKit-ready from day one: every attribute has a default or is optional,
// no unique constraints, and every relationship is optional with an inverse.
// Enums are stored as raw strings so the schema stays simple and stable.

@Model
public final class HabitGroup {
    public var id: UUID = UUID()
    public var name: String = ""
    public var symbol: String = "folder"
    public var colorToken: String = "blue"
    public var sortOrder: Int = 0
    public var isCollapsed: Bool = false
    /// A `HabitArea` raw value. Its habits are in this area unless they override it.
    public var areaRaw: String = "personal"

    @Relationship(deleteRule: .nullify, inverse: \Habit.group)
    public var habits: [Habit]? = []

    public init(name: String, symbol: String = "folder", colorToken: String = "blue", sortOrder: Int = 0) {
        self.name = name
        self.symbol = symbol
        self.colorToken = colorToken
        self.sortOrder = sortOrder
    }
}

@Model
public final class Habit {
    public var id: UUID = UUID()
    public var name: String = ""
    public var symbol: String = "checkmark"
    public var colorToken: String = "blue"
    public var sortOrder: Int = 0
    public var createdAt: Date = Date()
    public var startDayRaw: String = ""
    public var archivedDayRaw: String? = nil

    public var kindRaw: String = "check"
    /// Daily goal for counters (e.g. 64), 1 for rings, unused for checks.
    public var target: Double = 1
    /// Display unit for counters, e.g. "oz" or "mL".
    public var unit: String = ""
    /// What one tap on "+" adds.
    public var quickAddAmount: Double = 1
    public var ringRaw: String? = nil
    /// A counter that tracks drinks: its unit is a `VolumeUnit` and entries can carry a drink type.
    public var isHydration: Bool = false
    /// Save logged drinks to Apple Health as water (and caffeine).
    public var writesToHealth: Bool = false

    public var scheduleKindRaw: String = "daily"
    public var weekdayMask: Int = 127
    public var timesPerWeek: Int = 3

    public var weight: Double = 1
    public var graceMisses: Int = 1
    public var pausesData: Data? = nil
    /// A `HabitArea` raw value that overrides the group's area; nil follows the group.
    public var areaRaw: String? = nil

    public var group: HabitGroup?

    @Relationship(deleteRule: .cascade, inverse: \HabitEntry.habit)
    public var entries: [HabitEntry]? = []

    public init(name: String, kind: HabitKind = .check, startDay: DayKey, sortOrder: Int = 0) {
        self.name = name
        self.kindRaw = kind.rawValue
        self.startDayRaw = startDay.rawValue
        self.sortOrder = sortOrder
    }
}

@Model
public final class HabitEntry {
    public var id: UUID = UUID()
    public var dayRaw: String = ""
    /// What counts toward the goal: 1 for a check, the hydrating amount for a drink.
    public var value: Double = 0
    /// The amount as logged, before hydration scaling.
    public var rawAmount: Double? = nil
    public var createdAt: Date = Date()
    public var sourceRaw: String = "manual"
    /// HealthKit sample UUIDs written for this entry, comma-separated.
    public var healthSampleIDsRaw: String = ""
    /// For ring entries: the day's goal (500) and unit ("Cal"); `rawAmount` holds the value (320).
    public var goalAmount: Double? = nil
    public var unitLabel: String = ""

    public var habit: Habit?
    public var drinkType: DrinkType?

    public init(day: DayKey, value: Double, rawAmount: Double? = nil, source: EntrySource = .manual) {
        self.dayRaw = day.rawValue
        self.value = value
        self.rawAmount = rawAmount
        self.sourceRaw = source.rawValue
    }
}

@Model
public final class DrinkType {
    public var id: UUID = UUID()
    public var name: String = ""
    public var symbol: String = "drop.fill"
    /// Share of the drink that counts toward the water goal, 0–100.
    public var hydrationPercent: Double = 100
    public var servingAmount: Double = 8
    public var servingUnitRaw: String = "oz"
    public var caffeinePerServing: Double = 0
    public var sortOrder: Int = 0

    @Relationship(deleteRule: .nullify, inverse: \HabitEntry.drinkType)
    public var entries: [HabitEntry]? = []

    public init(
        name: String, symbol: String, hydrationPercent: Double,
        servingAmount: Double, servingUnit: VolumeUnit = .fluidOunces,
        caffeinePerServing: Double = 0, sortOrder: Int = 0
    ) {
        self.name = name
        self.symbol = symbol
        self.hydrationPercent = hydrationPercent
        self.servingAmount = servingAmount
        self.servingUnitRaw = servingUnit.rawValue
        self.caffeinePerServing = caffeinePerServing
        self.sortOrder = sortOrder
    }
}
