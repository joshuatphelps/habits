import Foundation

/// A calendar day with no time or time zone, e.g. `2026-12-08`.
///
/// Entries are stored against a `DayKey` rather than a `Date`, so travelling
/// across time zones never moves a completion to a different day.
public struct DayKey: Hashable, Comparable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int

    public init(year: Int, month: Int, day: Int) {
        self.year = year
        self.month = month
        self.day = day
    }

    /// The day that `date` falls on in `timeZone`, where a day starts at
    /// `dayStartHour` (0 = midnight, 3 = a day runs from 3 am to 3 am).
    public init(date: Date, timeZone: TimeZone = .current, dayStartHour: Int = 0) {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = timeZone
        let shifted = calendar.date(byAdding: .hour, value: -dayStartHour, to: date) ?? date
        let parts = calendar.dateComponents([.year, .month, .day], from: shifted)
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    // MARK: Arithmetic

    /// Days since 1970-01-01 (negative before it), in the proleptic Gregorian
    /// calendar. Day arithmetic is plain integer math on this number, so it
    /// never depends on the device's calendar, locale or time zone, and it is
    /// cheap enough to run across years of history.
    public var ordinal: Int {
        Self.daysFromCivil(year: year, month: month, day: day)
    }

    public init(ordinal: Int) {
        let civil = Self.civilFromDays(ordinal)
        self.init(year: civil.year, month: civil.month, day: civil.day)
    }

    public func adding(days: Int) -> DayKey {
        days == 0 ? self : DayKey(ordinal: ordinal + days)
    }

    /// Whole days from `self` to `other` (negative if `other` is earlier).
    public func days(until other: DayKey) -> Int {
        other.ordinal - ordinal
    }

    public var weekday: Weekday {
        // 1970-01-01 was a Thursday (raw value 5).
        let fromSunday = ((ordinal % 7) + 7 + 4) % 7
        return Weekday(rawValue: fromSunday + 1)!
    }

    /// The first day of this day's month.
    public var startOfMonth: DayKey {
        DayKey(year: year, month: month, day: 1)
    }

    /// The same day-of-month `months` months away, clamped to the month's
    /// length (Jan 31 + 1 month is Feb 28 or 29).
    public func adding(months: Int) -> DayKey {
        let total = year * 12 + (month - 1) + months
        let newYear = total >= 0 ? total / 12 : (total - 11) / 12
        let newMonth = total - newYear * 12 + 1
        return DayKey(
            year: newYear, month: newMonth,
            day: min(day, Self.daysInMonth(year: newYear, month: newMonth)))
    }

    public static func daysInMonth(year: Int, month: Int) -> Int {
        switch month {
        case 2:
            let isLeap = (year % 4 == 0 && year % 100 != 0) || year % 400 == 0
            return isLeap ? 29 : 28
        case 4, 6, 9, 11:
            return 30
        default:
            return 31
        }
    }

    // Howard Hinnant's days_from_civil / civil_from_days.
    static func daysFromCivil(year: Int, month: Int, day: Int) -> Int {
        let y = month <= 2 ? year - 1 : year
        let era = (y >= 0 ? y : y - 399) / 400
        let yearOfEra = y - era * 400
        let monthIndex = month > 2 ? month - 3 : month + 9
        let dayOfYear = (153 * monthIndex + 2) / 5 + day - 1
        let dayOfEra = yearOfEra * 365 + yearOfEra / 4 - yearOfEra / 100 + dayOfYear
        return era * 146_097 + dayOfEra - 719_468
    }

    static func civilFromDays(_ days: Int) -> (year: Int, month: Int, day: Int) {
        let z = days + 719_468
        let era = (z >= 0 ? z : z - 146_096) / 146_097
        let dayOfEra = z - era * 146_097
        let yearOfEra = (dayOfEra - dayOfEra / 1460 + dayOfEra / 36524 - dayOfEra / 146_096) / 365
        let dayOfYear = dayOfEra - (365 * yearOfEra + yearOfEra / 4 - yearOfEra / 100)
        let monthIndex = (5 * dayOfYear + 2) / 153
        let day = dayOfYear - (153 * monthIndex + 2) / 5 + 1
        let month = monthIndex < 10 ? monthIndex + 3 : monthIndex - 9
        let year = yearOfEra + era * 400 + (month <= 2 ? 1 : 0)
        return (year, month, day)
    }

    /// Every day from `start` through `end`, inclusive. Empty if `end < start`.
    public static func days(from start: DayKey, through end: DayKey) -> [DayKey] {
        guard start <= end else { return [] }
        return (0...start.days(until: end)).map { start.adding(days: $0) }
    }

    public static func < (lhs: DayKey, rhs: DayKey) -> Bool {
        (lhs.year, lhs.month, lhs.day) < (rhs.year, rhs.month, rhs.day)
    }
}

// MARK: - String form (`yyyy-MM-dd`)

// Deliberately not `RawRepresentable`: that would swap the cheap synthesized
// Hashable/Equatable for string-based defaults, and DayKey is a hot dictionary key.
extension DayKey: CustomStringConvertible {
    public var rawValue: String {
        String(format: "%04d-%02d-%02d", year, month, day)
    }

    public init?(rawValue: String) {
        let parts = rawValue.split(separator: "-")
        guard parts.count == 3,
              parts[0].count == 4, parts[1].count == 2, parts[2].count == 2,
              let year = Int(parts[0]), let month = Int(parts[1]), let day = Int(parts[2]),
              (1...12).contains(month), (1...31).contains(day)
        else { return nil }
        // Rejects days that don't exist, such as 2026-02-30.
        guard day <= Self.daysInMonth(year: year, month: month) else { return nil }
        self.init(year: year, month: month, day: day)
    }

    public var description: String { rawValue }
}

extension DayKey: Codable {
    public init(from decoder: any Decoder) throws {
        let container = try decoder.singleValueContainer()
        let string = try container.decode(String.self)
        guard let key = DayKey(rawValue: string) else {
            throw DecodingError.dataCorruptedError(
                in: container, debugDescription: "Expected a yyyy-MM-dd day, got \(string)")
        }
        self = key
    }

    public func encode(to encoder: any Encoder) throws {
        var container = encoder.singleValueContainer()
        try container.encode(rawValue)
    }
}
