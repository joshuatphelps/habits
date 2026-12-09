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
    /// Bump when new default drinks are added, so existing installs get them once.
    static let drinkDefaultsVersion = 2
    static let drinkDefaultsVersionKey = "seededDrinkDefaultsVersion"

    /// Adds the default drink types the first time the app runs, and tops up
    /// drinks added to the defaults later (once, so deleting one sticks).
    /// (Phase 6 note: with iCloud on, de-duplicate seeded drinks across devices.)
    public static func ensureDefaultDrinks(in context: ModelContext, defaults: UserDefaults = .standard) {
        let existing = (try? context.fetch(FetchDescriptor<DrinkType>())) ?? []
        let seededVersion = defaults.integer(forKey: drinkDefaultsVersionKey)
        guard existing.isEmpty || seededVersion < drinkDefaultsVersion else { return }

        let names = Set(existing.map { $0.name.lowercased() })
        var nextOrder = (existing.map(\.sortOrder).max() ?? -1) + 1
        for drink in defaultDrinks() where existing.isEmpty || (drink.addedIn > max(seededVersion, 1) && !names.contains(drink.type.name.lowercased())) {
            if !existing.isEmpty {
                drink.type.sortOrder = nextOrder
                nextOrder += 1
            }
            context.insert(drink.type)
        }
        try? context.save()
        defaults.set(drinkDefaultsVersion, forKey: drinkDefaultsVersionKey)
    }

    private static func defaultDrinks() -> [(type: DrinkType, addedIn: Int)] {
        let volume = VolumeDefaults.current
        let serving = volume.quickAdd
        let unit = volume.unit
        // Caffeine per 8 oz: ~95 mg brewed coffee, ~47 mg black tea, ~15 mg kombucha.
        let caffeineScale = unit.convert(serving, to: .fluidOunces) / 8
        // Bottled drinks default to a larger serving: 16 oz / 500 mL / 0.5 L.
        let bottle = unit.tidy(VolumeUnit.milliliters.convert(500, to: unit))
        return [
            (DrinkType(name: "Water", symbol: "drop.fill", hydrationPercent: 100,
                       servingAmount: serving, servingUnit: unit, sortOrder: 0), 1),
            (DrinkType(name: "Coffee", symbol: "cup.and.saucer.fill", hydrationPercent: 90,
                       servingAmount: serving, servingUnit: unit,
                       caffeinePerServing: (95 * caffeineScale).rounded(), sortOrder: 1), 1),
            (DrinkType(name: "Tea", symbol: "mug.fill", hydrationPercent: 95,
                       servingAmount: serving, servingUnit: unit,
                       caffeinePerServing: (47 * caffeineScale).rounded(), sortOrder: 2), 1),
            (DrinkType(name: "Sparkling Water", symbol: "bubbles.and.sparkles.fill", hydrationPercent: 100,
                       servingAmount: serving, servingUnit: unit, sortOrder: 3), 1),
            (DrinkType(name: "Sports Drink", symbol: "waterbottle.fill", hydrationPercent: 100,
                       servingAmount: bottle, servingUnit: unit, sortOrder: 4), 2),
            (DrinkType(name: "Kombucha", symbol: "leaf.fill", hydrationPercent: 95,
                       servingAmount: bottle, servingUnit: unit,
                       caffeinePerServing: (15 * unit.convert(bottle, to: .fluidOunces) / 8).rounded(),
                       sortOrder: 5), 2),
        ]
    }
}
