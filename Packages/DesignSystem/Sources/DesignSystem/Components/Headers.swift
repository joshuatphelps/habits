import SwiftUI

/// A list section header that collapses its group.
public struct GroupHeader: View {
    private let title: String
    private let symbol: String
    private let tint: Color
    private let summary: String?
    private let isCollapsed: Bool
    private let onToggle: () -> Void

    public init(
        title: String, symbol: String, tint: Color, summary: String? = nil,
        isCollapsed: Bool, onToggle: @escaping () -> Void
    ) {
        self.title = title
        self.symbol = symbol
        self.tint = tint
        self.summary = summary
        self.isCollapsed = isCollapsed
        self.onToggle = onToggle
    }

    public var body: some View {
        Button(action: onToggle) {
            HStack(spacing: Spacing.s) {
                Image(systemName: symbol)
                    .foregroundStyle(tint)
                Text(title)
                    .font(.dsSectionTitle)
                    .foregroundStyle(.primary)
                if let summary {
                    Text(summary)
                        .font(.dsRowSubtitle)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
                Spacer()
                Image(systemName: "chevron.down")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
                    .rotationEffect(.degrees(isCollapsed ? -90 : 0))
            }
            .textCase(nil)
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(title)
        .accessibilityValue([summary, isCollapsed ? "Collapsed" : "Expanded"].compactMap { $0 }.joined(separator: ", "))
        .accessibilityHint(isCollapsed ? "Shows this group's habits" : "Hides this group's habits")
    }
}

/// The daily score at the top of Today.
public struct ScoreHeader: View {
    private let score: Int?
    private let caption: String

    public init(score: Int?, caption: String) {
        self.score = score
        self.caption = caption
    }

    public var body: some View {
        HStack(spacing: Spacing.l) {
            ZStack {
                ProgressRing(progress: Double(score ?? 0) / 100, tint: .accentColor, lineWidth: 8)
                Text(score.map(String.init) ?? "—")
                    .font(.title2.weight(.bold).monospacedDigit())
                    .contentTransition(.numericText())
            }
            .frame(width: 72, height: 72)

            VStack(alignment: .leading, spacing: Spacing.xs) {
                Text("Today's score")
                    .font(.headline)
                Text(caption)
                    .font(.dsRowSubtitle)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.vertical, Spacing.s)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Today's score")
        .accessibilityValue(score.map { "\($0) out of 100, \(caption)" } ?? caption)
    }
}

/// A labelled number for detail and stats screens.
public struct StatTile: View {
    private let value: String
    private let label: String
    private let tint: Color

    public init(value: String, label: String, tint: Color = .primary) {
        self.value = value
        self.label = label
        self.tint = tint
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: Spacing.xs) {
            Text(value)
                .font(.dsStatValue)
                .foregroundStyle(tint)
            Text(label)
                .font(.dsStatLabel)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(Spacing.m)
        .background(.fill.tertiary, in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

#Preview {
    VStack(spacing: Spacing.l) {
        ScoreHeader(score: 75, caption: "3 of 4 done")
        GroupHeader(title: "Morning", symbol: "sunrise.fill", tint: .orange, summary: "2/3", isCollapsed: false) {}
        HStack {
            StatTile(value: "12", label: "Current streak", tint: .orange)
            StatTile(value: "30", label: "Best streak")
        }
    }
    .padding()
}
