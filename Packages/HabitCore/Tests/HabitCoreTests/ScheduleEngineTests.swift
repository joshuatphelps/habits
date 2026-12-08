import Testing
@testable import HabitCore

@Suite("ScheduleEngine")
struct ScheduleEngineTests {
    let engine = ScheduleEngine(week: WeekRules(firstWeekday: .monday))

    @Test func dailyIsAlwaysScheduledWhileActive() {
        let h = habit(.daily, start: "2026-12-07")
        #expect(engine.isScheduled(h, on: d("2026-12-07")))
        #expect(engine.isScheduled(h, on: d("2026-12-13")))
        #expect(!engine.isScheduled(h, on: d("2026-12-06")))
    }

    @Test func weekdaysMatchChosenDays() {
        let h = habit(.weekdays([.monday, .wednesday, .friday]))
        #expect(engine.isScheduled(h, on: d("2026-12-07")))   // Mon
        #expect(!engine.isScheduled(h, on: d("2026-12-08")))  // Tue
        #expect(engine.isScheduled(h, on: d("2026-12-09")))   // Wed
        #expect(!engine.isScheduled(h, on: d("2026-12-13")))  // Sun
    }

    @Test func archivedAndPausedDaysAreNotScheduled() {
        let h = habit(
            .daily,
            pauses: [DayRange(start: d("2026-12-02"), end: d("2026-12-03"))],
            archived: "2026-12-10")
        #expect(engine.isScheduled(h, on: d("2026-12-01")))
        #expect(!engine.isScheduled(h, on: d("2026-12-02")))
        #expect(!engine.isScheduled(h, on: d("2026-12-03")))
        #expect(engine.isScheduled(h, on: d("2026-12-09")))
        #expect(!engine.isScheduled(h, on: d("2026-12-10")))
    }

    @Test func weekProgressCountsCompletionsInTheWeek() {
        let h = habit(.timesPerWeek(3), done: ["2026-12-06", "2026-12-07", "2026-12-09"])
        let progress = engine.weekProgress(h, weekContaining: d("2026-12-08"))
        // 12-06 belongs to the previous week.
        #expect(progress == WeekProgress(completed: 2, target: 3))
        #expect(progress?.isMet == false)
        #expect(engine.weekProgress(habit(.daily), weekContaining: d("2026-12-08")) == nil)
    }

    @Test func mustDoWhenRemainingDaysEqualRemainingNeed() {
        // Needs 3 in the week of 12-07; nothing done yet.
        let h = habit(.timesPerWeek(3), start: "2026-12-07")
        #expect(!engine.isMustDo(h, on: d("2026-12-10")))  // Thu: 4 days left
        #expect(engine.isMustDo(h, on: d("2026-12-11")))   // Fri: 3 days left
        #expect(engine.isMustDo(h, on: d("2026-12-13")))   // Sun: 1 left, still needs 3

        let twoDone = habit(.timesPerWeek(3), start: "2026-12-07", done: ["2026-12-07", "2026-12-08"])
        #expect(!engine.isMustDo(twoDone, on: d("2026-12-12")))  // Sat: 2 left, needs 1
        #expect(engine.isMustDo(twoDone, on: d("2026-12-13")))   // Sun: 1 left, needs 1

        let met = habit(
            .timesPerWeek(2), start: "2026-12-07", done: ["2026-12-07", "2026-12-08"])
        #expect(!engine.isMustDo(met, on: d("2026-12-13")))
    }

    @Test func mustDoIgnoresInactiveDays() {
        // Paused Sat–Sun, so Friday is the last chance for the 1 needed completion.
        let h = habit(
            .timesPerWeek(1), start: "2026-12-07",
            pauses: [DayRange(start: d("2026-12-12"), end: d("2026-12-13"))])
        #expect(!engine.isMustDo(h, on: d("2026-12-10")))
        #expect(engine.isMustDo(h, on: d("2026-12-11")))
        #expect(!engine.isMustDo(h, on: d("2026-12-12")))
    }
}
