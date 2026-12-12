import AppFeatures
import HabitStore
import HealthService
import SwiftData
import SwiftUI

@main
struct HabitsApp: App {
    private let container: ModelContainer
    /// nil while UI testing, so tests never meet a Health permission sheet.
    private let health: HealthKitStore?
    private let ringSync: RingSync?

    init() {
        #if DEBUG
        if UITesting.isActive {
            // Default settings and a fresh in-memory store full of sample habits,
            // with no iCloud and no Health, so every UI test run starts the same.
            if let bundleID = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: bundleID)
            }
            do {
                container = try HabitStoreContainer.make(inMemory: true)
            } catch {
                fatalError("Could not open the UI testing store: \(error)")
            }
            SampleData.populate(container.mainContext)
            health = nil
            ringSync = nil
            return
        }
        if ProcessInfo.processInfo.arguments.contains(HabitStoreContainer.initializeSchemaArgument) {
            do {
                try HabitStoreContainer.initializeCloudKitSchema()
                print("CloudKit schema initialized in the Development environment.")
            } catch {
                print("Initializing the CloudKit schema failed: \(error)")
            }
        }
        #endif
        do {
            container = try HabitStoreContainer.make(cloudSync: true)
        } catch {
            fatalError("Could not open the habit store: \(error)")
        }
        let health = HealthKitStore()
        self.health = health
        let ringSync = RingSync(context: container.mainContext, health: health)
        self.ringSync = ringSync
        // HealthKit expects observer queries to be registered at launch, so
        // background deliveries find them when iOS wakes the app.
        ringSync.startObserving()
        // Widgets can't read the app's own defaults, so copy the day settings over.
        SharedSettings.publish()
    }

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(\.healthStore, health)
                .environment(\.ringSync, ringSync)
        }
        .modelContainer(container)
    }
}

#if DEBUG
/// The `-UITesting` launch argument HabitsUITests passes. It must match
/// `UITestLaunch.argument` in HabitsUITests.
enum UITesting {
    static let argument = "-UITesting"
    static var isActive: Bool { ProcessInfo.processInfo.arguments.contains(argument) }
}
#endif
