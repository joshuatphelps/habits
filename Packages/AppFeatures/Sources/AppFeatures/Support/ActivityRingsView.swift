import DesignSystem
import HabitCore
import SwiftUI
#if canImport(HealthKitUI)
import HealthKit
import HealthKitUI

/// Apple's own Move, Exercise and Stand rings (`HKActivityRingView`) for one day.
/// Apple's guidelines allow these only for real activity data, so feed it Health readings.
/// With no data it draws empty rings.
struct ActivityRingsView: UIViewRepresentable {
    let activity: ActivityDay?

    func makeUIView(context: Context) -> HKActivityRingView {
        let view = HKActivityRingView()
        view.backgroundColor = .clear
        view.isUserInteractionEnabled = false
        return view
    }

    func updateUIView(_ view: HKActivityRingView, context: Context) {
        let summary = activity.map(Self.summary(for:))
        view.setActivitySummary(summary, animated: !context.transaction.disablesAnimations)
    }

    /// Rebuilds a summary from the readings `HealthKitStore` already parsed.
    static func summary(for day: ActivityDay) -> HKActivitySummary {
        let summary = HKActivitySummary()
        if let move = day.move {
            if move.unit == "min" {
                summary.activityMoveMode = .appleMoveTime
                summary.appleMoveTime = HKQuantity(unit: .minute(), doubleValue: move.value)
                summary.appleMoveTimeGoal = HKQuantity(unit: .minute(), doubleValue: move.goal)
            } else {
                summary.activeEnergyBurned = HKQuantity(unit: .kilocalorie(), doubleValue: move.value)
                summary.activeEnergyBurnedGoal = HKQuantity(unit: .kilocalorie(), doubleValue: move.goal)
            }
        }
        if let exercise = day.exercise {
            summary.appleExerciseTime = HKQuantity(unit: .minute(), doubleValue: exercise.value)
            summary.exerciseTimeGoal = HKQuantity(unit: .minute(), doubleValue: exercise.goal)
        }
        if let stand = day.stand {
            summary.appleStandHours = HKQuantity(unit: .count(), doubleValue: stand.value)
            summary.standHoursGoal = HKQuantity(unit: .count(), doubleValue: stand.goal)
        }
        return summary
    }
}

/// The rings sized to sit where a `HabitIcon` would. Macs have no HealthKitUI,
/// so there the habit's own icon stands in (`symbol` and `tint`).
struct ActivityRingsIcon: View {
    let activity: ActivityDay?
    var symbol: String
    var tint: Color
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = Metrics.rowIcon

    var body: some View {
        ActivityRingsView(activity: activity)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}
#else
/// Macs have no HealthKitUI (and no Health data), so ring habits show their own icon.
struct ActivityRingsIcon: View {
    let activity: ActivityDay?
    var symbol: String
    var tint: Color

    var body: some View {
        HabitIcon(symbol: symbol, tint: tint)
    }
}
#endif
