/// The time spans the Stats screen offers.
public enum StatsRange: String, CaseIterable, Codable, Sendable, Identifiable {
    case week
    case month
    case quarter
    case all

    public var id: String { rawValue }

    public var title: String {
        switch self {
        case .week: return "7D"
        case .month: return "30D"
        case .quarter: return "90D"
        case .all: return "All"
        }
    }

    /// Days covered, or nil for everything.
    public var dayCount: Int? {
        switch self {
        case .week: return 7
        case .month: return 30
        case .quarter: return 90
        case .all: return nil
        }
    }

    /// The days this range covers, ending on `today` and starting no earlier
    /// than `earliest` (the first day any habit existed). Nil when there is
    /// nothing to show: no habits yet, or none started by today.
    public func days(endingOn today: DayKey, earliest: DayKey?) -> DayRange? {
        guard let earliest, earliest <= today else { return nil }
        guard let dayCount else { return DayRange(start: earliest, end: today) }
        return DayRange(start: max(today.adding(days: -(dayCount - 1)), earliest), end: today)
    }
}

/// Totals for a range of daily scores.
public struct RangeSummary: Hashable, Codable, Sendable {
    /// Mean of the scored days, rounded, or nil if no day had a score.
    public var averageScore: Int?
    /// Days that scored 100.
    public var perfectDays: Int
    /// Days that had a score at all.
    public var scoredDays: Int
    /// Habits finished ÷ habits that counted, over every scored day.
    public var completionRate: Double?

    public init(averageScore: Int?, perfectDays: Int, scoredDays: Int, completionRate: Double?) {
        self.averageScore = averageScore
        self.perfectDays = perfectDays
        self.scoredDays = scoredDays
        self.completionRate = completionRate
    }
}

/// How one habit did over a range.
public struct HabitSummary: Hashable, Codable, Sendable {
    /// Days done (daily and weekday habits) or weeks met (N-per-week habits).
    public var completed: Int
    /// Days or weeks that could have been done.
    public var opportunities: Int
    public var unit: StreakUnit
    /// Days in the range with the goal met, whatever the schedule.
    public var daysDone: Int
    /// The streak as of today, with the best ever.
    public var streak: Streak

    public init(completed: Int, opportunities: Int, unit: StreakUnit, daysDone: Int, streak: Streak) {
        self.completed = completed
        self.opportunities = opportunities
        self.unit = unit
        self.daysDone = daysDone
        self.streak = streak
    }

    /// 0...1, or nil when there was nothing to do yet.
    public var rate: Double? {
        opportunities > 0 ? Double(completed) / Double(opportunities) : nil
    }
}

/// One habit's total for one day, for charts.
public struct DailyValue: Hashable, Codable, Sendable, Identifiable {
    public var day: DayKey
    /// The day's logged total (for rings, progress where 1 is closed).
    public var value: Double
    /// value ÷ goal, not capped, so an overfilled ring reads above 1.
    public var progress: Double
    public var isCompleted: Bool

    public var id: DayKey { day }

    public init(day: DayKey, value: Double, progress: Double, isCompleted: Bool) {
        self.day = day
        self.value = value
        self.progress = progress
        self.isCompleted = isCompleted
    }
}

/// The mean score of one week, for long-range trends.
public struct WeekAverage: Hashable, Codable, Sendable, Identifiable {
    public var weekStart: DayKey
    public var average: Double
    /// Scored days that went into the mean.
    public var days: Int

    public var id: DayKey { weekStart }

    public init(weekStart: DayKey, average: Double, days: Int) {
        self.weekStart = weekStart
        self.average = average
        self.days = days
    }
}

/// One week of a habit: how many times it was done against how many were due.
public struct WeekCompletion: Hashable, Codable, Sendable, Identifiable {
    public var weekStart: DayKey
    public var done: Int
    public var due: Int

    public var id: DayKey { weekStart }

    public init(weekStart: DayKey, done: Int, due: Int) {
        self.weekStart = weekStart
        self.done = done
        self.due = due
    }

    /// 0...1 (doing more than N in an N-per-week week still reads 1).
    public var rate: Double {
        due > 0 ? min(Double(done) / Double(due), 1) : 0
    }
}

/// Range statistics, built on the same schedule, streak and score rules as
/// the Today screen, so the numbers always agree with it.
public struct StatsEngine: Sendable {
    public var week: WeekRules
    public var weights: ScoreWeights

    public init(week: WeekRules = WeekRules(), weights: ScoreWeights = ScoreWeights()) {
        self.week = week
        self.weights = weights
    }

    /// The first day any of `habits` existed.
    public static func earliestStart(of habits: [HabitRecord]) -> DayKey? {
        habits.map(\.startDay).min()
    }

    // MARK: Scores

    /// Daily scores for every day in `range` that has one. Days before
    /// `today` are scored as finished; `today` is scored as still running,
    /// matching the Today header.
    public func scores(habits: [HabitRecord], in range: DayRange, today: DayKey) -> [DayScore] {
        let end = min(range.end, today)
        guard range.start <= end else { return [] }
        let streaks = StreakEngine(week: week)
        let scorer = ScoreEngine(week: week, weights: weights)
        // One pass per habit, starting the day before the range so every
        // day's "going in" streak is available.
        let series = habits.map {
            streaks.endOfDaySeries(for: $0, from: range.start.adding(days: -1), through: end)
        }
        let none = Streak(current: 0, best: 0, unit: .days)

        var scores: [DayScore] = []
        for day in DayKey.days(from: range.start, through: end) {
            let yesterday = day.adding(days: -1)
            let isToday = day == today
            let score = scorer.score(
                on: day, habits: habits,
                streakGoingIn: { series[$0][yesterday] ?? none },
                streakAtEnd: { index in
                    isToday
                        ? streaks.streak(for: habits[index], asOf: day, dayIsOver: false)
                        : series[index][day] ?? none
                })
            if let score { scores.append(score) }
        }
        return scores
    }

