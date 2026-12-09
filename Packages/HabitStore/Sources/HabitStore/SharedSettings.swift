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

/// Today's water so far, for the first drink-tracking habit.
public struct TodayWater: Sendable {
    public var name: String
    public var symbol: String
    public var colorToken: String
    /// The hydrating amount logged today, in `unit`.
    public var amount: Double
    public var target: Double
    public var unit: String
    public var drinks: Int

    public var progress: Double { target > 0 ? amount / target : 0 }

    public init(name: String, symbol: String, colorToken: String,
                amount: Double, target: Double, unit: String, drinks: Int) {
        self.name = name
        self.symbol = symbol
        self.colorToken = colorToken
        self.amount = amount
        self.target = target
        self.unit = unit
        self.drinks = drinks
    }

    /// Nil when there is no active drink-tracking habit.
    public static func load(from context: ModelContext, now: Date = .now) -> TodayWater? {
        let today = DayKey(date: now, dayStartHour: SharedSettings.dayStartHour)
        let descriptor = FetchDescriptor<Habit>(
            predicate: #Predicate { $0.archivedDayRaw == nil && $0.isHydration },
            sortBy: [SortDescriptor(\.sortOrder)])
        guard let habit = try? context.fetch(descriptor).first else { return nil }
        let entries = habit.entries(on: today)
        return TodayWater(
            name: habit.name, symbol: habit.symbol, colorToken: habit.colorToken,
            amount: entries.reduce(0) { $0 + $1.value },
            target: habit.target, unit: habit.unit, drinks: entries.count)
    }
}
