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

    // MARK: Activity rings

    /// Asks once for permission to read activity rings. Later calls return at once.
    /// iOS never reveals whether read access was denied; denied just looks like no data.
    func requestActivityAuthorization() async throws

    /// Ring readings for each calendar day in the range that has data.
    func activity(from start: DayKey, through end: DayKey) async throws -> [ActivityDay]

    /// Calls `onChange` whenever new move, exercise or stand data arrives,
    /// including in the background. Safe to call more than once.
    func observeActivityChanges(_ onChange: @escaping @Sendable () -> Void) async
}

/// An in-memory stand-in for HealthKit.
public actor MockHealthStore: HealthStoring {
    public private(set) var samples: [UUID: DrinkSample] = [:]
    public private(set) var authorizationRequests = 0
    public private(set) var activityAuthorizationRequests = 0
    public private(set) var activityDays: [ActivityDay] = []
    private var activityObservers: [@Sendable () -> Void] = []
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

    public func requestActivityAuthorization() async throws {
        activityAuthorizationRequests += 1
    }

    public func activity(from start: DayKey, through end: DayKey) async throws -> [ActivityDay] {
        activityDays.filter { start <= $0.day && $0.day <= end }
    }

    public func observeActivityChanges(_ onChange: @escaping @Sendable () -> Void) async {
        activityObservers.append(onChange)
    }

    /// Test and preview hooks.
    public func setActivity(_ days: [ActivityDay]) {
        activityDays = days
    }

    public func simulateActivityChange() {
        for observer in activityObservers { observer() }
    }
}

public enum MockHealthError: Error {
    case saveFailed
}
