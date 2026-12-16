import DesignSystem
import HabitCore
import HabitStore
import HealthService
import SwiftData
import SwiftUI

/// Edits are made on a draft and applied on Save, so Cancel discards them.
struct HabitDraft {
    var name = ""
    var symbol = "checkmark"
    var tint: HabitTint = .blue
    var kind: HabitKind = .check
    var target: Double
    var unit: String
    var quickAdd: Double
    var isHydration = true
    var volumeUnit: VolumeUnit
    var writesToHealth = true
    var scheduleKind: ScheduleKind = .daily
    var weekdays: Set<Weekday> = Set(Weekday.allCases)
    var timesPerWeek = 3
    var graceMisses = 1
    var group: HabitGroup?
    /// nil follows the group's area.
    var area: HabitArea?

    init() {
        let volume = VolumeDefaults.current
        target = volume.dailyTarget
        unit = volume.unit.rawValue
        quickAdd = volume.quickAdd
        volumeUnit = volume.unit
    }

    init(habit: Habit) {
        self.init()
        name = habit.name
        symbol = habit.symbol
        tint = HabitTint(token: habit.colorToken)
        kind = habit.kind
        if habit.kind == .counter {
            target = habit.target
            unit = habit.unit
            quickAdd = habit.quickAddAmount
            isHydration = habit.isHydration
            writesToHealth = habit.writesToHealth
            if let volume = habit.volumeUnit { volumeUnit = volume }
        }
        switch habit.schedule {
        case .daily:
            scheduleKind = .daily
        case .weekdays(let days):
            scheduleKind = .weekdays
            weekdays = days
        case .timesPerWeek(let count):
            scheduleKind = .timesPerWeek
            timesPerWeek = count
        }
        graceMisses = habit.graceMisses
        group = habit.group
        area = habit.areaOverride
    }

    var trimmedName: String { name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var isValid: Bool {
        guard !trimmedName.isEmpty else { return false }
        switch kind {
        case .counter: return target > 0 && quickAdd > 0
        case .check, .ring: return scheduleKind != .weekdays || !weekdays.isEmpty
        }
    }

    func apply(to habit: Habit) {
        habit.name = trimmedName
        habit.symbol = symbol
        habit.colorToken = tint.rawValue
        habit.kind = kind
        switch kind {
        case .check:
            habit.target = 1
            habit.unit = ""
            habit.quickAddAmount = 1
            habit.ring = nil
        case .counter:
            habit.target = target
            habit.unit = isHydration ? volumeUnit.rawValue : unit.trimmingCharacters(in: .whitespaces)
            habit.quickAddAmount = quickAdd
            habit.ring = nil
        case .ring:
            habit.target = 1
            habit.unit = ""
            habit.ring = .all
        }
        habit.isHydration = kind == .counter && isHydration
        habit.writesToHealth = habit.isHydration && writesToHealth
        switch kind == .ring ? .daily : scheduleKind {
        case .daily: habit.schedule = .daily
        case .weekdays: habit.schedule = .weekdays(weekdays)
        case .timesPerWeek: habit.schedule = .timesPerWeek(timesPerWeek)
        }
        habit.graceMisses = graceMisses
        habit.group = group
        habit.areaOverride = area
    }
}

struct HabitEditorView: View {
    let habit: Habit?
    let today: DayKey
    let groups: [HabitGroup]

    @Environment(\.modelContext) private var context
    @Environment(\.healthStore) private var health
    @Environment(\.ringSync) private var ringSync
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.firstWeekday) private var firstWeekdayRaw = Calendar.current.firstWeekday
    @State private var draft: HabitDraft
    @State private var confirmDelete = false
    @State private var isSaving = false

    init(habit: Habit?, today: DayKey, groups: [HabitGroup]) {
        self.habit = habit
        self.today = today
        self.groups = groups
        _draft = State(initialValue: habit.map(HabitDraft.init(habit:)) ?? HabitDraft())
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Name", text: $draft.name)
                        .font(.headline)
                    Picker("Group", selection: $draft.group) {
                        Text("None").tag(HabitGroup?.none)
                        ForEach(groups) { group in
                            Text(group.name).tag(HabitGroup?.some(group))
                        }
                    }
                    Picker("Area", selection: $draft.area) {
                        Text(draft.group.map { "Same as Group (\($0.area.name))" } ?? "Personal (Default)")
                            .tag(HabitArea?.none)
                        ForEach(HabitArea.allCases) { area in
                            Text(area.name).tag(HabitArea?.some(area))
                        }
                    }
                }

