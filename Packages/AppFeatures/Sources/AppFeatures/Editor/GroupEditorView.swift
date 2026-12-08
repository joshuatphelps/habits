import DesignSystem
import HabitStore
import SwiftData
import SwiftUI

struct GroupEditorView: View {
    let group: HabitGroup?

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var symbol: String
    @State private var tint: HabitTint

    init(group: HabitGroup?) {
        self.group = group
        _name = State(initialValue: group?.name ?? "")
        _symbol = State(initialValue: group?.symbol ?? "folder")
        _tint = State(initialValue: HabitTint(token: group?.colorToken ?? "blue"))
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Morning", text: $name)
                        .font(.headline)
                }
                Section("Icon") {
                    SymbolGrid(symbols: HabitSymbols.groups, selection: $symbol, tint: tint.color)
                    TintGrid(selection: $tint)
                }
            }
            .navigationTitle(group == nil ? "New Group" : "Edit Group")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save)
                        .disabled(trimmedName.isEmpty)
                }
            }
        }
    }

    private func save() {
        let actions = HabitActions(context: context)
        let target: HabitGroup
        if let group {
            target = group
        } else {
            target = HabitGroup(name: trimmedName, sortOrder: actions.nextGroupSortOrder())
            context.insert(target)
        }
        target.name = trimmedName
        target.symbol = symbol
        target.colorToken = tint.rawValue
        actions.commit()
        dismiss()
    }
}
