/// How the 0–100 daily score splits between finishing habits and keeping streaks alive.
public struct ScoreWeights: Hashable, Codable, Sendable {
    public var completion: Double
    public var streaks: Double

    public init(completion: Double = 80, streaks: Double = 20) {
        self.completion = completion
        self.streaks = streaks
    }
}

public struct DayScore: Hashable, Codable, Sendable {
    public var day: DayKey
    /// 0...100.
    public var value: Int
    /// Weighted share of the day's counted habits that were done, or nil if none counted.
    public var completionRatio: Double?
    /// Share of running streaks (2 or more) still alive at the end of the day, or nil if there were none.
    public var streakRatio: Double?
    public var countedHabits: Int
    public var completedHabits: Int
    public var streaksAtStake: Int
    public var streaksKept: Int
}

/// Scores a day:
/// - Completion part: weighted progress over the habits that count that day.
///   Daily and weekday habits count when scheduled. Quantity goals give
///   partial credit. N-per-week habits count only on days they are done, or
///   on a must-do day.
/// - Streak part: of the habits whose streak was 2 or more going into the
///   day, the share still alive at its end.
/// - A part with nothing to measure drops out, and the other is scaled to
///   100. A day with neither has no score (nil).
public struct ScoreEngine: Sendable {
    public var week: WeekRules
    public var weights: ScoreWeights

    public init(week: WeekRules = WeekRules(), weights: ScoreWeights = ScoreWeights()) {
        self.week = week
        self.weights = weights
    }

    public func score(on day: DayKey, habits: [HabitRecord], dayIsOver: Bool) -> DayScore? {
        let streaks = StreakEngine(week: week)
        return score(
            on: day, habits: habits,
            streakGoingIn: { index in
                streaks.streak(for: habits[index], asOf: day.adding(days: -1), dayIsOver: true)
            },
            streakAtEnd: { index in
                streaks.streak(for: habits[index], asOf: day, dayIsOver: dayIsOver)
            })
    }

    /// The scoring rules, with the streaks supplied by the caller so a range
    /// of days can share one streak pass (see `StatsEngine`). Each closure
    /// gets an index into `habits`.
    func score(
        on day: DayKey,
        habits: [HabitRecord],
        streakGoingIn: (Int) -> Streak,
        streakAtEnd: (Int) -> Streak
    ) -> DayScore? {
        let schedule = ScheduleEngine(week: week)

        var credit = 0.0
        var possible = 0.0
        var counted = 0
        var completed = 0
        var atStake = 0
        var kept = 0

        for (index, habit) in habits.enumerated() where habit.weight > 0 && habit.isActive(on: day) {
            let counts: Bool
            switch habit.schedule {
            case .timesPerWeek:
                counts = habit.isCompleted(on: day) || schedule.isMustDo(habit, on: day)
            case .daily, .weekdays:
                counts = schedule.isScheduled(habit, on: day)
            }
            if counts {
                possible += habit.weight
                credit += habit.weight * habit.progress(on: day)
                counted += 1
                if habit.isCompleted(on: day) { completed += 1 }
            }

            if streakGoingIn(index).current >= 2 {
                atStake += 1
                if streakAtEnd(index).isAlive {
                    kept += 1
                }
            }
        }

        let completionRatio: Double? = possible > 0 ? credit / possible : nil
        let streakRatio: Double? = atStake > 0 ? Double(kept) / Double(atStake) : nil

        var points = 0.0
        var maxPoints = 0.0
        if let completionRatio {
            points += completionRatio * weights.completion
            maxPoints += weights.completion
        }
        if let streakRatio {
            points += streakRatio * weights.streaks
            maxPoints += weights.streaks
        }
        guard maxPoints > 0 else { return nil }

        return DayScore(
            day: day,
            value: Int((points / maxPoints * 100).rounded()),
            completionRatio: completionRatio,
            streakRatio: streakRatio,
            countedHabits: counted,
            completedHabits: completed,
            streaksAtStake: atStake,
            streaksKept: kept
        )
    }
}
