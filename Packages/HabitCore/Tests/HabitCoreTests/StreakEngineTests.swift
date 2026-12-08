import Testing
@testable import HabitCore

@Suite("StreakEngine — daily")
struct DailyStreakTests {
    let engine = StreakEngine(week: WeekRules(firstWeekday: .monday))

    @Test func countsConsecutiveCompletions() {
        let h = habit(done: span("2026-11-30", "2026-12-04"))
        let streak = engine.streak(for: h, asOf: d("2026-12-04"))
        #expect(streak == Streak(current: 5, best: 5, unit: .days))
        #expect(streak.isAlive)
    }

    @Test func forgivesOneMissedDay() {
        let h = habit(done: ["2026-11-30", "2026-12-01", "2026-12-03", "2026-12-04"])
        #expect(engine.streak(for: h, asOf: d("2026-12-04")).current == 4)
    }

    @Test func twoConsecutiveMissesReset() {
        let h = habit(done: ["2026-11-30", "2026-12-01", "2026-12-04"])
        let streak = engine.streak(for: h, asOf: d("2026-12-04"))
        #expect(streak.current == 1)
        #expect(streak.best == 2)
    }

    @Test func twoMissesBeforeTodayKillTheStreak() {
        // Done Mon–Tue, missed Wed–Thu, Friday (today) not done yet.
        let h = habit(done: ["2026-11-30", "2026-12-01"])
        let streak = engine.streak(for: h, asOf: d("2026-12-04"))
        #expect(streak.current == 0)
        #expect(!streak.isAlive)
        #expect(streak.best == 2)
    }

    @Test func todayIsNotAMissUntilItIsOver() {
        let h = habit(done: span("2026-11-30", "2026-12-03"), grace: 0)
        #expect(engine.streak(for: h, asOf: d("2026-12-04"), dayIsOver: false).current == 4)
        #expect(engine.streak(for: h, asOf: d("2026-12-04"), dayIsOver: true).current == 0)
    }

    @Test func graceIsConfigurable() {
        let missTwo = habit(done: ["2026-11-30", "2026-12-03"], grace: 2)
        #expect(engine.streak(for: missTwo, asOf: d("2026-12-03")).current == 2)

        let strict = habit(done: ["2026-11-30", "2026-12-02"], grace: 0)
        #expect(engine.streak(for: strict, asOf: d("2026-12-02")).current == 1)
    }

    @Test func weekdayScheduleSkipsUnscheduledDays() {
        let h = habit(
            .weekdays([.monday, .wednesday, .friday]),
            done: ["2026-11-30", "2026-12-02", "2026-12-04", "2026-12-07"],
            grace: 0)
        // Tuesday 12-08 is not scheduled, so nothing is missed.
        #expect(engine.streak(for: h, asOf: d("2026-12-08"), dayIsOver: true).current == 4)
    }

    @Test func pausesDoNotBreakStreaks() {
        let h = habit(
            done: ["2026-11-30", "2026-12-01", "2026-12-05"],
            grace: 0,
            pauses: [DayRange(start: d("2026-12-02"), end: d("2026-12-04"))])
        #expect(engine.streak(for: h, asOf: d("2026-12-05")).current == 3)
    }

    @Test func quantityGoalNeedsTheFullTarget() {
        let h = habit(
            goal: .quantity(target: 64),
            amounts: ["2026-11-30": 64, "2026-12-01": 70, "2026-12-02": 40],
            grace: 0)
        #expect(engine.streak(for: h, asOf: d("2026-12-02"), dayIsOver: true).current == 0)
        #expect(engine.streak(for: h, asOf: d("2026-12-01"), dayIsOver: true).current == 2)
    }

    @Test func nothingBeforeTheStartDay() {
        let h = habit(start: "2026-12-07")
        #expect(engine.streak(for: h, asOf: d("2026-12-01")) == Streak(current: 0, best: 0, unit: .days))
    }
}

@Suite("StreakEngine — N per week")
struct WeeklyStreakTests {
    let engine = StreakEngine(week: WeekRules(firstWeekday: .monday))

    @Test func countsWeeksThatHitTheTarget() {
        let h = habit(
            .timesPerWeek(3),
            done: ["2026-11-30", "2026-12-02", "2026-12-04", "2026-12-07"])
        // Week of 11-30 met; the current week (12-07) is not over, so it is neutral.
        let streak = engine.streak(for: h, asOf: d("2026-12-08"))
        #expect(streak == Streak(current: 1, best: 1, unit: .weeks))
    }

    @Test func currentWeekCountsAsSoonAsItIsMet() {
        let h = habit(
            .timesPerWeek(2),
            done: ["2026-11-30", "2026-12-01", "2026-12-07", "2026-12-08"])
        #expect(engine.streak(for: h, asOf: d("2026-12-08")).current == 2)
    }

    @Test func twoMissedWeeksReset() {
        // Weeks from Mon 11-02: met, missed, missed, met, met.
        let h = habit(
            .timesPerWeek(1),
            start: "2026-11-02",
            done: ["2026-11-03", "2026-11-24", "2026-12-01"])
        let streak = engine.streak(for: h, asOf: d("2026-12-06"), dayIsOver: true)
        #expect(streak.current == 2)
        #expect(streak.best == 2)
    }

    @Test func oneMissedWeekIsForgiven() {
        // Weeks from Mon 11-09: met, missed, met.
        let h = habit(
            .timesPerWeek(1),
            start: "2026-11-09",
            done: ["2026-11-10", "2026-11-24"])
        #expect(engine.streak(for: h, asOf: d("2026-11-29"), dayIsOver: true).current == 2)
    }

    @Test func endOfWeekCountsOnceTheLastDayIsOver() {
        // Week of 11-30 needs 2, only 1 done. Grace 0.
        let h = habit(.timesPerWeek(2), start: "2026-11-23",
                      done: ["2026-11-23", "2026-11-24", "2026-12-01"], grace: 0)
        #expect(engine.streak(for: h, asOf: d("2026-12-06"), dayIsOver: false).current == 1)
        #expect(engine.streak(for: h, asOf: d("2026-12-06"), dayIsOver: true).current == 0)
    }

    @Test func partWeeksAreNeverMisses() {
        // Starts on Thursday 12-03 and does nothing that week. Grace 0.
        let h = habit(.timesPerWeek(3), start: "2026-12-03",
                      done: ["2026-12-07", "2026-12-08", "2026-12-09"], grace: 0)
        #expect(engine.streak(for: h, asOf: d("2026-12-09")).current == 1)
    }
}
