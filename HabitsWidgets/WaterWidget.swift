import DesignSystem
import HabitStore
import SwiftData
import SwiftUI
import WidgetKit

/// Today's water against its goal, for the first drink-tracking habit.
struct WaterWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "WaterWidget", provider: WaterProvider()) { entry in
            WaterWidgetView(entry: entry)
                .containerBackground(.fill.tertiary, for: .widget)
        }
        .configurationDisplayName("Water")
        .description("How much you've had to drink today.")
        .supportedFamilies([.systemSmall])
    }
}

struct WaterEntry: TimelineEntry {
    var date: Date
    /// Nil when there is no water habit.
    var water: TodayWater?
}

struct WaterProvider: TimelineProvider {
    func placeholder(in context: Context) -> WaterEntry {
        WaterEntry(date: .now, water: .sample)
    }

    func getSnapshot(in context: Context, completion: @escaping (WaterEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Self.currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<WaterEntry>) -> Void) {
        // The app reloads widgets on every change; reset when the next day starts.
        completion(Timeline(entries: [Self.currentEntry()], policy: .after(TodayScore.nextDayStart())))
    }

    private static func currentEntry() -> WaterEntry {
        guard let container = try? HabitStoreContainer.make() else { return WaterEntry(date: .now) }
        return WaterEntry(date: .now, water: TodayWater.load(from: ModelContext(container)))
    }
}

struct WaterWidgetView: View {
    var entry: WaterEntry

    var body: some View {
        if let water = entry.water {
            filled(water)
        } else {
            VStack(spacing: Spacing.s) {
                Image(systemName: "drop.fill")
                    .font(.title)
                    .foregroundStyle(.cyan)
                Text("Add a habit with Track drinks on to see your water here.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .multilineTextAlignment(.center)
            }
        }
    }

    private func filled(_ water: TodayWater) -> some View {
        let tint = HabitTint(token: water.colorToken).color
        return VStack(alignment: .leading, spacing: Spacing.xs) {
            HStack {
                Label(water.name, systemImage: water.symbol)
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                Spacer(minLength: 0)
            }
            Spacer(minLength: 0)
            ZStack {
                ProgressRing(progress: water.progress, tint: tint, lineWidth: 9)
                    .widgetAccentable()
                VStack(spacing: 0) {
                    Text(amountText(water.amount))
                        .font(.title2)
                        .fontWeight(.bold)
                        .fontDesign(.rounded)
                        .monospacedDigit()
                        .minimumScaleFactor(0.5)
                    Text("of \(amountText(water.target)) \(water.unit)")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                        .minimumScaleFactor(0.7)
                }
                .lineLimit(1)
                .padding(Spacing.m)
            }
            .frame(maxWidth: .infinity)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(water.name)
        .accessibilityValue("\(amountText(water.amount)) of \(amountText(water.target)) \(water.unit)")
    }

    private func amountText(_ value: Double) -> String {
        value.formatted(.number.precision(.fractionLength(0...1)))
    }
}

extension TodayWater {
    static let sample = TodayWater(
        name: "Water", symbol: "drop.fill", colorToken: "cyan",
        amount: 40, target: 64, unit: "oz", drinks: 5)
}

#Preview(as: .systemSmall) {
    WaterWidget()
} timeline: {
    WaterEntry(date: .now, water: .sample)
    WaterEntry(date: .now, water: TodayWater(
        name: "Water", symbol: "drop.fill", colorToken: "blue",
        amount: 2250, target: 2000, unit: "mL", drinks: 9))
    WaterEntry(date: .now, water: nil)
}
