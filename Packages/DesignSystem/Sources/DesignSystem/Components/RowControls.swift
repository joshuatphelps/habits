import SwiftUI

/// The one-tap target for check habits. Only this button responds to taps,
/// not the whole row. Borderless style keeps it independent inside a List row.
/// Pass no action for habits that complete themselves (activity rings): the
/// check mark then shows status only and can't be tapped.
public struct CompletionButton: View {
    private let isComplete: Bool
    private let tint: Color
    private let label: String
    private let action: (() -> Void)?

    public init(isComplete: Bool, tint: Color, accessibilityLabel: String, action: (() -> Void)? = nil) {
        self.isComplete = isComplete
        self.tint = tint
        self.label = accessibilityLabel
        self.action = action
    }

    public var body: some View {
        Button { action?() } label: {
            Image(systemName: isComplete ? "checkmark.circle.fill" : "circle")
                .font(.title2)
                .foregroundStyle(isComplete ? tint : Color.secondary)
                .contentTransition(.symbolEffect(.replace))
                .frame(minWidth: Metrics.minTapTarget, minHeight: Metrics.minTapTarget)
                .contentShape(.rect)
        }
        .buttonStyle(.borderless)
        .allowsHitTesting(action != nil)
        .sensoryFeedback(trigger: isComplete) { _, done in
            guard action != nil else { return nil }
            return done ? .success : .impact(weight: .light)
        }
        .accessibilityRemoveTraits(action == nil ? .isButton : [])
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

#Preview {
    @Previewable @State var done = false
    @Previewable @State var amount = 0.25
    HStack {
        CompletionButton(isComplete: done, tint: .orange, accessibilityLabel: "Read") { done.toggle() }
        CounterButton(progress: amount, tint: .cyan, accessibilityLabel: "Add water") { amount += 0.125 }
        CompletionButton(isComplete: true, tint: .red, accessibilityLabel: "Activity rings")
    }
}
