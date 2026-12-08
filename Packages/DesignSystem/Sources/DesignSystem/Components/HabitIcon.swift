import SwiftUI

/// A tinted SF Symbol on a soft rounded square.
public struct HabitIcon: View {
    private let symbol: String
    private let tint: Color
    @ScaledMetric(relativeTo: .body) private var size: CGFloat = Metrics.rowIcon

    public init(symbol: String, tint: Color) {
        self.symbol = symbol
        self.tint = tint
    }

    public var body: some View {
        Image(systemName: symbol)
            .font(.system(size: size * 0.5, weight: .semibold))
            .foregroundStyle(tint)
            .frame(width: size, height: size)
            .background(tint.opacity(0.15), in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
            .accessibilityHidden(true)
    }
}

#Preview {
    HStack {
        HabitIcon(symbol: "drop.fill", tint: .cyan)
        HabitIcon(symbol: "book.fill", tint: .orange)
        HabitIcon(symbol: "figure.run", tint: .green)
    }
}
