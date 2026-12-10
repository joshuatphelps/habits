import SwiftUI

/// The one-tap target for check habits. Only this button responds to taps,
/// not the whole row. Borderless style keeps it independent inside a List row.
public struct CompletionButton: View {
    private let isComplete: Bool
    private let tint: Color
    private let label: String
    private let action: () -> Void

    public init(isComplete: Bool, tint: Color, accessibilityLabel: String, action: @escaping () -> Void) {
        self.isComplete = isComplete
        self.tint = tint
        self.label = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        Button(action: action) {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isComplete ? tint : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(trigger: isComplete) { _, done in
            done ? .success : .impact(weight: .light)
        }
        .accessibilityLabel(label)
        .accessibilityValue(isComplete ? "Done" : "Not done")
    }
}

/// The one-tap target for counter habits: a progress ring with a plus.
/// Callers attach a `.contextMenu` for long-press options such as logging a drink.
public struct CounterButton: View {
    private let progress: Double
    private let tint: Color
    private let label: String
    private let action: () -> Void
    @State private var taps = 0

    public init(progress: Double, tint: Color, accessibilityLabel: String, action: @escaping () -> Void) {
        self.progress = progress
        self.tint = tint
        self.label = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        Button {
            taps += 1
            action()
        } label: {
            ZStack {
                ProgressRing(progress: progress, tint: tint, lineWidth: Metrics.rowRingWidth)
                Image(systemName: progress >= 1 ? "checkmark" : "plus")
                    .font(.dsRowControlGlyph)
                    .foregroundStyle(tint)
                    .contentTransition(.symbolEffect(.replace))
            }
            .frame(width: Metrics.rowControl, height: Metrics.rowControl)
            .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
            .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .sensoryFeedback(.increase, trigger: taps)
        .accessibilityLabel(label)
        .accessibilityValue("\(Int((min(progress, 1) * 100).rounded())) percent")
    }
}

/// A read-only ring for habits that complete themselves (activity rings).
public struct RingIndicator: View {
    private let progress: Double?
    private let tint: Color
    private let label: String

    public init(progress: Double?, tint: Color, accessibilityLabel: String) {
        self.progress = progress
        self.tint = tint
        self.label = accessibilityLabel
    }

    public var body: some View {
        ZStack {
            ProgressRing(progress: progress ?? 0, tint: progress == nil ? .secondary : tint, lineWidth: Metrics.rowRingWidth)
            if let progress, progress >= 1 {
                Image(systemName: "checkmark")
                    .font(.dsRowControlGlyph)
                    .foregroundStyle(tint)
            }
        }
        .frame(width: Metrics.rowControl, height: Metrics.rowControl)
        .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
        .accessibilityElement()
        .accessibilityLabel(label)
        .accessibilityValue(progress.map { "\(Int(($0 * 100).rounded())) percent" } ?? "No data")
    }
}

#Preview {
    @Previewable @State var done = false
    @Previewable @State var amount = 0.25
    HStack {
        CompletionButton(isComplete: done, tint: .orange, accessibilityLabel: "Read") { done.toggle() }
        CounterButton(progress: amount, tint: .cyan, accessibilityLabel: "Add water") { amount += 0.125 }
        RingIndicator(progress: 0.6, tint: .red, accessibilityLabel: "Move ring")
        RingIndicator(progress: nil, tint: .green, accessibilityLabel: "Exercise ring")
    }
}
