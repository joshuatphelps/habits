import SwiftUI

/// A compact flame and count shown beside a habit's title while a streak runs.
public struct StreakBadge: View {
    public enum Unit: Sendable { case days, weeks }

    private let count: Int
    private let unit: Unit

    public init(count: Int, unit: Unit = .days) {
        self.count = count
        self.unit = unit
    }

    private var countText: String { unit == .weeks ? "\(count)w" : "\(count)" }

    private var accessibilityText: String {
        let noun = unit == .weeks ? (count == 1 ? "week" : "weeks") : (count == 1 ? "day" : "days")
        return "\(count) \(noun) streak"
    }

    public var body: some View {
        HStack(spacing: Spacing.xxs) {
            Image(systemName: "flame.fill")
                .imageScale(.small)
            Text(countText)
                .monospacedDigit()
        }
        .font(.dsRowSubtitle.weight(.semibold))
        .foregroundStyle(.orange)
        .fixedSize()
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }
}

#Preview {
    VStack(alignment: .leading) {
        StreakBadge(count: 5)
        StreakBadge(count: 3, unit: .weeks)
        StreakBadge(count: 128)
    }
}
