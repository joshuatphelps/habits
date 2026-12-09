import DesignSystem
import HabitCore
import HabitStore
import HealthService
import SwiftData
import SwiftUI

/// The long-press sheet for counters. For drink habits: pick a drink type,
/// an amount and a time. For other counters: just an amount and a time.
/// Also lists today's entries so they can be deleted.
struct LogAmountView: View {
    let habit: Habit
    let day: DayContext
    let onLogged: (UndoToken) -> Void

    @Environment(\.modelContext) private var context
    @Environment(\.healthStore) private var health
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.dayStartHour) private var dayStartHour = 0
    @Query(sort: \DrinkType.sortOrder) private var drinks: [DrinkType]

    @State private var drink: DrinkType?
    @State private var amount: Double?
    @State private var time = Date.now

    init(habit: Habit, day: DayContext, onLogged: @escaping (UndoToken) -> Void) {
        self.habit = habit
        self.day = day
        self.onLogged = onLogged
        _amount = State(initialValue: habit.quickAddAmount)
    }

    private var actions: HabitActions { HabitActions(context: context, health: health) }
    private var tint: Color { HabitTint(token: habit.colorToken).color }

    var body: some View {
        NavigationStack {
            Form {
                if habit.isHydration {
                    drinkSection
                }
                amountSection
                Section {
                    DatePicker("Time", selection: $time, in: timeRange, displayedComponents: .hourAndMinute)
                }
                todaySection
            }
            .navigationTitle(habit.isHydration ? "Log a Drink" : "Log \(habit.name)")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Log", action: log)
                        .disabled((amount ?? 0) <= 0)
                }
            }
            .onAppear {
                if drink == nil { drink = drinks.first }
            }
        }
    }

    // MARK: Sections

    private var drinkSection: some View {
        Section {
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 76), spacing: Spacing.s)], spacing: Spacing.s) {
                ForEach(drinks) { option in
                    DrinkChip(drink: option, isSelected: option == drink, tint: tint) {
                        drink = option
                    }
                }
            }
            .padding(.vertical, Spacing.xs)
            NavigationLink("Edit Drinks") { DrinkTypesView() }
        } header: {
            Text("Drink")
        }
    }

    private var amountSection: some View {
        Section {
            HStack(alignment: .firstTextBaseline) {
                TextField("Amount", value: $amount, format: .number)
                    .keyboardType(.decimalPad)
                    .font(.largeTitle.weight(.semibold).monospacedDigit())
                Text(habit.unit)
                    .font(.title2)
                    .foregroundStyle(.secondary)
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: Spacing.s) {
                    ForEach(presets, id: \.self) { preset in
                        Button("\(preset.amountText) \(habit.unit)") { amount = preset }
                            .buttonStyle(.bordered)
                            .tint(amount == preset ? tint : .secondary)
                    }
                }
            }
        } header: {
            Text("Amount")
        } footer: {
            if let detail = amountDetail { Text(detail) }
        }
    }

    @ViewBuilder private var todaySection: some View {
        let entries = habit.entries(on: day.today)
        if !entries.isEmpty {
            Section("Today") {
                ForEach(entries) { entry in
                    EntryRow(entry: entry, unit: habit.unit)
                }
                .onDelete { offsets in
                    for index in offsets { actions.delete(entries[index]) }
                }
            }
        }
    }

    // MARK: Logic

    private var presets: [Double] {
        switch habit.volumeUnit {
        case .fluidOunces: return [4, 8, 12, 16, 20, 24]
        case .milliliters: return [100, 250, 330, 500, 750, 1000]
        case .liters: return [0.25, 0.5, 0.75, 1, 1.5]
        case nil: return [1, 5, 10, 20, 50].map { $0 * max(habit.quickAddAmount, 1) }
        }
    }

    /// "Counts as 10.8 oz · 95 mg caffeine · Saved to Apple Health"
    private var amountDetail: String? {
        guard habit.isHydration, let amount, amount > 0, let unit = habit.volumeUnit else { return nil }
        var parts: [String] = []
        if let drink {
            let counted = DrinkMath.hydratingAmount(amount: amount, hydrationPercent: drink.hydrationPercent)
            if drink.hydrationPercent < 100 {
                parts.append("Counts as \(counted.amountText) \(unit.rawValue) toward your goal")
            }
            let caffeine = drink.caffeine(in: amount, unit: unit)
            if caffeine > 0 { parts.append("\(Int(caffeine.rounded())) mg caffeine") }
        }
        if habit.writesToHealth { parts.append("Saved to Apple Health") }
        return parts.isEmpty ? nil : parts.joined(separator: " · ")
    }

    /// From the start of the current habit day until now.
    private var timeRange: ClosedRange<Date> {
        let now = Date.now
        let start = Calendar.current.date(from: DateComponents(
            year: day.today.year, month: day.today.month, day: day.today.day, hour: dayStartHour)) ?? now
        return min(start, now)...now
    }

    private func log() {
        guard let amount, amount > 0 else { return }
        let token = actions.add(
            amount, to: habit, on: day.today,
            drink: habit.isHydration ? drink : nil,
            at: time)
        onLogged(token)
        dismiss()
    }
}

struct DrinkChip: View {
    let drink: DrinkType
    let isSelected: Bool
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: Spacing.xs) {
                Image(systemName: drink.symbol)
                    .font(.title3)
                Text(drink.name)
                    .font(.caption)
                    .lineLimit(2)
                    .multilineTextAlignment(.center)
            }
            .foregroundStyle(isSelected ? Color.white : tint)
            .frame(maxWidth: .infinity, minHeight: 64)
            .padding(.horizontal, Spacing.xs)
            .background(
                isSelected ? tint : tint.opacity(0.12),
                in: RoundedRectangle(cornerRadius: Radius.medium, style: .continuous))
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(drink.name)
        .accessibilityAddTraits(isSelected ? .isSelected : [])
    }
}

struct EntryRow: View {
    let entry: HabitEntry
    let unit: String

    var body: some View {
        LabeledContent {
            Text(entry.createdAt, style: .time)
        } label: {
            HStack(spacing: Spacing.s) {
                if let drink = entry.drinkType {
                    Image(systemName: drink.symbol)
                        .foregroundStyle(.secondary)
                        .accessibilityHidden(true)
                }
                Text(label)
                if !entry.healthSampleIDs.isEmpty {
                    Image(systemName: "heart.fill")
                        .font(.caption2)
                        .foregroundStyle(.pink)
                        .accessibilityLabel("Saved to Apple Health")
                }
            }
        }
    }

    private var label: String {
        let amount = "\((entry.rawAmount ?? entry.value).amountText) \(unit)"
        guard let drink = entry.drinkType else { return amount }
        return "\(amount) \(drink.name.lowercased())"
    }
}
