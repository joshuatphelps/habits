import Foundation
import HabitCore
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
    public let unit: VolumeUnit
    public let dailyTarget: Double
    public let quickAdd: Double

    public static var current: VolumeDefaults {
        Locale.current.measurementSystem == .us ? .ounces : .metric
    }

    public static let ounces = VolumeDefaults(unit: .fluidOunces, dailyTarget: 64, quickAdd: 8)
    public static let metric = VolumeDefaults(unit: .milliliters, dailyTarget: 2000, quickAdd: 250)

    /// Defaults for `unit`, converted from the closest preset.
    public static func defaults(for unit: VolumeUnit) -> VolumeDefaults {
        switch unit {
        case .fluidOunces: return .ounces
        case .milliliters: return .metric
        case .liters: return VolumeDefaults(unit: .liters, dailyTarget: 2, quickAdd: 0.25)
        }
    }
}

@MainActor
public enum HabitSeeder {
    /// Adds the default drink types the first time the app runs.
    /// (Phase 6 note: with iCloud on, de-duplicate seeded drinks across devices.)
    public static func ensureDefaultDrinks(in context: ModelContext) {
        let count = (try? context.fetchCount(FetchDescriptor<DrinkType>())) ?? 0
        guard count == 0 else { return }
        let volume = VolumeDefaults.current
        let serving = volume.quickAdd
        let unit = volume.unit
        // Caffeine per serving: ~95 mg per 8 oz brewed coffee, ~47 mg per 8 oz black tea.
        let caffeineScale = unit.convert(serving, to: .fluidOunces) / 8
        let drinks = [
            DrinkType(name: "Water", symbol: "drop.fill", hydrationPercent: 100,
                      servingAmount: serving, servingUnit: unit, sortOrder: 0),
            DrinkType(name: "Coffee", symbol: "cup.and.saucer.fill", hydrationPercent: 90,
                      servingAmount: serving, servingUnit: unit,
                      caffeinePerServing: (95 * caffeineScale).rounded(), sortOrder: 1),
            DrinkType(name: "Tea", symbol: "mug.fill", hydrationPercent: 95,
                      servingAmount: serving, servingUnit: unit,
                      caffeinePerServing: (47 * caffeineScale).rounded(), sortOrder: 2),
            DrinkType(name: "Sparkling Water", symbol: "bubbles.and.sparkles.fill", hydrationPercent: 100,
                      servingAmount: serving, servingUnit: unit, sortOrder: 3),
        ]
        for drink in drinks { context.insert(drink) }
        try? context.save()
    }
}
