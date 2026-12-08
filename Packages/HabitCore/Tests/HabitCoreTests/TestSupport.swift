import Foundation
@testable import HabitCore

/// `d("2026-12-08")`. Crashes on a bad string, which is what a test wants.
func d(_ string: String) -> DayKey {
    guard let key = DayKey(rawValue: string) else { fatalError("Bad day \(string)") }
    return key
}

/// Monday 2026-11-30 is the default start day in these tests.
/// The week of 2026-12-07 runs Monday 12-07 through Sunday 12-13.
func habit(
    _ schedule: Schedule = .daily,
    goal: Goal = .binary,
    start: String = "2026-11-30",
    done: [String] = [],
    amounts: [String: Double] = [:],
    grace: Int = 1,
    weight: Double = 1,
    pauses: [DayRange] = [],
    archived: String? = nil
) -> HabitRecord {
    var values: [DayKey: Double] = [:]
    for day in done { values[d(day)] = goal.target }
    for (day, amount) in amounts { values[d(day)] = amount }
    return HabitRecord(
        schedule: schedule,
        goal: goal,
        weight: weight,
        graceMisses: grace,
        startDay: d(start),
        archivedDay: archived.map(d),
        pauses: pauses,
        values: values
    )
}

/// Every day from `start` through `end` as strings, for `done:` lists.
func span(_ start: String, _ end: String) -> [String] {
    DayKey.days(from: d(start), through: d(end)).map(\.rawValue)
}
