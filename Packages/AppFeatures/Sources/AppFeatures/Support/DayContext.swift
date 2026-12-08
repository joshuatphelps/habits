import Foundation
import HabitCore

/// "What day is it, and how are weeks split?" for the current settings.
struct DayContext: Equatable {
    var today: DayKey
    var week: WeekRules

    init(now: Date, dayStartHour: Int, firstWeekdayRaw: Int) {
        today = DayKey(date: now, dayStartHour: dayStartHour)
        week = WeekRules(firstWeekday: Weekday(rawValue: firstWeekdayRaw) ?? .monday)
    }

    var schedule: ScheduleEngine { ScheduleEngine(week: week) }
    var streaks: StreakEngine { StreakEngine(week: week) }
    var scores: ScoreEngine { ScoreEngine(week: week) }
    var stats: StatsEngine { StatsEngine(week: week) }
}

extension Double {
    /// "8", "8.5", "2,000".
    var amountText: String {
        amountText(maxFraction: 1)
    }

    func amountText(maxFraction: Int) -> String {
        formatted(.number.precision(.fractionLength(0...maxFraction)))
    }
}
