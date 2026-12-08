import AppFeatures
import HabitStore
import SwiftData
import SwiftUI

@main
struct HabitsApp: App {
    private let container: ModelContainer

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
        }
        .modelContainer(container)
    }
}
