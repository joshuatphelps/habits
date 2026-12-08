import SwiftUI

/// A circular progress track, used for counters, activity rings and the daily score.
public struct ProgressRing: View {
    private let progress: Double
    private let tint: Color
    private let lineWidth: CGFloat
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(progress: Double, tint: Color, lineWidth: CGFloat = 4) {
        self.progress = progress
        self.tint = tint
        self.lineWidth = lineWidth
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(tint.opacity(0.2), lineWidth: lineWidth)
            Circle()
                .trim(from: 0, to: min(max(progress, 0), 1))
                .stroke(tint, style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
                .rotationEffect(.degrees(-90))
        }
        .padding(lineWidth / 2)
        .animation(reduceMotion ? nil : .snappy, value: progress)
    }
}

#Preview {
    HStack(spacing: Spacing.l) {
        ProgressRing(progress: 0.25, tint: .cyan).frame(width: 30, height: 30)
        ProgressRing(progress: 0.75, tint: .red, lineWidth: 6).frame(width: 44, height: 44)
        ProgressRing(progress: 1, tint: .green, lineWidth: 10).frame(width: 80, height: 80)
    }
}
