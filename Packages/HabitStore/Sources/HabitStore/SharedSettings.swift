import Foundation
import HabitCore
import SwiftData

/// Settings the widgets need, mirrored into the App Group's defaults.
///
/// The app keeps its settings in `UserDefaults.standard` (through
/// `@AppStorage`), which a widget extension cannot read. The app calls
/// `publish()` at launch and whenever a setting changes; widgets read the
/// copy with `dayStartHour` and `weekRules`.
public enum SharedSettings {
    /// The App Group's id, from the `AppGroupIdentifier` Info.plist key that
    /// both the app and the widget extension set.
    public static var appGroupID: String? {
        Bundle.main.object(forInfoDictionaryKey: "AppGroupIdentifier") as? String
    }

    public static var shared: UserDefaults? {
        appGroupID.flatMap(UserDefaults.init(suiteName:))
    }

    /// Copies the day and week settings from `source` into the App Group.
    public static func publish(from source: UserDefaults = .standard) {
        guard let shared else { return }
        for key in [SettingsKeys.dayStartHour, SettingsKeys.firstWeekday] {
            shared.set(source.object(forKey: key), forKey: key)
        }
    }

    public static var dayStartHour: Int {
        shared?.integer(forKey: SettingsKeys.dayStartHour) ?? 0
    }

    public static var weekRules: WeekRules {
        let raw = shared?.object(forKey: SettingsKeys.firstWeekday) as? Int ?? Calendar.current.firstWeekday
        return WeekRules(firstWeekday: Weekday(rawValue: raw) ?? .monday)
    }
}

/// Today's score, computed from the store the same way the Today screen does.
public struct TodayScore: Sendable {
    public var day: DayKey
    public var score: DayScore?

    public static func load(from context: ModelContext, now: Date = .now) -> TodayScore {
        let today = DayKey(date: now, dayStartHour: SharedSettings.dayStartHour)
        let descriptor = FetchDescriptor<Habit>(predicate: #Predicate { $0.archivedDayRaw == nil })
        let habits = (try? context.fetch(descriptor)) ?? []
        let records = habits.map { $0.record(asOf: today) }
        let engine = ScoreEngine(week: SharedSettings.weekRules)
        return TodayScore(day: today, score: engine.score(on: today, habits: records, dayIsOver: false))
    }

    /// When the next day starts, so a widget can reset its ring then.
    public static func nextDayStart(after now: Date = .now) -> Date {
        let calendar = Calendar.current
        let hour = SharedSettings.dayStartHour
        let todayStart = calendar.date(bySettingHour: hour, minute: 0, second: 0, of: now) ?? now
        return todayStart > now ? todayStart : calendar.date(byAdding: .day, value: 1, to: todayStart) ?? now
    }
}
