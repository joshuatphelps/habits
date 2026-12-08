public struct WeekProgress: Hashable, Codable, Sendable {
    public var completed: Int
    public var target: Int

    public var isMet: Bool { completed >= target }
}

/// Answers "is this habit due today?" and "how is this week going?".
public struct ScheduleEngine: Sendable {
    public var week: WeekRules

    public init(week: WeekRules = WeekRules()) {
        self.week = week
    }

    /// Whether the habit can be done on `day`. N-per-week habits can be done
    /// on any active day; whether a given day *counts* is decided by
    /// `isMustDo` and the score engine.
    public func isScheduled(_ habit: HabitRecord, on day: DayKey) -> Bool {
        guard habit.isActive(on: day) else { return false }
        switch habit.schedule {
        case .daily, .timesPerWeek:
            return true
        case .weekdays(let days):
            return days.contains(day.weekday)
        }
    }

    /// "2 of 3 this week" for N-per-week habits; nil for other schedules.
    public func weekProgress(_ habit: HabitRecord, weekContaining day: DayKey) -> WeekProgress? {
        guard case .timesPerWeek(let target) = habit.schedule else { return nil }
        let completed = week.days(inWeekContaining: day)
            .filter { habit.isActive(on: $0) && habit.isCompleted(on: $0) }
            .count
        return WeekProgress(completed: completed, target: target)
    }

    /// True for an N-per-week habit when the days left in the week (including
    /// `day`) are no more than the completions still needed, so skipping
    /// `day` would make the weekly target impossible.
    public func isMustDo(_ habit: HabitRecord, on day: DayKey) -> Bool {
        guard case .timesPerWeek(let target) = habit.schedule, habit.isActive(on: day) else {
            return false
        }
        let days = week.days(inWeekContaining: day)
        let doneBefore = days
            .filter { $0 < day && habit.isActive(on: $0) && habit.isCompleted(on: $0) }
            .count
        let daysLeft = days.filter { $0 >= day && habit.isActive(on: $0) }.count
        let needed = target - doneBefore
        return needed > 0 && needed >= daysLeft
    }
}
