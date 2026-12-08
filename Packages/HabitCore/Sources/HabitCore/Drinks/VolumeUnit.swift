import Foundation

/// Volume units for drink tracking. Raw values are what the app stores and shows.
public enum VolumeUnit: String, CaseIterable, Codable, Sendable, Identifiable {
    /// US fluid ounces, matching Apple Health's `fluidOunceUS`.
    case fluidOunces = "oz"
    case milliliters = "mL"
    case liters = "L"

    public var id: String { rawValue }

    public var unitVolume: UnitVolume {
        switch self {
        case .fluidOunces: return .fluidOunces
        case .milliliters: return .milliliters
        case .liters: return .liters
        }
    }

    public func convert(_ value: Double, to other: VolumeUnit) -> Double {
        guard self != other else { return value }
        return Measurement(value: value, unit: unitVolume).converted(to: other.unitVolume).value
    }

    /// Rounds to a step that reads well in this unit: whole ounces, 10 mL, 0.05 L.
    public func tidy(_ value: Double) -> Double {
        let step: Double
        switch self {
        case .fluidOunces: step = 1
        case .milliliters: step = 10
        case .liters: step = 0.05
        }
        return (value / step).rounded() * step
    }
}
