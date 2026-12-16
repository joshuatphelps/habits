import HabitStore

/// Which habits Today shows, picked from the menu on Today's title.
enum AreaFilter: String, CaseIterable, Identifiable {
    case all
    case work
    case personal

    var id: String { rawValue }

    var area: HabitArea? {
        switch self {
        case .all: return nil
        case .work: return .work
        case .personal: return .personal
        }
    }

    /// The menu item, such as "All Habits" or "Work".
    var name: String { area?.name ?? "All Habits" }

    /// Today's title: "Today" for all habits, otherwise the area's name.
    var title: String { area?.name ?? "Today" }

    var symbol: String {
        switch self {
        case .all: return "square.grid.2x2"
        case .work: return "briefcase"
        case .personal: return "house"
        }
    }

    func includes(_ habit: Habit) -> Bool {
        guard let area else { return true }
        return habit.area == area
    }
}