    public func summary(of scores: [DayScore]) -> RangeSummary {
        guard !scores.isEmpty else {
            return RangeSummary(averageScore: nil, perfectDays: 0, scoredDays: 0, completionRate: nil)
        }
        let total = scores.reduce(0) { $0 + $1.value }
        let counted = scores.reduce(0) { $0 + $1.countedHabits }
        let completed = scores.reduce(0) { $0 + $1.completedHabits }
        return RangeSummary(
            averageScore: Int((Double(total) / Double(scores.count)).rounded()),
            perfectDays: scores.filter { $0.value == 100 }.count,
            scoredDays: scores.count,
            completionRate: counted > 0 ? Double(completed) / Double(counted) : nil
        )
    }

    /// Mean score per week, for weeks with at least one scored day.
    public func weeklyAverages(_ scores: [DayScore]) -> [WeekAverage] {
        var sums: [DayKey: (total: Int, days: Int)] = [:]
        for score in scores {
            let start = week.startOfWeek(containing: score.day)
            sums[start, default: (0, 0)].total += score.value
            sums[start, default: (0, 0)].days += 1
        }
        return sums
            .map { WeekAverage(weekStart: $0.key, average: Double($0.value.total) / Double($0.value.days), days: $0.value.days) }
            .sorted { $0.weekStart < $1.weekStart }
    }

    // MARK: Habits

    /// Completion rate and streak for one habit over `range`.
    ///
    /// - Daily and weekday habits: scheduled days done ÷ scheduled days.
    ///   Today counts only once it is done, so an unfinished morning never
    ///   drags the rate down.
    /// - N-per-week habits: weeks that hit N ÷ weeks that could have.
    ///   A week counts if any of it falls in the range and it is either met,
    ///   or finished with every day active. The current week counts only once met.
    public func habitSummary(_ habit: HabitRecord, in range: DayRange, today: DayKey) -> HabitSummary {
        let end = min(range.end, today)
        let streak = StreakEngine(week: week).streak(for: habit, asOf: today, dayIsOver: false)
        let days = range.start <= end ? DayKey.days(from: range.start, through: end) : []
        let daysDone = days.filter { habit.isActive(on: $0) && habit.isCompleted(on: $0) }.count

        switch habit.schedule {
        case .daily, .weekdays:
            let schedule = ScheduleEngine(week: week)
            var completed = 0
            var opportunities = 0
            for day in days where schedule.isScheduled(habit, on: day) {
                let done = habit.isCompleted(on: day)
                if day == today && !done { continue }
                opportunities += 1
                if done { completed += 1 }
            }
            return HabitSummary(
                completed: completed, opportunities: opportunities, unit: .days,
                daysDone: daysDone, streak: streak)

        case .timesPerWeek(let target):
            var completed = 0
            var opportunities = 0
            if range.start <= end {
                var weekStart = week.startOfWeek(containing: range.start)
                while weekStart <= end {
                    let weekDays = (0..<7).map { weekStart.adding(days: $0) }
                    let active = weekDays.filter { $0 <= today && habit.isActive(on: $0) }
                    let met = active.filter { habit.isCompleted(on: $0) }.count >= target
                    let finished = weekStart.adding(days: 6) < today
                    let allActive = weekDays.allSatisfy { habit.isActive(on: $0) }
                    if met {
                        completed += 1
                        opportunities += 1
                    } else if finished && allActive {
                        opportunities += 1
                    }
                    weekStart = weekStart.adding(days: 7)
                }
            }
            return HabitSummary(
                completed: completed, opportunities: opportunities, unit: .weeks,
                daysDone: daysDone, streak: streak)
        }
    }

    /// The habit's total for each active day in `range`, up to `today`.
    /// Inactive days (before it started, paused, or a ring day with no watch
    /// data) are left out, so charts show them as gaps rather than zeros.
    public func dailyValues(_ habit: HabitRecord, in range: DayRange, today: DayKey) -> [DailyValue] {
        let end = min(range.end, today)
        guard range.start <= end else { return [] }
        return DayKey.days(from: range.start, through: end)
            .filter { habit.isActive(on: $0) }
            .map { day in
                let value = habit.value(on: day)
                return DailyValue(
                    day: day, value: value, progress: value / habit.goal.target,
                    isCompleted: habit.isCompleted(on: day))
            }
    }

    /// For a habit's detail chart: done days ÷ scheduled days for each of the
    /// last `count` weeks ending with the week containing `today`. Weeks
    /// before the habit started are left out.
    public func weeklyCompletion(_ habit: HabitRecord, weeks count: Int, today: DayKey) -> [WeekCompletion] {
        let schedule = ScheduleEngine(week: week)
        let thisWeek = week.startOfWeek(containing: today)
        var result: [WeekCompletion] = []
        for back in stride(from: count - 1, through: 0, by: -1) {
            let start = thisWeek.adding(days: -7 * back)
            let days = (0..<7).map { start.adding(days: $0) }.filter { $0 <= today }
            let done = days.filter { habit.isActive(on: $0) && habit.isCompleted(on: $0) }.count
            let due: Int
            switch habit.schedule {
            case .timesPerWeek(let target):
                guard days.contains(where: { habit.isActive(on: $0) }) else { continue }
                due = target
            case .daily, .weekdays:
                due = days.filter { schedule.isScheduled(habit, on: $0) }.count
            }
            guard due > 0 else { continue }
            result.append(WeekCompletion(weekStart: start, done: done, due: due))
        }
        return result
    }
}
