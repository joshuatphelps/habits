import SwiftUI

/// A floating Liquid Glass capsule that offers to undo the last change.
public struct UndoToast: View {
    private let message: String
    private let onUndo: () -> Void

    public init(message: String, onUndo: @escaping () -> Void) {
        self.message = message
        self.onUndo = onUndo
    }

    public var body: some View {
        HStack(spacing: Spacing.m) {
            Text(message)
                .font(.subheadline)
                .lineLimit(1)
            Button("Undo", action: onUndo)
                .font(.subheadline.weight(.semibold))
        }
        .padding(.horizontal, Spacing.l)
        .padding(.vertical, Spacing.m)
        .glassEffect(.regular.interactive(), in: .capsule)
        .padding(.bottom, Spacing.s)
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: "Undo", onUndo)
    }
}

#Preview {
    ZStack(alignment: .bottom) {
        Color.blue.opacity(0.2).ignoresSafeArea()
        UndoToast(message: "Completed Read") {}
    }
}
