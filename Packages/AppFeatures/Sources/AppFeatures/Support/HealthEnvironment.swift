import HabitStore
import HealthService
import SwiftUI

extension EnvironmentValues {
    /// The Health store views pass to `HabitActions`. The app sets the real
    /// `HealthKitStore`; left nil (previews), Health is simply skipped.
    @Entry public var healthStore: (any HealthStoring)? = nil

    /// Refreshes ring habits from Apple Health. nil in previews.
    @Entry public var ringSync: RingSync? = nil
}
