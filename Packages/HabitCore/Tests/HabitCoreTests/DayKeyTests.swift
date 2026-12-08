import Foundation
import Testing
@testable import HabitCore

@Suite("DayKey")
struct DayKeyTests {
    @Test func parsesAndFormats() {
        let key = DayKey(rawValue: "2026-12-08")
        #expect(key == DayKey(year: 2026, month: 12, day: 8))
        #expect(key?.rawValue == "2026-12-08")
        #expect(DayKey(year: 2027, month: 1, day: 5).description == "2027-01-05")
    }

    @Test(arguments: ["2026-02-30", "2026-13-01", "2026-1-01", "20261208", "", "abcd-ef-gh"])
    func rejectsInvalidStrings(_ string: String) {
        #expect(DayKey(rawValue: string) == nil)
    }

    @Test func acceptsLeapDay() {
        #expect(DayKey(rawValue: "2028-02-29") != nil)
        #expect(DayKey(rawValue: "2026-02-29") == nil)
    }

    @Test func addsDaysAcrossMonthsAndYears() {
        #expect(d("2026-12-31").adding(days: 1) == d("2027-01-01"))
        #expect(d("2026-03-01").adding(days: -1) == d("2026-02-28"))
        #expect(d("2026-12-08").adding(days: 0) == d("2026-12-08"))
    }

    @Test func countsDaysBetween() {
        #expect(d("2026-12-01").days(until: d("2026-12-08")) == 7)
        #expect(d("2026-12-08").days(until: d("2026-12-01")) == -7)
        #expect(d("2026-12-31").days(until: d("2027-01-01")) == 1)
    }

    @Test func knowsItsWeekday() {
        #expect(d("2026-12-07").weekday == .monday)
        #expect(d("2026-12-08").weekday == .tuesday)
        #expect(d("2026-12-13").weekday == .sunday)
    }

    @Test func ordersChronologically() {
        #expect(d("2026-11-30") < d("2026-12-01"))
        #expect(d("2026-12-31") < d("2027-01-01"))
        #expect(!(d("2026-12-08") < d("2026-12-08")))
    }

    @Test func listsDayRanges() {
        #expect(DayKey.days(from: d("2026-12-30"), through: d("2027-01-02")).map(\.rawValue)
            == ["2026-12-30", "2026-12-31", "2027-01-01", "2027-01-02"])
        #expect(DayKey.days(from: d("2026-12-08"), through: d("2026-12-07")).isEmpty)
    }

    @Test func respectsTimeZoneAndDayStartHour() throws {
        let newYork = try #require(TimeZone(identifier: "America/New_York"))
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = newYork
        // 2:00 am on Dec 9 in New York.
        let lateNight = try #require(
            calendar.date(from: DateComponents(year: 2026, month: 12, day: 9, hour: 2)))

        #expect(DayKey(date: lateNight, timeZone: newYork) == d("2026-12-09"))
        // With days starting at 3 am, 2 am still belongs to Dec 8.
        #expect(DayKey(date: lateNight, timeZone: newYork, dayStartHour: 3) == d("2026-12-08"))

        // The same instant is already 07:00 on Dec 9 in UTC.
        let utc = try #require(TimeZone(secondsFromGMT: 0))
        #expect(DayKey(date: lateNight, timeZone: utc, dayStartHour: 3) == d("2026-12-09"))
    }

    @Test func matchesFoundationCalendarOverManyYears() throws {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = try #require(TimeZone(secondsFromGMT: 0))
        let origin = try #require(calendar.date(from: DateComponents(year: 1990, month: 1, day: 1)))
        let start = d("1990-01-01")
        for offset in stride(from: 0, to: 20_000, by: 2) {
            let date = try #require(calendar.date(byAdding: .day, value: offset, to: origin))
            let parts = calendar.dateComponents([.year, .month, .day, .weekday], from: date)
            let key = start.adding(days: offset)
            #expect(key == DayKey(year: parts.year!, month: parts.month!, day: parts.day!))
            #expect(key.weekday.rawValue == parts.weekday)
            #expect(start.days(until: key) == offset)
            #expect(DayKey(ordinal: key.ordinal) == key)
        }
    }

    @Test func ordinalStartsAtTheUnixEpoch() {
        #expect(d("1970-01-01").ordinal == 0)
        #expect(d("1970-01-01").weekday == .thursday)
        #expect(d("1969-12-31").ordinal == -1)
        #expect(DayKey(ordinal: 20_794) == d("2026-12-07"))
    }

    @Test func movesByMonths() {
        #expect(d("2026-01-31").adding(months: 1) == d("2026-02-28"))
        #expect(d("2028-01-31").adding(months: 1) == d("2028-02-29"))
        #expect(d("2026-12-08").adding(months: 1) == d("2027-01-08"))
        #expect(d("2026-03-15").adding(months: -14) == d("2025-01-15"))
        #expect(d("2026-12-08").startOfMonth == d("2026-12-01"))
        #expect(DayKey.daysInMonth(year: 2026, month: 2) == 28)
        #expect(DayKey.daysInMonth(year: 2000, month: 2) == 29)
        #expect(DayKey.daysInMonth(year: 2100, month: 2) == 28)
        #expect(DayKey.daysInMonth(year: 2026, month: 11) == 30)
    }

    @Test func codesAsAPlainString() throws {
        let data = try JSONEncoder().encode([d("2026-12-08")])
        #expect(String(decoding: data, as: UTF8.self) == #"["2026-12-08"]"#)
        let decoded = try JSONDecoder().decode([DayKey].self, from: data)
        #expect(decoded == [d("2026-12-08")])
        #expect(throws: DecodingError.self) {
            try JSONDecoder().decode([DayKey].self, from: Data(#"["nope"]"#.utf8))
        }
    }
}

@Suite("WeekRules")
struct WeekRulesTests {
    @Test func findsStartOfWeek() {
        let monday = WeekRules(firstWeekday: .monday)
        #expect(monday.startOfWeek(containing: d("2026-12-08")) == d("2026-12-07"))
        #expect(monday.startOfWeek(containing: d("2026-12-13")) == d("2026-12-07"))
        #expect(monday.startOfWeek(containing: d("2026-12-07")) == d("2026-12-07"))

        let sunday = WeekRules(firstWeekday: .sunday)
        #expect(sunday.startOfWeek(containing: d("2026-12-08")) == d("2026-12-06"))
        #expect(sunday.startOfWeek(containing: d("2026-12-13")) == d("2026-12-13"))
    }

    @Test func listsSevenDays() {
        let days = WeekRules().days(inWeekContaining: d("2026-12-10"))
        #expect(days.count == 7)
        #expect(days.first == d("2026-12-07"))
        #expect(days.last == d("2026-12-13"))
    }
}
