import DesignSystem
import HabitCore
import HabitStore
import HealthService
import SwiftData
import SwiftUI

/// What "+" opens on a drink habit: pick a drink, type an amount on the
/// number pad, log. Leaving the amount blank logs the drink's usual serving.
/// (The long-press "Log a Drink…" sheet adds a time picker and today's entries.)
struct QuickDrinkView: View {
    let habit: Habit
    let day: DayContext
    let onLogged: (UndoToken) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.healthStore) private var health
    @Environment(\.dismiss) private var dismiss
    @AppStorage("lastDrinkID") private var lastDrinkID = ""
    @Query(sort: \DrinkType.sortOrder) private var drinks: [DrinkType]

    @State private var drink: DrinkType?
    /// What's been typed, always with "." as the decimal point. Empty means "use the serving".
    @State private var entry = ""

    private var actions: HabitActions { HabitActions(context: context, health: health) }
    private var tint: Color { HabitTint(token: habit.colorToken).color }
    private var unit: VolumeUnit? { habit.volumeUnit }

    var body: some View {
        NavigationStack {
            VStack(spacing: Spacing.m) {
                drinkPicker
                amountDisplay
                Spacer(minLength: 0)
                NumberPad(entry: $entry, allowsDecimal: unit != .milliliters, tint: tint)
                logButton
            }
            .padding(.horizontal)
            .padding(.bottom, Spacing.s)
            .navigationTitle("Log a Drink")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    NavigationLink { DrinkTypesView() } label: {
                        Label("Edit Drinks", systemImage: "slider.horizontal.3")
                    }
                }
            }
            .onAppear {
                if drink == nil {
                    drink = drinks.first { $0.id.uuidString == lastDrinkID } ?? drinks.first
                }
            }
        }
    }

    // MARK: Pieces

    private var drinkPicker: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.s) {
                    ForEach(drinks) { option in
                        DrinkChip(drink: option, isSelected: option == drink, tint: tint) {
                            drink = option
                        }
                        .frame(width: 84)
                        .id(option.id)
                    }
                }
                .padding(.vertical, Spacing.xs)
            }
            .scrollClipDisabled()
            .onAppear {
                if let id = drink?.id { proxy.scrollTo(id, anchor: .center) }
            }
        }
        .sensoryFeedback(.selection, trigger: drink)
    }

    private var amountDisplay: some View {
        VStack(spacing: Spacing.xs) {
            HStack(alignment: .firstTextBaseline, spacing: Spacing.s) {
                Text(entry.isEmpty ? servingAmount.amountText(maxFraction: 2) : displayEntry)
                    .font(.system(size: 56, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(entry.isEmpty ? .tertiary : .primary)
                    .contentTransition(.numericText())
                    .lineLimit(1)
                    .minimumScaleFactor(0.5)
                Text(habit.unit)
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            .animation(.snappy(duration: 0.15), value: entry)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Amount")
            .accessibilityValue("\(amount.amountText(maxFraction: 2)) \(habit.unit)")

            Text(detail ?? " ")
                .font(.footnote)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
    }

    private var logButton: some View {
        Button(action: log) {
            Text(logTitle)
                .font(.headline)
                .frame(maxWidth: .infinity, minHeight: 34)
        }
        .buttonStyle(.borderedProminent)
        .tint(tint)
        .controlSize(.large)
        .disabled(amount <= 0)
        .accessibilityIdentifier("quickDrink.log")
    }

    // MARK: Logic

    /// The selected drink's usual serving, in the habit's unit.
    private var servingAmount: Double {
        guard let drink, let unit else { return habit.quickAddAmount }
        let drinkUnit = VolumeUnit(rawValue: drink.servingUnitRaw) ?? unit
        return unit.tidy(drinkUnit.convert(drink.servingAmount, to: unit))
    }

    private var amount: Double {
        entry.isEmpty ? servingAmount : (Double(entry) ?? 0)
    }

    private var displayEntry: String {
        entry.replacingOccurrences(of: ".", with: Locale.current.decimalSeparator ?? ".")
    }

    private var logTitle: String {
        let name = drink.map { " \($0.name)" } ?? ""
        return "Log \(amount.amountText(maxFraction: 2)) \(habit.unit)\(name)"
    }

    /// "Counts as 10.8 oz · 95 mg caffeine"
    private var detail: String? {
        guard let drink, let unit, amount > 0 else { return nil }
        var parts: [String] = []
        if drink.hydrationPercent < 100 {
            let counted = DrinkMath.hydratingAmount(amount: amount, hydrationPercent: drink.hydrationPercent)
            parts.append("Counts as \(counted.amountText) \(unit.rawValue)")
        }
        let caffeine = drink.caffeine(in: amount, unit: unit)
        if caffeine > 0 { parts.append("\(Int(caffeine.rounded())) mg caffeine") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    private func log() {
        guard amount > 0 else { return }
        if let drink { lastDrinkID = drink.id.uuidString }
        onLogged(actions.add(amount, to: habit, on: day.today, drink: drink))
        dismiss()
    }
}

/// A phone-style keypad that edits a decimal string.
struct NumberPad: View {
    @Binding var entry: String
    let allowsDecimal: Bool
    let tint: Color

    private let maxIntegerDigits = 4
    private let maxFractionDigits = 2
    private let columns = Array(repeating: GridItem(.flexible(), spacing: Spacing.s), count: 3)

    private enum Key: Hashable {
        case digit(Int), decimal, delete
    }

    private var keys: [Key] {
        (1...9).map(Key.digit) + [.decimal, .digit(0), .delete]
    }

    var body: some View {
        LazyVGrid(columns: columns, spacing: Spacing.s) {
            ForEach(keys, id: \.self) { key in
                keyButton(key)
            }
        }
        .sensoryFeedback(.selection, trigger: entry)
    }

    @ViewBuilder private func keyButton(_ key: Key) -> some View {
        switch key {
        case .digit(let digit):
            padButton(Text("\(digit)"), label: "\(digit)") { append("\(digit)") }
        case .decimal:
            if allowsDecimal {
                padButton(Text(Locale.current.decimalSeparator ?? "."), label: "Decimal point") { append(".") }
            } else {
                Color.clear.frame(height: 56)
            }
        case .delete:
            padButton(Image(systemName: "delete.left"), label: "Delete", isPlain: true) {
                if !entry.isEmpty { entry.removeLast() }
            }
            .simultaneousGesture(LongPressGesture().onEnded { _ in entry = "" })
        }
    }

    private func padButton(
        _ content: some View, label: String, isPlain: Bool = false, action: @escaping () -> Void
    ) -> some View {
        Button(action: action) {
            content
                .font(.system(.title, design: .rounded).weight(.medium))
                .frame(maxWidth: .infinity, minHeight: 56)
                .background(
                    isPlain ? Color.clear : Color.secondaryFill,
                    in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .foregroundStyle(.primary)
        .accessibilityLabel(label)
    }

    private func append(_ character: String) {
        let parts = entry.split(separator: ".", omittingEmptySubsequences: false)
        if character == "." {
            guard !entry.contains(".") else { return }
            entry = entry.isEmpty ? "0." : entry + "."
            return
        }
        if parts.count == 2 {
            guard parts[1].count < maxFractionDigits else { return }
        } else {
            guard entry.count < maxIntegerDigits else { return }
            if entry == "0" { entry = "" }  // no leading zeros
        }
        entry += character
    }
}
