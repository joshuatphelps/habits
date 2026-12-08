/// The three Apple Watch activity rings.
public enum ActivityRing: String, CaseIterable, Codable, Sendable {
    case move
    case exercise
    case stand

    public var title: String {
        switch self {
        case .move: return "Move"
        case .exercise: return "Exercise"
        case .stand: return "Stand"
        }
    }
}

/// One ring's value against its goal for a day, e.g. 320 of 500 Cal.
public struct RingReading: Hashable, Codable, Sendable {
    public var value: Double
    public var goal: Double
    /// Display unit: "Cal", "min" or "hr".
    public var unit: String

    public init(value: Double, goal: Double, unit: String) {
        self.value = value
        self.goal = goal
        self.unit = unit
    }

    /// value ÷ goal (can pass 1), or nil when there is no goal to measure against.
    public var progress: Double? {
        goal > 0 ? max(value, 0) / goal : nil
    }
}

/// A day's activity rings, as Apple Health reports them.
public struct ActivityDay: Hashable, Codable, Sendable {
    public var day: DayKey
    public var move: RingReading?
    public var exercise: RingReading?
    public var stand: RingReading?

    public init(day: DayKey, move: RingReading? = nil, exercise: RingReading? = nil, stand: RingReading? = nil) {
        self.day = day
        self.move = move
        self.exercise = exercise
        self.stand = stand
    }

    public func reading(for ring: ActivityRing) -> RingReading? {
        switch ring {
        case .move: return move
        case .exercise: return exercise
        case .stand: return stand
        }
    }
}

extension DayRange {
    /// Runs of consecutive days from `start` through `end` that are missing
    /// from `days`, e.g. days with no Apple Watch data.
    public static func gaps(in days: Set<DayKey>, from start: DayKey, through end: DayKey) -> [DayRange] {
        var ranges: [DayRange] = []
        var runStart: DayKey?
        var previous: DayKey?
        for day in DayKey.days(from: start, through: end) {
            if days.contains(day) {
                if let runStart, let previous { ranges.append(DayRange(start: runStart, end: previous)) }
                runStart = nil
            } else if runStart == nil {
                runStart = day
            }
            previous = day
        }
        if let runStart, let previous { ranges.append(DayRange(start: runStart, end: previous)) }
        return ranges
    }
}
