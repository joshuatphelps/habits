import AppFeatures
import HabitStore
import HealthService
import SwiftData
import SwiftUI

@main
struct HabitsApp: App {
    private let container: ModelContainer
    private let health = HealthKitStore()

    init() {
        do {
            container = try HabitStoreContainer.make()
        } catch {
            fatalError("Could not open the habit store: \(error)")
        }
    }

    var body: some Scene {
        WindowGroup {
            TodayView()
                .environment(\.healthStore, health)
        }
        .modelContainer(container)
    }
}
