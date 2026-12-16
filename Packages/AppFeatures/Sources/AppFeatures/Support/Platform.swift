import SwiftUI

// Small wrappers over the few SwiftUI APIs that exist on iOS only, so the same
// screens build for the Mac app. On iOS each one does exactly what the view
// did before; on macOS it does nothing or uses the closest Mac equivalent.

#if os(macOS)
/// macOS has no `EditMode`. Mac lists reorder by dragging without one, so the
/// Mac copy only tracks whether Today shows its flat edit list.
enum EditMode {
    case inactive
    case active

    var isEditing: Bool { self == .active }
}
#endif

extension View {
    /// A small, centered title on iOS. Mac sheets and windows have no large titles.
    func inlineNavigationTitle() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
        #else
        self
        #endif
    }

    /// Hides the bar's own title on iOS, for a screen that puts its title in the
    /// toolbar. The navigation title still names the screen for back buttons.
    /// Mac windows keep theirs, which names the window.
    func titleInToolbar() -> some View {
        #if os(iOS)
        navigationBarTitleDisplayMode(.inline)
            .toolbar(removing: .title)
        #else
        self
        #endif
    }

    /// The decimal number pad on iOS. Macs type numbers on the keyboard.
    func decimalKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.decimalPad)
        #else
        self
        #endif
    }

    /// The whole-number pad on iOS.
    func numberKeyboard() -> some View {
        #if os(iOS)
        keyboardType(.numberPad)
        #else
        self
        #endif
    }

    /// The grouped list style on iOS, the inset list style on macOS.
    func groupedList() -> some View {
        #if os(iOS)
        listStyle(.insetGrouped)
        #else
        listStyle(.inset)
        #endif
    }

    /// Hands the list Today's edit mode on iOS. Not needed on macOS.
    func listEditMode(_ mode: Binding<EditMode>) -> some View {
        #if os(iOS)
        environment(\.editMode, mode)
        #else
        self
        #endif
    }

    /// On macOS, gives a sheet a usable size (Mac sheets otherwise shrink to the
    /// content's smallest size) and the grouped, iOS-like form layout.
    /// iOS sheets fill the screen, so this does nothing there.
    func macSheetFrame(width: CGFloat = 460, height: CGFloat = 560) -> some View {
        #if os(macOS)
        formStyle(.grouped)
            .frame(minWidth: width, idealWidth: width, minHeight: height, idealHeight: height)
        #else
        self
        #endif
    }
}

extension ToolbarItemPlacement {
    /// The top bar's leading side on iOS, the toolbar's navigation area on macOS.
    static var leadingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarLeading
        #else
        .navigation
        #endif
    }

    /// The top bar's trailing side on iOS, the toolbar's main area on macOS.
    static var trailingBar: ToolbarItemPlacement {
        #if os(iOS)
        .topBarTrailing
        #else
        .primaryAction
        #endif
    }
}

extension Color {
    /// The fill behind small controls (iOS `secondarySystemFill`).
    static var secondaryFill: Color {
        #if os(iOS)
        Color(uiColor: .secondarySystemFill)
        #else
        Color.secondary.opacity(0.16)
        #endif
    }
}
