import AppFeatures
import HabitStore
import HealthService
import SwiftData
import SwiftUI

@main
struct HabitsApp: App {
    private let container: ModelContainer
    private let health = HealthKitStore()
    private let ringSync: RingSync

    init() {
        #if DEBUG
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
        ringSync = RingSync(context: container.mainContext, health: health)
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
