import CoreData
import Foundation
import HabitCore
import SwiftData

public enum HabitStoreContainer {
    public static var schema: Schema {
        Schema([HabitGroup.self, Habit.self, HabitEntry.self, DrinkType.self])
    }

    /// The iCloud container the app syncs through. It must match
    /// `com.apple.developer.icloud-container-identifiers` in Habits.entitlements.
    public static let cloudKitContainerID = "iCloud.com.jtphelps.steady"

    /// The app's store. `groupContainer: .automatic` uses the first App Group
    /// in the entitlements, so widgets open the same file.
    ///
    /// Only the app syncs with iCloud (`cloudSync: true`). Widgets read the
    /// shared file without CloudKit: they have no iCloud entitlement, and the
    /// app pulls changes from other devices and reloads them.
    ///
    /// The Mac app has no widgets and no App Group, so it passes
    /// `sharedWithWidgets: false` and keeps the file in its own container.
    public static func make(
        inMemory: Bool = false, cloudSync: Bool = false, sharedWithWidgets: Bool = true
    ) throws -> ModelContainer {
        let configuration = ModelConfiguration(
            schema: schema,
            isStoredInMemoryOnly: inMemory,
            groupContainer: sharedWithWidgets ? .automatic : .none,
            cloudKitDatabase: cloudSync && !inMemory ? .private(cloudKitContainerID) : .none
        )
        return try ModelContainer(for: schema, configurations: [configuration])
    }

    #if DEBUG
    /// Launch argument that turns on `initializeCloudKitSchema()`. Add it under
    /// Product › Scheme › Edit Scheme › Run › Arguments, run once, then untick it.
    public static let initializeSchemaArgument = "-InitializeCloudKitSchema"

    /// Creates every record type and every field in the CloudKit Development
    /// environment, including optional fields no record has filled in yet, so
    /// the schema is complete before it is deployed to Production.
    ///
    /// SwiftData has no API for this, so it opens the same store through Core
    /// Data's CloudKit container (Apple's documented approach). It uploads
    /// sample records and deletes them again. Call it before `make(...)`.
    public static func initializeCloudKitSchema() throws {
        let storeURL = ModelConfiguration(schema: schema, groupContainer: .automatic).url
        try autoreleasepool {
            let description = NSPersistentStoreDescription(url: storeURL)
            description.cloudKitContainerOptions = NSPersistentCloudKitContainerOptions(
                containerIdentifier: cloudKitContainerID)
            description.shouldAddStoreAsynchronously = false
            guard let model = NSManagedObjectModel.makeManagedObjectModel(
                for: [HabitGroup.self, Habit.self, HabitEntry.self, DrinkType.self])
            else { throw CocoaError(.featureUnsupported) }
            let container = NSPersistentCloudKitContainer(name: "Habits", managedObjectModel: model)
            container.persistentStoreDescriptions = [description]
            // Loads synchronously (shouldAddStoreAsynchronously is false).
            container.loadPersistentStores { _, error in
                if let error { fatalError("Opening the store for schema setup failed: \(error)") }
            }
            try container.initializeCloudKitSchema()
            // Close the store so SwiftData can open the same file next.
            if let store = container.persistentStoreCoordinator.persistentStores.first {
                try container.persistentStoreCoordinator.remove(store)
            }
        }
    }
    #endif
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
    /// Each device seeds its own copies, so `mergeDuplicateDrinks` folds them
    /// together once iCloud brings the other device's drinks over.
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

    /// Folds drink types with the same name (ignoring case) into one, moving
    /// their entries over. Every device seeds the default drinks, so after
    /// iCloud sync there are two "Water"s, two "Coffee"s and so on. The drink
    /// kept is the one with the smallest id, so every device keeps the same one
    /// and the merge doesn't fight itself across devices.
    @discardableResult
    public static func mergeDuplicateDrinks(in context: ModelContext) -> Int {
        let drinks = ((try? context.fetch(FetchDescriptor<DrinkType>())) ?? []).filter { !$0.isDeleted }
        let byName = Dictionary(grouping: drinks) { $0.name.trimmingCharacters(in: .whitespaces).lowercased() }
        var removed = 0
        for (_, group) in byName where group.count > 1 {
            let sorted = group.sorted { $0.id.uuidString < $1.id.uuidString }
            let keep = sorted[0]
            for duplicate in sorted.dropFirst() {
                for entry in duplicate.entries ?? [] where !entry.isDeleted {
                    entry.drinkType = keep
                }
                keep.sortOrder = min(keep.sortOrder, duplicate.sortOrder)
                context.delete(duplicate)
                removed += 1
            }
        }
        if removed > 0 { try? context.save() }
        return removed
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
