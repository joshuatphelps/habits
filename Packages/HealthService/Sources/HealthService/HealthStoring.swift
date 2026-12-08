import Foundation
import HabitCore

/// One logged drink as Apple Health sees it.
public struct DrinkSample: Hashable, Sendable {
    /// The hydrating amount, written as dietary water. 0 writes no water sample.
    public var water: Double
    public var unit: VolumeUnit
    /// Written as dietary caffeine. 0 writes no caffeine sample.
    public var caffeineMilligrams: Double
    public var date: Date
    public var drinkName: String?

    public init(water: Double, unit: VolumeUnit, caffeineMilligrams: Double = 0, date: Date, drinkName: String? = nil) {
        self.water = water
        self.unit = unit
        self.caffeineMilligrams = caffeineMilligrams
        self.date = date
        self.drinkName = drinkName
    }
}

/// The app's only view of HealthKit. The real store is `HealthKitStore`;
/// previews and tests use `MockHealthStore`.
public protocol HealthStoring: Sendable {
    /// False on devices without Health data (some iPads, Macs).
    var isAvailable: Bool { get }

    /// Asks once for permission to write water and caffeine. Later calls return at once.
    func requestDrinkAuthorization() async throws

    /// Saves the drink and returns the UUIDs of the samples written.
    func save(_ drink: DrinkSample) async throws -> [UUID]

    /// Deletes samples this app wrote, by UUID.
    func deleteSamples(_ ids: [UUID]) async throws

    /// The volume unit the user picked in the Health app, if any.
    func preferredVolumeUnit() async -> VolumeUnit?
}

/// An in-memory stand-in for HealthKit.
public actor MockHealthStore: HealthStoring {
    public private(set) var samples: [UUID: DrinkSample] = [:]
    public private(set) var authorizationRequests = 0
    private let failSaves: Bool

    public init(failSaves: Bool = false) {
        self.failSaves = failSaves
    }

    public nonisolated var isAvailable: Bool { true }

    public func requestDrinkAuthorization() async throws {
        authorizationRequests += 1
    }

    public func save(_ drink: DrinkSample) async throws -> [UUID] {
        if failSaves { throw MockHealthError.saveFailed }
        var ids: [UUID] = []
        if drink.water > 0 { ids.append(UUID()) }
        if drink.caffeineMilligrams > 0 { ids.append(UUID()) }
        for id in ids { samples[id] = drink }
        return ids
    }

    public func deleteSamples(_ ids: [UUID]) async throws {
        for id in ids { samples[id] = nil }
    }

    public func preferredVolumeUnit() async -> VolumeUnit? { nil }
}

public enum MockHealthError: Error {
    case saveFailed
}
