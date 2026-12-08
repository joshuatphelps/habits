import Foundation
import SwiftData

public enum HabitStoreContainer {
    public static var schema: Schema {
        Schema([HabitGroup.self, Habit.self, HabitEntry.self, DrinkType.self])
    }

    /// The app's store. `groupContainer: .automatic` uses the first App Group
    /// in the entitlements, so widgets can open the same store later.
    /// iCloud sync stays off until phase 6 (`cloudKitDatabase: .automatic`).
    public static func make(inMemory: Bool = false) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            groupContainer: .automatic,
            cloudKitDatabase: .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }
}

/// Defaults a counter habit uses for the device's measurement system.
public struct VolumeDefaults: Sendable {
    public let unit: String
    public let dailyTarget: Double
    public let quickAdd: Double

    public static var current: VolumeDefaults {
        Locale.current.measurementSystem == .us
            ? VolumeDefaults(unit: "oz", dailyTarget: 64, quickAdd: 8)
            : VolumeDefaults(unit: "mL", dailyTarget: 2000, quickAdd: 250)
    }
}

@MainActor
public enum HabitSeeder {
    /// Adds the default drink types the first time the app runs.
    /// (Phase 6 note: with iCloud on, de-duplicate seeded drinks across devices.)
    public static func ensureDefaultDrinks(in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<DrinkType>())) ?? 0
        guard count == 0 else { return }
        let serving = VolumeDefaults.current.quickAdd
        let drinks = [
            DrinkType(name: "Water", symbol: "drop.fill", hydrationPercent: 100,
                      servingAmount: serving, sortOrder: 0),
            DrinkType(name: "Coffee", symbol: "cup.and.saucer.fill", hydrationPercent: 90,
                      servingAmount: serving, caffeinePerServing: 95, sortOrder: 1),
            DrinkType(name: "Tea", symbol: "mug.fill", hydrationPercent: 95,
                      servingAmount: serving, caffeinePerServing: 47, sortOrder: 2),
            DrinkType(name: "Sparkling Water", symbol: "bubbles.and.sparkles.fill", hydrationPercent: 100,
                      servingAmount: serving, sortOrder: 3),
        ]
        for drink in drinks { context.insert(drink) }
        try? context.save()
    }
}
