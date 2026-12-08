#if canImport(HealthKit)
import Foundation
import HabitCore
import HealthKit
import os

/// Writes drinks to Apple Health and reads activity rings.
public final class HealthKitStore: HealthStoring, @unchecked Sendable {
    // HKHealthStore is thread-safe; Apple recommends one per app.
    private let store = HKHealthStore()
    private let isObserving = OSAllocatedUnfairLock(initialState: false)

    public init() {}

    public var isAvailable: Bool { HKHealthStore.isHealthDataAvailable() }

    // Computed rather than stored, so Swift 6 doesn't flag shared mutable state.
    private static var water: HKQuantityType { HKQuantityType(.dietaryWater) }
    private static var caffeine: HKQuantityType { HKQuantityType(.dietaryCaffeine) }
    private static let metadataDrinkKey = "HabitsDrinkName"

    public func requestDrinkAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(
            toShare: [Self.water, Self.caffeine],
            read: [Self.water])
    }

    public func save(_ drink: DrinkSample) async throws -> [UUID] {
        guard isAvailable else { return [] }
        var metadata: [String: Any] = [:]
        if let name = drink.drinkName { metadata[Self.metadataDrinkKey] = name }

        var samples: [HKQuantitySample] = []
        if drink.water > 0, store.authorizationStatus(for: Self.water) == .sharingAuthorized {
            samples.append(HKQuantitySample(
                type: Self.water,
                quantity: HKQuantity(unit: drink.unit.healthUnit, doubleValue: drink.water),
                start: drink.date, end: drink.date, metadata: metadata))
        }
        if drink.caffeineMilligrams > 0, store.authorizationStatus(for: Self.caffeine) == .sharingAuthorized {
            samples.append(HKQuantitySample(
                type: Self.caffeine,
                quantity: HKQuantity(unit: .gramUnit(with: .milli), doubleValue: drink.caffeineMilligrams),
                start: drink.date, end: drink.date, metadata: metadata))
        }
        guard !samples.isEmpty else { return [] }
        try await store.save(samples)
        return samples.map(\.uuid)
    }

    public func deleteSamples(_ ids: [UUID]) async throws {
        guard isAvailable, !ids.isEmpty else { return }
        let predicate = HKQuery.predicateForObjects(with: Set(ids))
        for type in [Self.water, Self.caffeine] {
            try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<Void, any Error>) in
                store.deleteObjects(of: type, predicate: predicate) { _, _, error in
                    if let error {
                        continuation.resume(throwing: error)
                    } else {
                        continuation.resume()
                    }
                }
            }
        }
    }

    public func preferredVolumeUnit() async -> VolumeUnit? {
        guard isAvailable,
              let units = try? await store.preferredUnits(for: [Self.water]),
              let unit = units[Self.water]
        else { return nil }
        return VolumeUnit.allCases.first { $0.healthUnit == unit }
    }
}

// MARK: - Activity rings

extension HealthKitStore {
    private static var activityReadTypes: Set<HKObjectType> {
        [
            HKObjectType.activitySummaryType(),
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.appleExerciseTime),
            HKQuantityType(.appleMoveTime),
            HKCategoryType(.appleStandHour),
        ]
    }

    /// Sample types whose changes mean the rings moved.
    private static var observedTypes: [HKSampleType] {
        [
            HKQuantityType(.activeEnergyBurned),
            HKQuantityType(.appleExerciseTime),
            HKCategoryType(.appleStandHour),
        ]
    }

    public func requestActivityAuthorization() async throws {
        guard isAvailable else { return }
        try await store.requestAuthorization(toShare: [], read: Self.activityReadTypes)
    }

    public func activity(from start: DayKey, through end: DayKey) async throws -> [ActivityDay] {
        guard isAvailable, start <= end else { return [] }
        let calendar: Calendar = {
            var calendar = Calendar(identifier: .gregorian)
            calendar.timeZone = .current
            return calendar
        }()
        var startComponents = DateComponents(year: start.year, month: start.month, day: start.day)
        startComponents.calendar = calendar
        var endComponents = DateComponents(year: end.year, month: end.month, day: end.day)
        endComponents.calendar = calendar
        let predicate = HKQuery.predicate(forActivitySummariesBetweenStart: startComponents, end: endComponents)

        return try await withCheckedThrowingContinuation { (continuation: CheckedContinuation<[ActivityDay], any Error>) in
            let query = HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
                if let error {
                    if let healthError = error as? HKError, healthError.code == .errorNoData {
                        continuation.resume(returning: [])
                    } else {
                        continuation.resume(throwing: error)
                    }
                    return
                }
                let days = (summaries ?? []).compactMap { Self.activityDay(from: $0, calendar: calendar) }
                continuation.resume(returning: days)
            }
            store.execute(query)
        }
    }

    public func observeActivityChanges(_ onChange: @escaping @Sendable () -> Void) async {
        guard isAvailable else { return }
        let first = isObserving.withLock { started in
            if started { return false }
            started = true
            return true
        }
        guard first else { return }

        for type in Self.observedTypes {
            let query = HKObserverQuery(sampleType: type, predicate: nil) { _, completion, error in
                if error == nil { onChange() }
                // Tells HealthKit the update was handled, so background delivery continues.
                completion()
            }
            store.execute(query)
            // Needs the HealthKit background-delivery entitlement. Fails quietly
            // until read access is granted.
            try? await store.enableBackgroundDelivery(for: type, frequency: .immediate)
        }
    }

    static func activityDay(from summary: HKActivitySummary, calendar: Calendar) -> ActivityDay? {
        let parts = summary.dateComponents(for: calendar)
        guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }

        let move: RingReading
        if summary.activityMoveMode == .appleMoveTime {
            move = RingReading(
                value: summary.appleMoveTime.doubleValue(for: .minute()),
                goal: summary.appleMoveTimeGoal.doubleValue(for: .minute()),
                unit: "min")
        } else {
            move = RingReading(
                value: summary.activeEnergyBurned.doubleValue(for: .kilocalorie()),
                goal: summary.activeEnergyBurnedGoal.doubleValue(for: .kilocalorie()),
                unit: "Cal")
        }
        let exercise = RingReading(
            value: summary.appleExerciseTime.doubleValue(for: .minute()),
            goal: summary.exerciseTimeGoal?.doubleValue(for: .minute()) ?? 30,
            unit: "min")
        let stand = RingReading(
            value: summary.appleStandHours.doubleValue(for: .count()),
            goal: summary.standHoursGoal?.doubleValue(for: .count()) ?? 12,
            unit: "hr")

        return ActivityDay(
            day: DayKey(year: year, month: month, day: day),
            move: move, exercise: exercise, stand: stand)
    }
}

extension VolumeUnit {
    var healthUnit: HKUnit {
        switch self {
        case .fluidOunces: return .fluidOunceUS()
        case .milliliters: return .literUnit(with: .milli)
        case .liters: return .liter()
        }
    }
}
#endif
