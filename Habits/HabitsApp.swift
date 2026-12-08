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
        do {
            container = try HabitStoreContainer.make()
        } catch {
            fatalError("Could not open the habit store: \(error)")
        }
        ringSync = RingSync(context: container.mainContext, health: health)
        // HealthKit expects observer queries to be registered at launch, so
        // background deliveries find them when iOS wakes the app.
        ringSync.startObserving()
    }

    var body: some Scene {
        WindowGroup {
            TodayView()
                .environment(\.healthStore, health)
                .environment(\.ringSync, ringSync)
        }
        .modelContainer(container)
    }
}
