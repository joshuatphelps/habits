import Testing
@testable import HabitCore

@Suite("StatsEngine")
struct StatsEngineTests {
    let week = WeekRules(firstWeekday: .monday)
    var engine: StatsEngine { StatsEngine(week: week) }
    /// Tuesday.
    let today = d("2026-12-08")

    /// A mix of schedules, goals, gaps and pauses over about ten weeks.
    var mixedHabits: [HabitRecord] {
        let days = span("2026-10-01", "2026-12-08")
        return [
            habit(start: "2026-10-01", done: days.enumerated().filter { $0.offset % 3 != 0 }.map(\.element)),
            habit(start: "2026-10-05", done: days.enumerated().filter { $0.offset % 5 < 2 }.map(\.element), grace: 0),
            habit(.weekdays([.monday, .wednesday, .friday]), start: "2026-10-01",
                  done: days.enumerated().filter { $0.offset % 2 == 0 }.map(\.element)),
            habit(.timesPerWeek(3), start: "2026-10-08",
                  done: days.enumerated().filter { $0.offset % 4 == 1 || $0.offset % 7 == 0 }.map(\.element),
                  pauses: [DayRange(start: d("2026-11-10"), end: d("2026-11-16"))]),
            habit(goal: .quantity(target: 64), start: "2026-10-15",
                  amounts: Dictionary(uniqueKeysWithValues: days.enumerated().map { ($0.element, Double($0.offset % 9) * 10) })),
            habit(.timesPerWeek(1), start: "2026-11-01", done: ["2026-11-03", "2026-11-20", "2026-12-01"], grace: 2),
        ]
    }

    // MARK: Agreement with the per-day engines

    @Test func streakSeriesMatchesPerDayStreaks() {
        let streaks = StreakEngine(week: week)
        for record in mixedHabits {
            let series = streaks.endOfDaySeries(for: record, from: d("2026-09-25"), through: today)
            for day in DayKey.days(from: d("2026-09-25"), through: today) {
                let expected = streaks.streak(for: record, asOf: day, dayIsOver: true)
                let actual = series[day] ?? Streak(current: 0, best: 0, unit: expected.unit)
                #expect(actual.current == expected.current, "\(day) current")
                #expect(actual.best == expected.best, "\(day) best")
            }
        }
    }

    @Test func rangeScoresMatchScoringEachDay() {
        let habits = mixedHabits
        let range = DayRange(start: d("2026-10-01"), end: today)
        let scorer = ScoreEngine(week: week)
        let expected = DayKey.days(from: range.start, through: today).compactMap {
            scorer.score(on: $0, habits: habits, dayIsOver: $0 < today)
        }
        #expect(engine.scores(habits: habits, in: range, today: today) == expected)
        #expect(expected.count > 60)
    }

    // MARK: Ranges

