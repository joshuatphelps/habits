import HabitStore
import SwiftUI

/// Holds the latest undoable change and hides it after a few seconds.
@MainActor
@Observable
final class UndoCenter {
    private(set) var current: UndoToken?
    @ObservationIgnored private var dismissTask: Task<Void, Never>?

    func show(_ token: UndoToken) {
        current = token
        AccessibilityNotification.Announcement(token.message).post()
        dismissTask?.cancel()
        dismissTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(4))
            guard !Task.isCancelled else { return }
            self?.current = nil
        }
    }

    func undo() {
        current?.perform()
        dismiss()
    }

    func dismiss() {
        dismissTask?.cancel()
        current = nil
    }
}
