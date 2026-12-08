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

    /// Day arithmetic runs on a fixed Gregorian/UTC calendar, so it does not
    /// depend on the device's calendar, locale or time zone.
    static let utcCalendar: Calendar = {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0)!
        return calendar
    }()

    var utcDate: Date {
        Self.utcCalendar.date(from: DateComponents(year: year, month: month, day: day))!
    }

    init(utcDate: Date) {
        let parts = Self.utcCalendar.dateComponents([.year, .month, .day], from: utcDate)
        self.init(year: parts.year!, month: parts.month!, day: parts.day!)
    }

    public func adding(days: Int) -> DayKey {
        DayKey(utcDate: Self.utcCalendar.date(byAdding: .day, value: days, to: utcDate)!)
    }

    /// Whole days from `self` to `other` (negative if `other` is earlier).
    public func days(until other: DayKey) -> Int {
        Self.utcCalendar.dateComponents([.day], from: utcDate, to: other.utcDate).day!
    }

    public var weekday: Weekday {
        Weekday(rawValue: Self.utcCalendar.component(.weekday, from: utcDate))!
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
        let candidate = DayKey(year: year, month: month, day: day)
        // Rejects days that don't exist, such as 2026-02-30.
        guard DayKey(utcDate: candidate.utcDate) == candidate else { return nil }
        self = candidate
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
