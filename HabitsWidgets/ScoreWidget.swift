import DesignSystem
import HabitStore
import SwiftData
import SwiftUI
import WidgetKit

/// Today's score inside a progress ring: a Lock Screen circle, or a Home
/// Screen tile with how many habits are done.
struct ScoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ScoreWidget", provider: ScoreProvider()) { entry in
            ScoreWidgetView(entry: entry)
        }
        .configurationDisplayName("Today's Score")
        .description("Your daily score as a ring.")
        .supportedFamilies([.accessoryCircular, .systemSmall, .systemMedium])
    }
}

struct ScoreEntry: TimelineEntry {
    var date: Date
    /// 0...100, or nil when nothing counts today.
    var score: Int?
    var completed = 0
    var counted = 0
    var streaksKept = 0
    var streaksAtStake = 0
}

struct ScoreProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScoreEntry {
        ScoreEntry(date: .now, score: 75, completed: 3, counted: 4, streaksKept: 2, streaksAtStake: 2)
    }

    func getSnapshot(in context: Context, completion: @escaping (ScoreEntry) -> Void) {
        completion(context.isPreview ? placeholder(in: context) : Self.currentEntry())
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<ScoreEntry>) -> Void) {
        // The app reloads widgets on every change. Refresh again when the
        // next day starts, so the ring resets for the new day.
        completion(Timeline(entries: [Self.currentEntry()], policy: .after(TodayScore.nextDayStart())))
    }

    /// Reads the shared store on the calling thread with its own context.
    private static func currentEntry() -> ScoreEntry {
        guard let container = try? HabitStoreContainer.make(),
              let score = TodayScore.load(from: ModelContext(container)).score
        else { return ScoreEntry(date: .now, score: nil) }
        return ScoreEntry(
            date: .now, score: score.value,
            completed: score.completedHabits, counted: score.countedHabits,
            streaksKept: score.streaksKept, streaksAtStake: score.streaksAtStake)
    }
}

struct ScoreWidgetView: View {
    var entry: ScoreEntry
    @Environment(\.widgetFamily) private var family

    var body: some View {
        content
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Today's score")
            .accessibilityValue(accessibilityValue)
    }

    @ViewBuilder
    private var content: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                ScoreRing(score: entry.score, tint: .primary, lineWidth: 5, textStyle: .title3)
                    .padding(3)
            }
            .containerBackground(.clear, for: .widget)
        case .systemMedium:
            HStack(spacing: Spacing.l) {
                ScoreRing(score: entry.score, tint: .accentColor, lineWidth: 12, textStyle: .largeTitle)
                VStack(alignment: .leading, spacing: Spacing.s) {
                    Text("Today's score")
                        .font(.headline)
                    Group {
                        if entry.counted > 0 {
                            Label("\(entry.completed) of \(entry.counted) done", systemImage: "checkmark.circle.fill")
                        }
                        if entry.streaksAtStake > 0 {
                            Label("\(entry.streaksKept) of \(entry.streaksAtStake) streaks kept", systemImage: "flame.fill")
                        }
                        if entry.score == nil {
                            Text("Nothing due yet")
                        }
                    }
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .containerBackground(.fill.tertiary, for: .widget)
        default:
            VStack(spacing: Spacing.s) {
                ScoreRing(score: entry.score, tint: .accentColor, lineWidth: 10, textStyle: .title)
                Text(entry.counted > 0 ? "\(entry.completed) of \(entry.counted) done" : "Today")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.secondary)
            }
            .containerBackground(.fill.tertiary, for: .widget)
        }
    }

    private var accessibilityValue: String {
        guard let score = entry.score else { return "No score yet" }
        var value = "\(score) out of 100"
        if entry.counted > 0 { value += ", \(entry.completed) of \(entry.counted) done" }
        return value
    }
}

/// The score number inside a ring, sized to fill its space.
struct ScoreRing: View {
    var score: Int?
    var tint: Color
    var lineWidth: CGFloat
    var textStyle: Font.TextStyle

    var body: some View {
        ZStack {
            ProgressRing(progress: Double(score ?? 0) / 100, tint: tint, lineWidth: lineWidth)
                .widgetAccentable()
            Text(score.map(String.init) ?? "—")
                .font(.system(textStyle))
                .fontWeight(.bold)
                .fontDesign(.rounded)
                .monospacedDigit()
                .minimumScaleFactor(0.5)
                .padding(lineWidth)
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

#Preview("Lock Screen", as: .accessoryCircular) {
    ScoreWidget()
} timeline: {
    ScoreEntry(date: .now, score: 62)
    ScoreEntry(date: .now, score: nil)
}

#Preview("Small", as: .systemSmall) {
    ScoreWidget()
} timeline: {
    ScoreEntry(date: .now, score: 62, completed: 3, counted: 5)
    ScoreEntry(date: .now, score: 100, completed: 5, counted: 5)
}

#Preview("Medium", as: .systemMedium) {
    ScoreWidget()
} timeline: {
    ScoreEntry(date: .now, score: 62, completed: 3, counted: 5, streaksKept: 2, streaksAtStake: 3)
    ScoreEntry(date: .now, score: nil)
}