                Section("Icon") {
                    SymbolGrid(symbols: HabitSymbols.suggestions, selection: $draft.symbol, tint: draft.tint.color)
                    TintGrid(selection: $draft.tint)
                }

                Section {
                    Picker("Type", selection: $draft.kind) {
                        Text("Check").tag(HabitKind.check)
                        Text("Counter").tag(HabitKind.counter)
                        Text("Rings").tag(HabitKind.ring)
                    }
                    .pickerStyle(.segmented)
                    kindDetails
                } header: {
                    Text("Type")
                } footer: {
                    Text(kindFooter)
                }

                if draft.kind != .ring {
                    scheduleSection
                }

                Section {
                    Stepper(value: $draft.graceMisses, in: 0...3) {
                        Text(graceText)
                    }
                } header: {
                    Text("Streak")
                } footer: {
                    Text("A streak survives this many misses in a row. One more resets it.")
                }

                if let habit {
                    Section {
                        Button("Delete Habit", role: .destructive) { confirmDelete = true }
                    } footer: {
                        Text("Deleting removes all history, including water it saved to Apple Health. Archive from the Today list to keep it.")
                    }
                    .confirmationDialog("Delete \(habit.name)?", isPresented: $confirmDelete, titleVisibility: .visible) {
                        Button("Delete Habit and History", role: .destructive) {
                            HabitActions(context: context, health: health).deleteHabit(habit)
                            dismiss()
                        }
                    }
                }
            }
            .navigationTitle(habit == nil ? "New Habit" : "Edit Habit")
            .inlineNavigationTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel", role: .cancel) { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { Task { await save() } }
                        .disabled(!draft.isValid || isSaving)
                }
            }
        }
    }

    @ViewBuilder private var kindDetails: some View {
        switch draft.kind {
        case .check:
            EmptyView()
        case .counter:
            Toggle("Track drinks", isOn: $draft.isHydration)
            if draft.isHydration {
                Picker("Unit", selection: $draft.volumeUnit) {
                    ForEach(VolumeUnit.allCases) { unit in
                        Text(unit.rawValue).tag(unit)
                    }
                }
                .onChange(of: draft.volumeUnit) { old, new in
                    draft.target = new.tidy(old.convert(draft.target, to: new))
                    draft.quickAdd = new.tidy(old.convert(draft.quickAdd, to: new))
                }
                Toggle("Save to Apple Health", isOn: $draft.writesToHealth)
            } else {
                LabeledContent("Unit") {
                    TextField("e.g. reps", text: $draft.unit)
                        .multilineTextAlignment(.trailing)
                }
            }
            LabeledContent("Daily goal") {
                TextField("Goal", value: $draft.target, format: .number)
                    .decimalKeyboard()
                    .multilineTextAlignment(.trailing)
            }
            LabeledContent("One tap adds") {
                TextField("Amount", value: $draft.quickAdd, format: .number)
                    .decimalKeyboard()
                    .multilineTextAlignment(.trailing)
            }
        case .ring:
            EmptyView()
        }
    }

    private var kindFooter: String {
        switch draft.kind {
        case .check: return "Tap the circle once to complete it for the day."
        case .counter:
            if draft.isHydration {
                return "Tap + to log water. Long-press + to pick another drink, amount or time."
                    + (draft.writesToHealth ? " Drinks are saved to Apple Health as water and caffeine." : "")
            }
            return "Tap + to log the amount above. Done when you reach the goal."
        case .ring: return "Completes itself when you close all your Apple Watch rings, using Apple Health. Days without watch data don't count as misses. A new ring habit includes the last 30 days."
        }
    }

    private var scheduleSection: some View {
        Section("Schedule") {
            Picker("Repeat", selection: $draft.scheduleKind) {
                Text("Every day").tag(ScheduleKind.daily)
                Text("On certain days").tag(ScheduleKind.weekdays)
                Text("Times per week").tag(ScheduleKind.timesPerWeek)
            }
            switch draft.scheduleKind {
            case .daily:
                EmptyView()
            case .weekdays:
                WeekdayPicker(
                    selection: $draft.weekdays,
                    firstWeekday: Weekday(rawValue: firstWeekdayRaw) ?? .monday)
            case .timesPerWeek:
                Stepper(value: $draft.timesPerWeek, in: 1...7) {
                    Text("\(draft.timesPerWeek) \(draft.timesPerWeek == 1 ? "time" : "times") a week")
                }
            }
        }
    }

    private var graceText: String {
        switch draft.graceMisses {
        case 0: return "No missed days forgiven"
        case 1: return "Forgive 1 missed day"
        default: return "Forgive \(draft.graceMisses) missed days"
        }
    }

    private func save() async {
        guard !isSaving else { return }
        isSaving = true
        let actions = HabitActions(context: context)
        let target: Habit
        let previousRing = habit?.kind == .ring ? habit?.ring : nil
        if let habit {
            target = habit
        } else {
            // Ring habits start 30 days back, so recent history shows up right away.
            let start = draft.kind == .ring ? today.adding(days: -30) : today
            target = Habit(name: draft.trimmedName, kind: draft.kind, startDay: start,
                           sortOrder: actions.nextHabitSortOrder())
            context.insert(target)
        }
        draft.apply(to: target)
        actions.commit()

        // Ask for Health access while this sheet is still up. HealthKit can't
        // present its prompt while the sheet is animating away, so asking after
        // dismiss() silently shows nothing. Later calls return at once.
        if let health {
            if target.kind == .ring {
                try? await health.requestActivityAuthorization()
            }
            if target.writesToHealth {
                try? await health.requestDrinkAuthorization()
            }
        }

        if let ringSync {
            if previousRing != nil, previousRing != target.ring || target.kind != .ring {
                ringSync.clearReadings(for: target)
            }
            if target.kind == .ring {
                Task { await ringSync.refresh() }
            }
        }
        dismiss()
    }
}

