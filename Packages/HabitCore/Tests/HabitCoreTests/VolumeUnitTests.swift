import Testing
@testable import HabitCore

@Suite("VolumeUnit")
struct VolumeUnitTests {
    @Test func convertsBetweenUnits() {
        #expect(abs(VolumeUnit.fluidOunces.convert(8, to: .milliliters) - 236.588) < 0.01)
        #expect(abs(VolumeUnit.liters.convert(2, to: .milliliters) - 2000) < 0.0001)
        #expect(abs(VolumeUnit.milliliters.convert(500, to: .fluidOunces) - 16.907) < 0.01)
        #expect(VolumeUnit.milliliters.convert(250, to: .milliliters) == 250)
    }

    @Test func tidiesToReadableSteps() {
        #expect(VolumeUnit.fluidOunces.tidy(67.6) == 68)
        #expect(VolumeUnit.milliliters.tidy(1892.7) == 1890)
        #expect(abs(VolumeUnit.liters.tidy(1.89) - 1.9) < 0.0001)
    }

    @Test func rawValuesAreTheStoredUnitStrings() {
        #expect(VolumeUnit(rawValue: "oz") == .fluidOunces)
        #expect(VolumeUnit(rawValue: "mL") == .milliliters)
        #expect(VolumeUnit(rawValue: "cups") == nil)
    }
}