    @Test func rangesEndTodayAndStartNoEarlierThanTheFirstHabit() {
        #expect(StatsRange.week.days(endingOn: today, earliest: d("2026-01-01"))
            == DayRange(start: d("2026-12-02"), end: today))
        #expect(StatsRange.week.days(endingOn: today, earliest: d("2026-12-05"))
            == DayRange(start: d("2026-12-05"), end: today))
        #expect(StatsRange.quarter.days(endingOn: today, earliest: d("2026-01-01"))
            == DayRange(start: today.adding(days: -89), end: today))
        #expect(StatsRange.all.days(endingOn: today, earliest: d("2026-01-01"))
            == DayRange(start: d("2026-01-01"), end: today))
        #expect(StatsRange.all.days(endingOn: today, earliest: nil) == nil)
        #expect(StatsRange.month.days(endingOn: today, earliest: d("2026-12-09")) == nil)
    }

    // MARK: Summaries

    @Test func summarisesScores() {
        let habits = [
            habit(start: "2026-12-05", done: ["2026-12-05", "2026-12-06", "2026-12-07"]),
            habit(start: "2026-12-05", done: ["2026-12-05", "2026-12-07"]),
        ]
        let scores = engine.scores(
            habits: habits, in: DayRange(start: d("2026-12-05"), end: today), today: today)
        // 12-05 both done; 12-06 one; 12-07 both plus a 3-day streak kept;
        // today nothing yet, but both streaks still alive.
        #expect(scores.map(\.value) == [100, 50, 100, 20])

        let summary = engine.summary(of: scores)
        #expect(summary.averageScore == 68)
        #expect(summary.perfectDays == 2)
        #expect(summary.scoredDays == 4)
        #expect(summary.completionRate == 5.0 / 8.0)

        let weekly = engine.weeklyAverages(scores)
        #expect(weekly.map(\.weekStart) == [d("2026-11-30"), d("2026-12-07")])
        #expect(weekly.map(\.average) == [75, 60])
        #expect(weekly.map(\.days) == [2, 2])
    }

    @Test func emptySummaryHasNoAverage() {
        let summary = engine.summary(of: [])
        #expect(summary.averageScore == nil)
        #expect(summary.completionRate == nil)
        #expect(summary.scoredDays == 0)
    }

    @Test func dailyRateIgnoresUnfinishedToday() throws {
        let range = DayRange(start: d("2026-12-02"), end: today)
        var record = habit(start: "2026-12-02", done: span("2026-12-02", "2026-12-05") + ["2026-12-07"])
        var summary = engine.habitSummary(record, in: range, today: today)
        #expect(summary.completed == 5)
        #expect(summary.opportunities == 6)
        #expect(summary.daysDone == 5)
        #expect(summary.unit == .days)
        #expect(summary.streak.current == 5)

        record.values[today] = 1
        summary = engine.habitSummary(record, in: range, today: today)
        #expect(try #require(summary.rate) == 6.0 / 7.0)
    }

    @Test func weekdayRateCountsOnlyScheduledDays() {
        let record = habit(.weekdays([.monday, .wednesday, .friday]),
                           done: ["2026-11-30", "2026-12-02", "2026-12-07"])
        let range = StatsRange.month.days(endingOn: today, earliest: record.startDay)!
        let summary = engine.habitSummary(record, in: range, today: today)
        #expect(summary.completed == 3)
        #expect(summary.opportunities == 4)
    }

    @Test func weeklyRateCountsWeeksMet() {
        var record = habit(.timesPerWeek(2), start: "2026-11-23",
                           done: ["2026-11-24", "2026-11-26", "2026-12-01", "2026-12-07"])
        let range = DayRange(start: d("2026-11-23"), end: today)
        var summary = engine.habitSummary(record, in: range, today: today)
        // Week of 11-23 met, week of 11-30 missed, this week not met yet.
        #expect(summary.completed == 1)
        #expect(summary.opportunities == 2)
        #expect(summary.unit == .weeks)
        #expect(summary.daysDone == 4)

        record.values[today] = 1
        summary = engine.habitSummary(record, in: range, today: today)
        #expect(summary.completed == 2)
        #expect(summary.opportunities == 3)
    }

    @Test func noHistoryMeansNoRate() {
        let record = habit(start: "2026-12-08")
        let summary = engine.habitSummary(record, in: DayRange(start: today, end: today), today: today)
        #expect(summary.rate == nil)
    }

    // MARK: Chart series

    @Test func dailyValuesLeaveGapsForInactiveDays() {
        let record = habit(goal: .quantity(target: 64), start: "2026-12-04",
                           amounts: ["2026-12-04": 64, "2026-12-05": 32],
                           pauses: [DayRange(start: d("2026-12-06"), end: d("2026-12-06"))])
        let values = engine.dailyValues(record, in: DayRange(start: d("2026-12-01"), end: today), today: today)
        #expect(values.map(\.day) == [d("2026-12-04"), d("2026-12-05"), d("2026-12-07"), today])
        #expect(values.map(\.progress) == [1, 0.5, 0, 0])
        #expect(values.map(\.isCompleted) == [true, false, false, false])
    }

    @Test func weeklyCompletionSkipsWeeksBeforeTheStart() {
        let record = habit(done: span("2026-11-30", "2026-12-03") + ["2026-12-07"])
        let weeks = engine.weeklyCompletion(record, weeks: 3, today: today)
        #expect(weeks == [
            WeekCompletion(weekStart: d("2026-11-30"), done: 4, due: 7),
            WeekCompletion(weekStart: d("2026-12-07"), done: 1, due: 2),
        ])
        #expect(weeks[1].rate == 0.5)
    }

    @Test func weeklyCompletionUsesTheTargetForNPerWeek() {
        let record = habit(.timesPerWeek(3), done: ["2026-12-01", "2026-12-02", "2026-12-03", "2026-12-04"])
        let weeks = engine.weeklyCompletion(record, weeks: 2, today: today)
        #expect(weeks.map(\.due) == [3, 3])
        #expect(weeks.map(\.rate) == [1, 0])
    }
}
