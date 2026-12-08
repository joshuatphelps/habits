import Testing
@testable import HabitCore

@Suite("ScoreEngine")
struct ScoreEngineTests {
    let engine = ScoreEngine(week: WeekRules(firstWeekday: .monday))
    let today = d("2026-12-08")

    @Test func allDoneScores100() throws {
        let habits = [
            habit(start: "2026-12-08", done: ["2026-12-08"]),
            habit(start: "2026-12-08", done: ["2026-12-08"]),
        ]
        let score = try #require(engine.score(on: today, habits: habits, dayIsOver: false))
        #expect(score.value == 100)
        #expect(score.completionRatio == 1)
        #expect(score.streakRatio == nil)
        #expect(score.countedHabits == 2)
        #expect(score.completedHabits == 2)
    }

    @Test func halfDoneScores50() throws {
        let habits = [
            habit(start: "2026-12-08", done: ["2026-12-08"]),
            habit(start: "2026-12-08"),
        ]
        #expect(try #require(engine.score(on: today, habits: habits, dayIsOver: true)).value == 50)
    }

    @Test func quantityGoalsGivePartialCredit() throws {
        let habits = [
            habit(goal: .quantity(target: 64), start: "2026-12-08", amounts: ["2026-12-08": 32]),
            habit(start: "2026-12-08", done: ["2026-12-08"]),
        ]
        let score = try #require(engine.score(on: today, habits: habits, dayIsOver: false))
        #expect(score.value == 75)
        #expect(score.completedHabits == 1)
    }

    @Test func weightsChangeTheMix() throws {
        let habits = [
            habit(start: "2026-12-08", done: ["2026-12-08"], weight: 3),
            habit(start: "2026-12-08", weight: 1),
            habit(start: "2026-12-08", weight: 0),  // left out
        ]
        let score = try #require(engine.score(on: today, habits: habits, dayIsOver: true))
        #expect(score.value == 75)
        #expect(score.countedHabits == 2)
    }

    @Test func unscheduledHabitsDoNotCount() {
        let h = habit(.weekdays([.monday]), start: "2026-12-07")
        #expect(engine.score(on: today, habits: [h], dayIsOver: true) == nil)
    }

    @Test func weeklyHabitCountsOnlyWhenDoneOrMustDo() throws {
        let notDone = habit(.timesPerWeek(2), start: "2026-12-07")
        #expect(engine.score(on: today, habits: [notDone], dayIsOver: true) == nil)

        let done = habit(.timesPerWeek(2), start: "2026-12-07", done: ["2026-12-08"])
        #expect(try #require(engine.score(on: today, habits: [done], dayIsOver: true)).value == 100)

        // Friday 12-11: 3 days left, 3 needed, so it counts and is missed.
        let mustDo = habit(.timesPerWeek(3), start: "2026-12-07")
        let score = try #require(engine.score(on: d("2026-12-11"), habits: [mustDo], dayIsOver: true))
        #expect(score.value == 0)
        #expect(score.countedHabits == 1)
    }

    @Test func streakPartRewardsKeepingStreaksAlive() throws {
        // A 7-day streak going into 12-08, then 12-08 missed.
        let strict = habit(start: "2026-12-01", done: span("2026-12-01", "2026-12-07"), grace: 0)
        let broken = try #require(engine.score(on: today, habits: [strict], dayIsOver: true))
        #expect(broken.streaksAtStake == 1)
        #expect(broken.streaksKept == 0)
        #expect(broken.value == 0)

        // With one forgiven miss the streak survives: 0/80 + 20/20.
        let forgiving = habit(start: "2026-12-01", done: span("2026-12-01", "2026-12-07"), grace: 1)
        let kept = try #require(engine.score(on: today, habits: [forgiving], dayIsOver: true))
        #expect(kept.streaksKept == 1)
        #expect(kept.value == 20)
    }

    @Test func todaysUnfinishedHabitDoesNotYetBreakItsStreak() throws {
        let strict = habit(start: "2026-12-01", done: span("2026-12-01", "2026-12-07"), grace: 0)
        let score = try #require(engine.score(on: today, habits: [strict], dayIsOver: false))
        #expect(score.streaksKept == 1)
        #expect(score.value == 20)
    }

    @Test func customWeights() throws {
        let custom = ScoreEngine(weights: ScoreWeights(completion: 50, streaks: 50))
        let h = habit(start: "2026-12-01", done: span("2026-12-01", "2026-12-07"), grace: 1)
        #expect(try #require(custom.score(on: today, habits: [h], dayIsOver: true)).value == 50)
    }

    @Test func emptyDayHasNoScore() {
        #expect(engine.score(on: today, habits: [], dayIsOver: true) == nil)
        let archived = habit(archived: "2026-12-05")
        #expect(engine.score(on: today, habits: [archived], dayIsOver: true) == nil)
    }
}

@Suite("DrinkMath")
struct DrinkMathTests {
    @Test func hydrationScalesByPercent() {
        #expect(DrinkMath.hydratingAmount(amount: 12, hydrationPercent: 90) == 10.8)
        #expect(DrinkMath.hydratingAmount(amount: 8, hydrationPercent: 100) == 8)
        #expect(DrinkMath.hydratingAmount(amount: 8, hydrationPercent: 150) == 8)
        #expect(DrinkMath.hydratingAmount(amount: -3, hydrationPercent: 100) == 0)
    }

    @Test func caffeineScalesByServing() {
        #expect(DrinkMath.caffeine(amount: 16, servingAmount: 8, caffeinePerServing: 95) == 190)
        #expect(DrinkMath.caffeine(amount: 8, servingAmount: 0, caffeinePerServing: 95) == 0)
    }
}
