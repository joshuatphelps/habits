import Foundation
import HabitCore
import HabitStore

/// What the Stats screen needs to know about a habit besides its record.
struct HabitMeta: Hashable, Sendable, Identifiable {
    var id: UUID
    var name: String
    var symbol: String
    var tintToken: String
    var kind: HabitKind
    var unit: String
    var isArchived: Bool
}

/// Plain values copied out of SwiftData on the main actor, so the numbers
/// can be worked out off it. Also the `.task(id:)` key: any change to a
/// habit, an entry, the range or the day recomputes.
struct StatsInput: Hashable, Sendable {
    var today: DayKey
    var week: WeekRules
    var range: StatsRange
    var habits: [Entry]

    struct Entry: Hashable, Sendable {
        var meta: HabitMeta
        var record: HabitRecord
    }

    @MainActor
    init(habits: [Habit], today: DayKey, week: WeekRules, range: StatsRange) {
        self.today = today
        self.week = week
        self.range = range
        self.habits = habits.map { habit in
            Entry(
                meta: HabitMeta(
                    id: habit.id, name: habit.name, symbol: habit.symbol,
                    tintToken: habit.colorToken, kind: habit.kind, unit: habit.unit,
                    isArchived: habit.archivedDay.map { $0 <= today } ?? false),
                record: habit.record(asOf: today))
        }
    }
}

/// A point on a bar or line chart: one day, or one week's mean.
struct ChartPoint: Hashable, Sendable, Identifiable {
    enum Bin: Hashable, Sendable { case day, week }

    var day: DayKey
    var value: Double
    var bin: Bin

    var id: DayKey { day }
}

struct HabitStat: Hashable, Sendable, Identifiable {
    var meta: HabitMeta
    var summary: HabitSummary

    var id: UUID { meta.id }
}

/// A counter's amounts or a ring's progress over the range.
struct SeriesStat: Hashable, Sendable, Identifiable {
    var meta: HabitMeta
    var points: [ChartPoint]
    /// The goal line: the counter's target, or 100 (%) for a ring.
    var goal: Double
    /// Mean of the measured days.
    var average: Double?
    var daysMet: Int
    var daysMeasured: Int

    var id: UUID { meta.id }
}

/// Everything the Stats screen shows, worked out in one go.
struct StatsResult: Sendable {
    var range: DayRange?
    /// Every scored day since the first habit, for the calendar.
    var scoresByDay: [DayKey: DayScore] = [:]
    /// Scored days in the range, oldest first.
    var scores: [DayScore] = []
    var summary = RangeSummary(averageScore: nil, perfectDays: 0, scoredDays: 0, completionRate: nil)
    var weekly: [WeekAverage] = []
    /// Current habits, in the order they appear on Today.
    var habits: [HabitStat] = []
    var amounts: [SeriesStat] = []
    var rings: [SeriesStat] = []

    static let empty = StatsResult(range: nil)

    /// Above this many days, amount and ring charts show weekly means.
    static let dailyPointLimit = 92

    /// The habit with the longest running streak, if any streak is running.
    var topStreak: HabitStat? {
        habits.filter { $0.summary.streak.current > 0 }.max {
            $0.summary.streak.current < $1.summary.streak.current
        }
    }

    static func compute(_ input: StatsInput) -> StatsResult {
        let engine = StatsEngine(week: input.week)
        let records = input.habits.map(\.record)
        guard let earliest = StatsEngine.earliestStart(of: records),
              let range = input.range.days(endingOn: input.today, earliest: earliest)
        else { return .empty }

        var result = StatsResult(range: range)
        let allScores = engine.scores(
            habits: records, in: DayRange(start: earliest, end: input.today), today: input.today)
        result.scoresByDay = Dictionary(uniqueKeysWithValues: allScores.map { ($0.day, $0) })
        result.scores = allScores.filter { range.contains($0.day) }
        result.summary = engine.summary(of: result.scores)
        result.weekly = engine.weeklyAverages(result.scores)

        let weekly = range.start.days(until: range.end) + 1 > dailyPointLimit
        for entry in input.habits where !entry.meta.isArchived {
            let summary = engine.habitSummary(entry.record, in: range, today: input.today)
            result.habits.append(HabitStat(meta: entry.meta, summary: summary))

            switch entry.meta.kind {
            case .check:
                break
            case .counter:
                let values = engine.dailyValues(entry.record, in: range, today: input.today)
                result.amounts.append(series(
                    entry.meta, values: values, goal: entry.record.goal.target,
                    value: \.value, weekly: weekly, week: input.week))
            case .ring:
                let values = engine.dailyValues(entry.record, in: range, today: input.today)
                result.rings.append(series(
                    entry.meta, values: values, goal: 100,
                    value: { $0.progress * 100 }, weekly: weekly, week: input.week))
            }
        }
        return result
    }

    private static func series(
        _ meta: HabitMeta, values: [DailyValue], goal: Double,
        value: (DailyValue) -> Double, weekly: Bool, week: WeekRules
    ) -> SeriesStat {
        let daily = values.map { ChartPoint(day: $0.day, value: value($0), bin: .day) }
        let points: [ChartPoint]
        if weekly {
            let grouped = Dictionary(grouping: daily) { week.startOfWeek(containing: $0.day) }
            points = grouped
                .map { start, items in
                    ChartPoint(day: start, value: items.map(\.value).reduce(0, +) / Double(items.count), bin: .week)
                }
                .sorted { $0.day < $1.day }
        } else {
            points = daily
        }
        return SeriesStat(
            meta: meta,
            points: points,
            goal: goal,
            average: daily.isEmpty ? nil : daily.map(\.value).reduce(0, +) / Double(daily.count),
            daysMet: values.filter(\.isCompleted).count,
            daysMeasured: values.count)
    }
}
