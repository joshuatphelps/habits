public enum StreakUnit: String, Codable, Sendable {
    case days
    case weeks
}

public struct Streak: Hashable, Codable, Sendable {
    /// Completed days (or weeks met) in the running streak. 0 means no streak.
    public var current: Int
    public var best: Int
    public var unit: StreakUnit

    public init(current: Int, best: Int, unit: StreakUnit) {
        self.current = current
        self.best = best
        self.unit = unit
    }

    public var isAlive: Bool { current > 0 }
}

/// Streak rules:
/// - Daily and weekday habits count completed scheduled days. Unscheduled,
///   paused and archived days are skipped. A streak survives up to
///   `graceMisses` consecutive missed days; one more resets it.
/// - N-per-week habits count weeks that hit N, with the same grace rule
///   applied to missed weeks. Weeks that are only partly active (the first
///   week, pauses, archiving) never count as misses.
/// - The day being evaluated, and its week, are not misses until they are
///   over (`dayIsOver`), so "not done yet today" never breaks a streak.
public struct StreakEngine: Sendable {
    public var week: WeekRules

    public init(week: WeekRules = WeekRules()) {
        self.week = week
    }

    public func streak(for habit: HabitRecord, asOf day: DayKey, dayIsOver: Bool = false) -> Streak {
        switch habit.schedule {
        case .timesPerWeek(let target):
            return weeklyStreak(habit, target: target, asOf: day, dayIsOver: dayIsOver)
        case .daily, .weekdays:
            return dailyStreak(habit, asOf: day, dayIsOver: dayIsOver)
        }
    }

    /// The streak at the end of every day from `start` through `end`, each
    /// equal to `streak(for:asOf:day, dayIsOver: true)`, from one forward pass
    /// instead of one walk per day. Days before the habit starts are left out
    /// (their streak is zero).
    public func endOfDaySeries(for habit: HabitRecord, from start: DayKey, through end: DayKey) -> [DayKey: Streak] {
        guard end >= habit.startDay, start <= end else { return [:] }
        switch habit.schedule {
        case .timesPerWeek(let target):
            return weeklySeries(habit, target: target, from: start, through: end)
        case .daily, .weekdays:
            return dailySeries(habit, from: start, through: end)
        }
    }

    private struct Tally {
        var current = 0
        var best = 0
        var misses = 0

        mutating func hit() {
            current += 1
            misses = 0
            best = max(best, current)
        }

        mutating func miss(grace: Int) {
            misses += 1
            if misses > grace { current = 0 }
        }
    }

    private func dailySeries(_ habit: HabitRecord, from start: DayKey, through end: DayKey) -> [DayKey: Streak] {
        let schedule = ScheduleEngine(week: week)
        var tally = Tally()
        var series: [DayKey: Streak] = [:]
        series.reserveCapacity(max(0, start.days(until: end) + 1))
        for day in DayKey.days(from: habit.startDay, through: end) {
            if schedule.isScheduled(habit, on: day) {
                if habit.isCompleted(on: day) {
                    tally.hit()
                } else {
                    tally.miss(grace: habit.graceMisses)
                }
            }
            if day >= start {
                series[day] = Streak(current: tally.current, best: tally.best, unit: .days)
            }
        }
        return series
    }

    private func weeklySeries(
        _ habit: HabitRecord, target: Int, from start: DayKey, through end: DayKey
    ) -> [DayKey: Streak] {
        var finished = Tally()
        var series: [DayKey: Streak] = [:]
        let lastWeekStart = week.startOfWeek(containing: end)
        var weekStart = week.startOfWeek(containing: habit.startDay)
        while weekStart <= lastWeekStart {
            let weekEnd = weekStart.adding(days: 6)
            if weekEnd >= start {
                // The streak partway through this week, as `weeklyStreak` sees it.
                var activeSoFar = 0
                var completedSoFar = 0
                for offset in 0..<7 {
                    let day = weekStart.adding(days: offset)
                    guard day <= end else { break }
                    if habit.isActive(on: day) {
                        activeSoFar += 1
                        if habit.isCompleted(on: day) { completedSoFar += 1 }
                    }
                    guard day >= start, day >= habit.startDay else { continue }
                    var tally = finished
                    if completedSoFar >= target {
                        tally.hit()
                    } else if day == weekEnd && activeSoFar == 7 {
                        tally.miss(grace: habit.graceMisses)
                    }
                    series[day] = Streak(current: tally.current, best: tally.best, unit: .weeks)
                }
            }
            // Fold the whole week in before moving on.
            let days = (0..<7).map { weekStart.adding(days: $0) }
            let active = days.filter { habit.isActive(on: $0) }
            let completed = active.filter { habit.isCompleted(on: $0) }.count
            if completed >= target {
                finished.hit()
            } else if active.count == 7 {
                finished.miss(grace: habit.graceMisses)
            }
            weekStart = weekStart.adding(days: 7)
        }
        return series
    }

    private func dailyStreak(_ habit: HabitRecord, asOf: DayKey, dayIsOver: Bool) -> Streak {
        let schedule = ScheduleEngine(week: week)
        var current = 0
        var best = 0
        var misses = 0
        for day in DayKey.days(from: habit.startDay, through: asOf)
        where schedule.isScheduled(habit, on: day) {
            if habit.isCompleted(on: day) {
                current += 1
                misses = 0
                best = max(best, current)
            } else if day == asOf && !dayIsOver {
                continue
            } else {
                misses += 1
                if misses > habit.graceMisses { current = 0 }
            }
        }
        return Streak(current: current, best: best, unit: .days)
    }

    private func weeklyStreak(
        _ habit: HabitRecord, target: Int, asOf: DayKey, dayIsOver: Bool
    ) -> Streak {
        var current = 0
        var best = 0
        var misses = 0
        guard asOf >= habit.startDay else { return Streak(current: 0, best: 0, unit: .weeks) }

        let lastWeekStart = week.startOfWeek(containing: asOf)
        var weekStart = week.startOfWeek(containing: habit.startDay)
        while weekStart <= lastWeekStart {
            let days = (0..<7).map { weekStart.adding(days: $0) }.filter { $0 <= asOf }
            let activeDays = days.filter { habit.isActive(on: $0) }
            let completed = activeDays.filter { habit.isCompleted(on: $0) }.count
            let isLastWeek = weekStart == lastWeekStart
            let weekIsOver = !isLastWeek || (dayIsOver && asOf == weekStart.adding(days: 6))

            if completed >= target {
                current += 1
                misses = 0
                best = max(best, current)
            } else if weekIsOver && activeDays.count == 7 {
                misses += 1
                if misses > habit.graceMisses { current = 0 }
            }
            weekStart = weekStart.adding(days: 7)
        }
        return Streak(current: current, best: best, unit: .weeks)
    }
}
