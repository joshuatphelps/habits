/// Raw values match `Calendar.component(.weekday, ...)`: Sunday is 1.
public enum Weekday: Int, CaseIterable, Codable, Sendable, Comparable {
    case sunday = 1, monday, tuesday, wednesday, thursday, friday, saturday

    public static func < (lhs: Weekday, rhs: Weekday) -> Bool {
        lhs.rawValue < rhs.rawValue
    }
}

/// How weeks are split, for "N times per week" habits and weekly stats.
public struct WeekRules: Hashable, Codable, Sendable {
    public var firstWeekday: Weekday

    public init(firstWeekday: Weekday = .monday) {
        self.firstWeekday = firstWeekday
    }

    public func startOfWeek(containing day: DayKey) -> DayKey {
        let offset = (day.weekday.rawValue - firstWeekday.rawValue + 7) % 7
        return day.adding(days: -offset)
    }

    /// The seven days of the week that contains `day`, in order.
    public func days(inWeekContaining day: DayKey) -> [DayKey] {
        let start = startOfWeek(containing: day)
        return (0..<7).map { start.adding(days: $0) }
    }
}
