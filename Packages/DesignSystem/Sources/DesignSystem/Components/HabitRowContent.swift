import SwiftUI

/// Layout for one habit row: icon, title, optional subtitle, and a trailing control.
public struct HabitRowContent<Leading: View, Trailing: View>: View {
    private let leading: Leading
    private let title: String
    private let subtitle: String?
    private let streak: StreakBadge?
    private let tint: Color
    private let isDimmed: Bool
    private let trailing: Trailing

    /// A row with a custom leading view in place of the icon.
    public init(
        title: String,
        subtitle: String? = nil,
        streak: StreakBadge? = nil,
        tint: Color,
        isDimmed: Bool = false,
        @ViewBuilder leading: () -> Leading,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.leading = leading()
        self.title = title
        self.subtitle = subtitle
        self.streak = streak
        self.tint = tint
        self.isDimmed = isDimmed
        self.trailing = trailing()
    }

    public var body: some View {
        HStack(spacing: Spacing.m) {
            leading
            VStack(alignment: .leading, spacing: Spacing.xxs) {
                HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                    Text(title)
                        .font(.dsRowTitle)
                        .foregroundStyle(.primary)
                    if let streak { streak }
                }
                if let subtitle {
                    Text(subtitle)
                        .font(.dsRowSubtitle)
                        .foregroundStyle(.secondary)
                }
            }
            .opacity(isDimmed ? 0.55 : 1)
            .accessibilityElement(children: .combine)
            Spacer(minLength: Spacing.s)
            trailing
        }
        .padding(.vertical, Spacing.xxs)
    }
}

extension HabitRowContent where Leading == HabitIcon {
    public init(
        symbol: String,
        title: String,
        subtitle: String? = nil,
        streak: StreakBadge? = nil,
        tint: Color,
        isDimmed: Bool = false,
        @ViewBuilder trailing: () -> Trailing
    ) {
        self.init(title: title, subtitle: subtitle, streak: streak, tint: tint, isDimmed: isDimmed) {
            HabitIcon(symbol: symbol, tint: tint)
        } trailing: {
            trailing()
        }
    }
}

#Preview {
    List {
        HabitRowContent(symbol: "book.fill", title: "Read 20 minutes", streak: StreakBadge(count: 5), tint: .orange) {
            CompletionButton(isComplete: true, tint: .orange, accessibilityLabel: "Read") {}
        }
        HabitRowContent(symbol: "drop.fill", title: "Water", subtitle: "24 of 64 oz", tint: .cyan) {
            CounterButton(progress: 0.375, tint: .cyan, accessibilityLabel: "Add 8 oz") {}
        }
        HabitRowContent(symbol: "dumbbell.fill", title: "Lift", subtitle: "Not today", tint: .green, isDimmed: true) {
            CompletionButton(isComplete: false, tint: .green, accessibilityLabel: "Lift") {}
        }
    }
}
