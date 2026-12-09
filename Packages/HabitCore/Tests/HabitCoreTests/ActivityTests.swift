import Testing
@testable import HabitCore

@Suite("Activity")
struct ActivityTests {
    @Test func progressIsValueOverGoal() {
        #expect(RingReading(value: 250, goal: 500, unit: "Cal").progress == 0.5)
        #expect(RingReading(value: 600, goal: 500, unit: "Cal").progress == 1.2)
        #expect(RingReading(value: 10, goal: 0, unit: "min").progress == nil)
    }

    @Test func picksTheRightRing() {
        let day = ActivityDay(
            day: d("2026-12-08"),
            move: RingReading(value: 1, goal: 2, unit: "Cal"),
            exercise: RingReading(value: 3, goal: 4, unit: "min"))
        #expect(day.reading(for: .move)?.value == 1)
        #expect(day.reading(for: .exercise)?.value == 3)
        #expect(day.reading(for: .stand) == nil)
    }

    @Test func allRingsClosesOnlyWhenEveryRingCloses() {
        var day = ActivityDay(
            day: d("2026-12-08"),
            move: RingReading(value: 600, goal: 500, unit: "Cal"),
            exercise: RingReading(value: 30, goal: 30, unit: "min"),
            stand: RingReading(value: 8, goal: 12, unit: "hr"))
        #expect(day.reading(for: .all) == RingReading(value: 2, goal: 3, unit: "rings"))
        #expect(day.reading(for: .all)?.progress ?? 0 < 1)

        day.stand = RingReading(value: 12, goal: 12, unit: "hr")
        #expect(day.reading(for: .all)?.progress == 1)

        // Rings without a goal are left out; no rings at all means no data.
        day.stand = RingReading(value: 3, goal: 0, unit: "hr")
        #expect(day.reading(for: .all) == RingReading(value: 2, goal: 2, unit: "rings"))
        #expect(ActivityDay(day: d("2026-12-08")).reading(for: .all) == nil)
    }

    @Test func findsGapsBetweenDays() {
        let days: Set<DayKey> = [d("2026-12-02"), d("2026-12-03"), d("2026-12-06")]
        let gaps = DayRange.gaps(in: days, from: d("2026-12-01"), through: d("2026-12-08"))
        #expect(gaps == [
            DayRange(start: d("2026-12-01"), end: d("2026-12-01")),
            DayRange(start: d("2026-12-04"), end: d("2026-12-05")),
            DayRange(start: d("2026-12-07"), end: d("2026-12-08")),
        ])
        #expect(DayRange.gaps(in: [], from: d("2026-12-01"), through: d("2026-12-02"))
            == [DayRange(start: d("2026-12-01"), end: d("2026-12-02"))])
        #expect(DayRange.gaps(in: [d("2026-12-01")], from: d("2026-12-01"), through: d("2026-12-01")).isEmpty)
    }
}