// MARK: - Pickers

struct SymbolGrid: View {
    let symbols: [String]
    @Binding var selection: String
    let tint: Color

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.minTapTarget), spacing: Spacing.s)], spacing: Spacing.s) {
            ForEach(symbols, id: \.self) { symbol in
                Button {
                    selection = symbol
                } label: {
                    Image(systemName: symbol)
                        .font(.title3)
                        .foregroundStyle(selection == symbol ? Color.white : tint)
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                        .background(
                            selection == symbol ? tint : tint.opacity(0.12),
                            in: RoundedRectangle(cornerRadius: Radius.small, style: .continuous))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(symbol.replacingOccurrences(of: ".", with: " "))
                .accessibilityAddTraits(selection == symbol ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.xs)
    }
}

struct TintGrid: View {
    @Binding var selection: HabitTint

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: Metrics.minTapTarget), spacing: Spacing.s)], spacing: Spacing.s) {
            ForEach(HabitTint.allCases) { tint in
                Button {
                    selection = tint
                } label: {
                    Circle()
                        .fill(tint.color)
                        .frame(width: 30, height: 30)
                        .overlay {
                            if selection == tint {
                                Image(systemName: "checkmark")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                            }
                        }
                        .frame(width: Metrics.minTapTarget, height: Metrics.minTapTarget)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(tint.name)
                .accessibilityAddTraits(selection == tint ? .isSelected : [])
            }
        }
        .padding(.vertical, Spacing.xs)
    }
}

struct WeekdayPicker: View {
    @Binding var selection: Set<Weekday>
    let firstWeekday: Weekday

    private var orderedDays: [Weekday] {
        let start = firstWeekday.rawValue - 1
        let all = Weekday.allCases
        return Array(all[start...] + all[..<start])
    }

    var body: some View {
        let shortNames = Calendar.current.veryShortWeekdaySymbols
        let fullNames = Calendar.current.weekdaySymbols
        HStack(spacing: Spacing.xs) {
            ForEach(orderedDays, id: \.self) { day in
                let isOn = selection.contains(day)
                Button {
                    if isOn { selection.remove(day) } else { selection.insert(day) }
                } label: {
                    Text(shortNames[day.rawValue - 1])
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity, minHeight: Metrics.minTapTarget)
                        .foregroundStyle(isOn ? Color.white : Color.primary)
                        .background(isOn ? Color.accentColor : Color.secondary.opacity(0.15), in: Circle())
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(fullNames[day.rawValue - 1])
                .accessibilityAddTraits(isOn ? .isSelected : [])
            }
        }
    }
}
