import AppFeatures
import HabitStore
import SwiftData
import SwiftUI

/// The Mac app: the same Today and Stats screens as the iPhone in a window,
/// plus a menu bar checklist for ticking habits off without opening it.
///
/// It syncs through the iPhone app's iCloud container, so both show the same
/// habits. Macs have no Apple Health, so it passes no Health store and runs no
/// ring sync: ring habits show what the iPhone read, and drinks logged here
/// count toward the goal but aren't written to Health.
@main
struct HabitsMacApp: App {
    static let mainWindowID = "main"

    private let container: ModelContainer

    init() {
        do {
            // No widgets on the Mac yet, so no App Group: the store lives in the app's own container.
            container = try HabitStoreContainer.make(cloudSync: true, sharedWithWidgets: false)
        } catch {
            fatalError("Could not open the habit store: \(error)")
        }
    }

    var body: some Scene {
        Window("Habits", id: Self.mainWindowID) {
            RootView()
                .frame(minWidth: 420, minHeight: 560)
        }
        .defaultSize(width: 480, height: 760)
        .modelContainer(container)

        MenuBarExtra("Habits", systemImage: "checklist") {
            MenuBarChecklist(mainWindowID: Self.mainWindowID)
                .modelContainer(container)
        }
        .menuBarExtraStyle(.window)
    }
}
