import Foundation
import HabitCore

/// What a row does when you interact with it.
public enum HabitKind: String, CaseIterable, Codable, Sendable {
    /// One tap to complete.
    case check
    /// Log amounts toward a daily target, e.g. water.
    case counter
    /// An Apple Watch activity ring, read from HealthKit.
    case ring
}

public enum ActivityRing: String, CaseIterable, Codable, Sendable {
    case move
    case exercise
    case stand

    public var title: String {
        switch self {
        case .move: return "Move"
        case .exercise: return "Exercise"
        case .stand: return "Stand"
        }
    }
}

public enum ScheduleKind: String, CaseIterable, Codable, Sendable {
    case daily
    case weekdays
    case timesPerWeek
}

public enum EntrySource: String, Codable, Sendable {
    case manual
    case health
}

/// UserDefaults keys shared by the app and, later, its widgets.
public enum SettingsKeys {
    public static let dayStartHour = "settings.dayStartHour"
    public static let firstWeekday = "settings.firstWeekday"
    public static let hideUnscheduled = "settings.hideUnscheduled"
}

extension Weekday {
    /// Bit `rawValue - 1` set for each day: Sunday is bit 0.
    public static func mask(for days: Set<Weekday>) -> Int {
        days.reduce(0) { $0 | (1 << ($1.rawValue - 1)) }
    }

    public static func days(fromMask mask: Int) -> Set<Weekday> {
        Set(allCases.filter { mask & (1 << ($0.rawValue - 1)) != 0 })
    }
}
