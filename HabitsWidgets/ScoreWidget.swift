import DesignSystem
import HabitStore
import SwiftData
import SwiftUI
import WidgetKit

@main
struct HabitsWidgetBundle: WidgetBundle {
    var body: some Widget {
        ScoreWidget()
    }
}

/// A Lock Screen circle: today's score inside a progress ring.
struct ScoreWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "ScoreWidget", provider: ScoreProvider()) { entry in
            ScoreWidgetView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Today's Score")
        .description("Your daily score as a ring.")
        .supportedFamilies([.accessoryCircular])
    }
}

struct ScoreEntry: TimelineEntry {
    var date: Date
    /// 0...100, or nil when nothing counts today.
    var score: Int?
}

struct ScoreProvider: TimelineProvider {
    func placeholder(in context: Context) -> ScoreEntry {
        ScoreEntry(date: .now, score: 75)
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
        guard let container = try? HabitStoreContainer.make() else {
            return ScoreEntry(date: .now, score: nil)
        }
        let today = TodayScore.load(from: ModelContext(container))
        return ScoreEntry(date: .now, score: today.score?.value)
    }
}

struct ScoreWidgetView: View {
    var entry: ScoreEntry

    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            ProgressRing(progress: Double(entry.score ?? 0) / 100, tint: .primary, lineWidth: 5)
                .widgetAccentable()
                .padding(3)
            Text(entry.score.map(String.init) ?? "—")
                .font(.system(.title3, design: .rounded, weight: .bold).monospacedDigit())
                .minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today's score")
        .accessibilityValue(entry.score.map { "\($0) out of 100" } ?? "No score yet")
    }
}

#Preview(as: .accessoryCircular) {
    ScoreWidget()
} timeline: {
    ScoreEntry(date: .now, score: 0)
    ScoreEntry(date: .now, score: 62)
    ScoreEntry(date: .now, score: 100)
    ScoreEntry(date: .now, score: nil)
}
