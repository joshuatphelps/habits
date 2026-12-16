import Foundation
import HabitCore
import SwiftData

// Typed views over the raw stored fields, and the bridge to HabitCore.

extension HabitGroup {
    public var area: HabitArea {
        get { HabitArea(rawValue: areaRaw) ?? .personal }
        set { areaRaw = newValue.rawValue }
    }
}

extension Habit {
    /// The habit's own area, or nil to follow its group.
    public var areaOverride: HabitArea? {
        get { areaRaw.flatMap(HabitArea.init(rawValue:)) }
        set { areaRaw = newValue?.rawValue }
    }

    /// The area the habit shows in: its own, else its group's. Ungrouped habits are personal.
    public var area: HabitArea {
        areaOverride ?? group?.area ?? .personal
    }

    public var kind: HabitKind {
        get { HabitKind(rawValue: kindRaw) ?? .check }
        set { kindRaw = newValue.rawValue }
    }

    public var ring: ActivityRing? {
        get { ringRaw.flatMap(ActivityRing.init(rawValue:)) }
        set { ringRaw = newValue?.rawValue }
    }

    public var schedule: Schedule {
        get {
            switch ScheduleKind(rawValue: scheduleKindRaw) ?? .daily {
            case .daily:
                return .daily
            case .weekdays:
                return .weekdays(Weekday.days(fromMask: weekdayMask))
            case .timesPerWeek:
                return .timesPerWeek(min(max(timesPerWeek, 1), 7))
            }
        }
        set {
            switch newValue {
            case .daily:
                scheduleKindRaw = ScheduleKind.daily.rawValue
            case .weekdays(let days):
                scheduleKindRaw = ScheduleKind.weekdays.rawValue
                weekdayMask = Weekday.mask(for: days)
            case .timesPerWeek(let count):
                scheduleKindRaw = ScheduleKind.timesPerWeek.rawValue
                timesPerWeek = count
            }
        }
    }

    /// The volume unit of a drink-tracking counter, or nil for other habits.
    public var volumeUnit: VolumeUnit? {
        isHydration ? VolumeUnit(rawValue: unit) : nil
    }

    public var goal: Goal {
        kind == .check ? .binary : .quantity(target: target)
    }

    public var startDay: DayKey {
        get { DayKey(rawValue: startDayRaw) ?? DayKey(date: createdAt) }
        set { startDayRaw = newValue.rawValue }
    }

    public var archivedDay: DayKey? {
        get { archivedDayRaw.flatMap(DayKey.init(rawValue:)) }
        set { archivedDayRaw = newValue?.rawValue }
    }

    public var pauses: [DayRange] {
        get {
            guard let pausesData else { return [] }
            return (try? JSONDecoder().decode([DayRange].self, from: pausesData)) ?? []
        }
        set {
            pausesData = newValue.isEmpty ? nil : try? JSONEncoder().encode(newValue)
        }
    }

    /// Live entries (excluding ones deleted but not yet saved).
    public var liveEntries: [HabitEntry] {
        (entries ?? []).filter { !$0.isDeleted }
    }

    public func entries(on day: DayKey) -> [HabitEntry] {
        let key = day.rawValue
        return liveEntries
            .filter { $0.dayRaw == key }
            .sorted { $0.createdAt < $1.createdAt }
    }

    /// A plain-value snapshot for the schedule, streak and score engines.
    ///
    /// Ring habits treat days with no Apple Watch data as paused, so a day
    /// without the watch is neither done nor missed.
    public func record(asOf today: DayKey = DayKey(date: .now)) -> HabitRecord {
        var values: [DayKey: Double] = [:]
        for entry in liveEntries {
            guard let day = entry.day else { continue }
            values[day, default: 0] += entry.value
        }
        var pauses = self.pauses
        if kind == .ring {
            pauses += DayRange.gaps(in: Set(values.keys), from: startDay, through: max(today, startDay))
        }
        return HabitRecord(
            id: id,
            schedule: schedule,
            goal: goal,
            weight: weight,
            graceMisses: graceMisses,
            startDay: startDay,
            archivedDay: archivedDay,
            pauses: pauses,
            values: values
        )
    }

    /// Today's ring reading, if the habit is a ring habit and Health had data.
    public func ringReading(on day: DayKey) -> RingReading? {
        guard kind == .ring,
              let entry = entries(on: day).first(where: { $0.source == .health }),
              let value = entry.rawAmount, let goal = entry.goalAmount
        else { return nil }
        return RingReading(value: value, goal: goal, unit: entry.unitLabel)
    }
}

extension DrinkType {
    public var servingUnit: VolumeUnit {
        get { VolumeUnit(rawValue: servingUnitRaw) ?? .fluidOunces }
        set { servingUnitRaw = newValue.rawValue }
    }

    /// Caffeine in `amount` (given in `unit`) of this drink, in milligrams.
    public func caffeine(in amount: Double, unit: VolumeUnit) -> Double {
        DrinkMath.caffeine(
            amount: unit.convert(amount, to: servingUnit),
            servingAmount: servingAmount,
            caffeinePerServing: caffeinePerServing)
    }
}

extension HabitEntry {
    public var day: DayKey? { DayKey(rawValue: dayRaw) }

    public var source: EntrySource {
        EntrySource(rawValue: sourceRaw) ?? .manual
    }

    public var healthSampleIDs: [UUID] {
        get { healthSampleIDsRaw.split(separator: ",").compactMap { UUID(uuidString: String($0)) } }
        set { healthSampleIDsRaw = newValue.map(\.uuidString).joined(separator: ",") }
    }
}
