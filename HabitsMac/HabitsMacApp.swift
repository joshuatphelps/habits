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
        #if DEBUG
        if UITesting.isActive {
            // Default settings and a fresh in-memory store full of sample habits,
            // with no iCloud, so every UI test run starts the same.
            if let bundleID = Bundle.main.bundleIdentifier {
                UserDefaults.standard.removePersistentDomain(forName: bundleID)
            }
            do {
                container = try HabitStoreContainer.make(inMemory: true, sharedWithWidgets: false)
            } catch {
                fatalError("Could not open the UI testing store: \(error)")
            }
            SampleData.populate(container.mainContext)
            return
        }
        #endif
        do {
            // No widgets on the Mac yet, so no App Group: the store lives in the app's own container.
            container = try HabitStoreContainer.make(cloudSync: true, sharedWithWidgets: false)
        } catch {
            fatalError("Could not open the habit store: \(error)")
        }
    }

    var body: some Scene {
        Window("Habits", id: Self.mainWindowID) {
            #if DEBUG
            if UITesting.showsMenuBarChecklist {
                // XCUITest can't open menu bar extras, so tests get the
                // checklist in the main window instead.
                MenuBarChecklist(mainWindowID: Self.mainWindowID)
            } else {
                RootView()
                    .frame(minWidth: 420, minHeight: 560)
            }
            #else
            RootView()
                .frame(minWidth: 420, minHeight: 560)
            #endif
        }
        .defaultSize(width: 480, height: 760)
        // Xcode Cloud's fresh Mac launched the app with no window, so tell macOS
        // to open the main window at launch.
        .defaultLaunchBehavior(.presented)
        .modelContainer(container)

        MenuBarExtra("Habits", systemImage: "checklist") {
            MenuBarChecklist(mainWindowID: Self.mainWindowID)
                .modelContainer(container)
        }
        .menuBarExtraStyle(.window)
    }
}

#if DEBUG
/// The `-UITesting` launch argument HabitsMacUITests passes, as on iOS.
enum UITesting {
    static let argument = "-UITesting"
    static var isActive: Bool { ProcessInfo.processInfo.arguments.contains(argument) }

    /// With `-UITesting`, shows the menu bar checklist in the main window.
    static let menuBarChecklistArgument = "-UITestingMenuBarChecklist"
    static var showsMenuBarChecklist: Bool {
        isActive && ProcessInfo.processInfo.arguments.contains(menuBarChecklistArgument)
    }
}
#endif
