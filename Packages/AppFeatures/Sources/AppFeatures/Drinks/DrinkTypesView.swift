import DesignSystem
import HabitCore
import HabitStore
import SwiftData
import SwiftUI

/// The drinks offered when logging. The first one is what "+" logs.
struct DrinkTypesView: View {
    @Environment(\.modelContext) private var context
    @Query(sort: \DrinkType.sortOrder) private var drinks: [DrinkType]
    @State private var editing: DrinkSheet?

    var body: some View {
        List {
            Section {
                ForEach(drinks) { drink in
                    Button {
                        editing = .edit(drink)
                    } label: {
                        HStack(spacing: Spacing.m) {
                            HabitIcon(symbol: drink.symbol, tint: .cyan)
                            VStack(alignment: .leading, spacing: Spacing.xxs) {
                                Text(drink.name).foregroundStyle(.primary)
                                Text(summary(drink))
                                    .font(.dsRowSubtitle)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                }
                .onMove(perform: move)
                .onDelete(perform: delete)
            } footer: {
                Text("The first drink is what + logs. Drag to reorder. Hydration is how much of a drink counts toward your water goal.")
            }
        }
        .navigationTitle("Drinks")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Button("Add Drink", systemImage: "plus") { editing = .new }
            }
            #if os(iOS)
            // Mac lists reorder by dragging and delete with the Delete key, no edit mode needed.
            ToolbarItem(placement: .topBarTrailing) {
                EditButton()
            }
            #endif
        }
        .sheet(item: $editing) { sheet in
            Group {
                switch sheet {
                case .new: DrinkTypeEditor(drink: nil, nextSortOrder: (drinks.last?.sortOrder ?? -1) + 1)
                case .edit(let drink): DrinkTypeEditor(drink: drink, nextSortOrder: drink.sortOrder)
                }
            }
            .macSheetFrame()
        }
    }

    private func summary(_ drink: DrinkType) -> String {
        var parts = ["\(Int(drink.hydrationPercent))% hydration"]
        if drink.caffeinePerServing > 0 {
            parts.append("\(Int(drink.caffeinePerServing)) mg caffeine per \(drink.servingAmount.amountText) \(drink.servingUnit.rawValue)")
        }
        return parts.joined(separator: " · ")
    }

    private func move(from source: IndexSet, to destination: Int) {
        var reordered = drinks
        reordered.move(fromOffsets: source, toOffset: destination)
        for (index, drink) in reordered.enumerated() { drink.sortOrder = index }
        HabitActions(context: context).commit()
    }

    private func delete(at offsets: IndexSet) {
        // Past entries keep their amounts; they just lose the drink label.
        for index in offsets { context.delete(drinks[index]) }
        HabitActions(context: context).commit()
    }
}

enum DrinkSheet: Identifiable {
    case new
    case edit(DrinkType)

    var id: String {
        switch self {
        case .new: return "new"
        case .edit(let drink): return drink.id.uuidString
        }
    }
}

struct DrinkTypeEditor: View {
    let drink: DrinkType?
    let nextSortOrder: Int

    @Environment(\.modelContext) private var context
    @Environment(\.dismiss) private var dismiss
    @State private var name: String
    @State private var symbol: String
    @State private var hydration: Double
    @State private var servingAmount: Double?
    @State private var servingUnit: VolumeUnit
    @State private var caffeine: Double?

    init(drink: DrinkType?, nextSortOrder: Int) {
        self.drink = drink
        self.nextSortOrder = nextSortOrder
        let defaults = VolumeDefaults.current
        _name = State(initialValue: drink?.name ?? "")
        _symbol = State(initialValue: drink?.symbol ?? "drop.fill")
        _hydration = State(initialValue: drink?.hydrationPercent ?? 100)
        _servingAmount = State(initialValue: drink?.servingAmount ?? defaults.quickAdd)
        _servingUnit = State(initialValue: drink?.servingUnit ?? defaults.unit)
        _caffeine = State(initialValue: drink?.caffeinePerServing ?? 0)
    }

    private var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var isValid: Bool { !trimmedName.isEmpty && (servingAmount ?? 0) > 0 }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name, e.g. Iced Coffee", text: $name)
                        .font(.headline)
                }
                Section("Icon") {
                    SymbolGrid(symbols: HabitSymbols.drinks, selection: $symbol, tint: .cyan)
                }
                Section {
                    VStack(alignment: .leading) {
                        LabeledContent("Hydration", value: "\(Int(hydration))%")
                        Slider(value: $hydration, in: 0...100, step: 5) {
                            Text("Hydration")
                        }
                    }
                } footer: {
                    Text("How much of this drink counts toward your water goal. Water is 100%; coffee is about 90%.")
                }
                Section {
                    LabeledContent("Serving") {
                        HStack {
                            TextField("Amount", value: $servingAmount, format: .number)
                                .decimalKeyboard()
                                .multilineTextAlignment(.trailing)
                            Picker("Unit", selection: $servingUnit) {
                                ForEach(VolumeUnit.allCases) { unit in
                                    Text(unit.rawValue).tag(unit)
                                }
                            }
                            .labelsHidden()
                            .fixedSize()
                        }
                    }
                    LabeledContent("Caffeine (mg)") {
                        TextField("0", value: $caffeine, format: .number)
                            .numberKeyboard()
                            .multilineTextAlignment(.trailing)
                    }
                } header: {
                    Text("Caffeine")
                } footer: {
                    Text("Caffeine per serving. It's saved to Apple Health when the drink is logged.")
                }
            }
            .navigationTitle(drink == nil ? "New Drink" : "Edit Drink")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save", action: save).disabled(!isValid)
                }
            }
        }
    }

    private func save() {
        let target: DrinkType
        if let drink {
            target = drink
        } else {
            target = DrinkType(name: trimmedName, symbol: symbol, hydrationPercent: hydration,
                               servingAmount: servingAmount ?? 1, sortOrder: nextSortOrder)
            context.insert(target)
        }
        target.name = trimmedName
        target.symbol = symbol
        target.hydrationPercent = hydration
        target.servingAmount = servingAmount ?? 1
        target.servingUnit = servingUnit
        target.caffeinePerServing = max(caffeine ?? 0, 0)
        HabitActions(context: context).commit()
        dismiss()
    }
}
