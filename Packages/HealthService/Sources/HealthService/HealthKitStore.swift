#if canImport(HealthKit)
import Foundation
import HabitCore
import HealthKit

/// Writes drinks to Apple Health. Activity-ring reads join in the next phase.
public final class HealthKitStore: HealthStoring, @unchecked Sendable {
    // HKHealthStore is thread-safe; Apple recommends one per app.
    private let store = HKHealthStore()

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
