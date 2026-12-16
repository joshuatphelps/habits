import Combine
import CoreData
import DesignSystem
import HabitCore
import HabitStore
import HealthService
import SwiftData
import SwiftUI

/// The main screen: today's score, then habits grouped into collapsible sections.
/// The menu on the title shows all habits, or only Work or Personal ones.
public struct TodayView: View {
    @Environment(\.modelContext) private var context
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.healthStore) private var health
    @Environment(\.ringSync) private var ringSync

    @Query(sort: \HabitGroup.sortOrder) private var groups: [HabitGroup]
    @Query(filter: #Predicate<Habit> { $0.archivedDayRaw == nil }, sort: \Habit.sortOrder)
    private var habits: [Habit]

    @AppStorage(SettingsKeys.dayStartHour) private var dayStartHour = 0
    @AppStorage(SettingsKeys.firstWeekday) private var firstWeekdayRaw = Calendar.current.firstWeekday
    @AppStorage(SettingsKeys.hideUnscheduled) private var hideUnscheduled = false
    @AppStorage(SettingsKeys.todayArea) private var areaFilter: AreaFilter = .all

    @State private var now = Date.now
    @State private var undo = UndoCenter()
    @State private var sheet: TodaySheet?
    @State private var editMode: EditMode = .inactive
    @State private var editItems: [TodayEditItem] = []
    @State private var path: [Habit] = []

    public init() {}

    private var day: DayContext {
        DayContext(now: now, dayStartHour: dayStartHour, firstWeekdayRaw: firstWeekdayRaw)
    }

    private var actions: HabitActions { HabitActions(context: context, health: health) }

    public var body: some View {
        let day = self.day
        let records = Dictionary(uniqueKeysWithValues: habits.map { ($0.persistentModelID, $0.record(asOf: day.today)) })
        let shownRecords = habits.filter(areaFilter.includes).compactMap { records[$0.persistentModelID] }

        NavigationStack(path: $path) {
            List {
                scoreSection(day: day, records: shownRecords)
                if editMode.isEditing {
                    editSection(day: day, records: records)
                } else {
                    ForEach(groups.filter(isShown)) { group in
                        groupSection(group, day: day, records: records)
                    }
                    ungroupedSection(day: day, records: records)
                }
            }
            .groupedList()
            .listEditMode($editMode)
            .overlay {
                if habits.isEmpty {
                    emptyState
                } else if shownRecords.isEmpty && !editMode.isEditing {
                    emptyAreaState
                }
            }
            .navigationTitle(areaFilter.title)
            .titleInToolbar()
            .navigationDestination(for: Habit.self) { habit in
                HabitDetailView(habit: habit, day: day)
            }
            .toolbar { toolbar }
            .sheet(item: $sheet) { sheet in
                sheetContent(sheet, day: day)
                    .macSheetFrame()
            }
            .safeAreaInset(edge: .bottom) {
                if let token = undo.current {
                    UndoToast(message: token.message) { withAnimation { undo.undo() } }
                        .id(token.id)
                        .transition(.move(edge: .bottom).combined(with: .opacity))
                }
            }
            .animation(.snappy, value: undo.current?.id)
        }
        .task {
            HabitSeeder.ensureDefaultDrinks(in: context)
            HabitSeeder.mergeDuplicateDrinks(in: context)
            await ringSync?.refresh()
        }
        .onChange(of: scenePhase) { _, phase in
            guard phase == .active else { return }
            now = .now
            HabitSeeder.mergeDuplicateDrinks(in: context)
            ringSync?.scheduleRefresh(after: .zero)
        }
        .onReceive(NotificationCenter.default.publisher(for: .NSCalendarDayChanged)) { _ in
            now = .now
        }
        .onReceive(
            NotificationCenter.default.publisher(for: .NSPersistentStoreRemoteChange)
                .debounce(for: .seconds(2), scheduler: RunLoop.main)
        ) { _ in
            // iCloud brought changes from another device: fold seeded drinks
            // together, then refresh widgets, which don't sync on their own.
            HabitSeeder.mergeDuplicateDrinks(in: context)
            HabitActions(context: context).commit()
        }
    }

    // MARK: Sections

    private func scoreSection(day: DayContext, records: [HabitRecord]) -> some View {
        let score = day.scores.score(on: day.today, habits: records, dayIsOver: false)
        let caption: String
        if let score, score.countedHabits > 0 {
            caption = "\(score.completedHabits) of \(score.countedHabits) done"
        } else {
            caption = habits.isEmpty ? "Add a habit to get started"
                : records.isEmpty ? "No \(areaFilter.name) habits" : "Nothing due today"
        }
        return Section {
            ScoreHeader(score: score?.value, caption: caption)
                .listRowBackground(Color.clear)
                .listRowInsets(EdgeInsets())
        }
    }

    @ViewBuilder
    private func groupSection(
        _ group: HabitGroup, day: DayContext, records: [PersistentIdentifier: HabitRecord]
    ) -> some View {
        let items = visibleHabits(in: group, day: day, records: records)
        let doneCount = items.filter { records[$0.persistentModelID]?.isCompleted(on: day.today) == true }.count
        Section {
            if !group.isCollapsed {
                ForEach(items) { habit in
                    row(habit, day: day, records: records)
                }
                .onMove { move(items, from: $0, to: $1) }
            }
        } header: {
            GroupHeader(
                title: group.name,
                symbol: group.symbol,
                tint: HabitTint(token: group.colorToken).color,
                summary: items.isEmpty ? nil : "\(doneCount)/\(items.count)",
                isCollapsed: group.isCollapsed
            ) {
                withAnimation {
                    group.isCollapsed.toggle()
                    actions.commit()
                }
            }
            .contextMenu {
                Button("Edit Group", systemImage: "pencil") { sheet = .editGroup(group) }
                Button("Delete Group", systemImage: "trash", role: .destructive) {
                    actions.deleteGroup(group)
                }
            }
        }
    }

    @ViewBuilder
    private func ungroupedSection(day: DayContext, records: [PersistentIdentifier: HabitRecord]) -> some View {
        let items = visibleHabits(in: nil, day: day, records: records)
        if !items.isEmpty {
            Section {
                ForEach(items) { habit in
                    row(habit, day: day, records: records)
                }
                .onMove { move(items, from: $0, to: $1) }
            } header: {
                if !groups.isEmpty { Text("Other") }
            }
        }
    }

    /// While editing, every habit sits in one flat list so a drag can carry it across groups:
    /// ungrouped habits first, then each group's header row followed by its habits.
    /// Collapsed groups and habits hidden as not due are shown too.
    private func editSection(day: DayContext, records: [PersistentIdentifier: HabitRecord]) -> some View {
        Section {
            ForEach(editItems) { item in
                switch item {
                case .header(let group):
                    editHeader(group)
                case .habit(let habit):
                    row(habit, day: day, records: records)
                }
            }
            .onMove(perform: moveInEditList)
        } header: {
            if !groups.isEmpty { Text("No Group") }
        }
    }

    private func editHeader(_ group: HabitGroup) -> some View {
        HStack(spacing: Spacing.s) {
            Image(systemName: group.symbol)
                .foregroundStyle(HabitTint(token: group.colorToken).color)
            Text(group.name)
            Spacer()
            Button("Edit Group", systemImage: "pencil.circle") { sheet = .editGroup(group) }
                .labelStyle(.iconOnly)
                .buttonStyle(.borderless)
                .foregroundStyle(.tint)
        }
        .font(.dsSectionTitle)
        // Even padding keeps the contents centered on the row, level with the drag handle.
        .padding(.vertical, Spacing.m / 2)
        .listRowBackground(Color.clear)
        .listRowSeparator(.hidden)
        .accessibilityAddTraits(.isHeader)
    }

    private func buildEditItems() -> [TodayEditItem] {
        var items = habits.filter { $0.group == nil }.map(TodayEditItem.habit)
        for group in groups {
            items.append(.header(group))
            items += habits.filter { $0.group == group }.map(TodayEditItem.habit)
        }
        return items
    }

    private func setEditing(_ editing: Bool) {
        if editing { editItems = buildEditItems() }
        withAnimation { editMode = editing ? .active : .inactive }
    }

    /// Dragging a habit puts it in the group whose header is above it (none at the top).
    /// Dragging a group header moves the whole group, habits and all.
    ///
    /// `editItems` first takes the move exactly as dragged, because the list must match what
    /// the drag showed, then is rebuilt from the saved order on the next turn of the run loop.
    private func moveInEditList(from source: IndexSet, to destination: Int) {
        let draggedHeader = source.contains { if case .header = editItems[$0] { true } else { false } }
        editItems.move(fromOffsets: source, toOffset: destination)

        if draggedHeader {
            actions.setOrder(editItems.compactMap { item -> HabitGroup? in
                if case .header(let group) = item { group } else { nil }
            })
        } else {
            var current: HabitGroup?
            var ordered: [Habit] = []
            for item in editItems {
                switch item {
                case .header(let group):
                    current = group
                case .habit(let habit):
                    if habit.group != current { habit.group = current }
                    ordered.append(habit)
                }
            }
            actions.setOrder(ordered)
        }

        DispatchQueue.main.async {
            withAnimation { editItems = buildEditItems() }
        }
    }

    private func row(
        _ habit: Habit, day: DayContext, records: [PersistentIdentifier: HabitRecord]
    ) -> some View {
        let record = records[habit.persistentModelID] ?? habit.record(asOf: day.today)
        let content = HabitRow(
            habit: habit,
            record: record,
            day: day,
            onToggle: { undo.show(actions.toggle(habit, on: day.today)) },
            onAdd: { quickAdd(habit, day: day) },
            onLogMore: { sheet = .logAmount(habit) },
            onRemoveLast: {
                if let token = actions.removeLastEntry(of: habit, on: day.today) { undo.show(token) }
            })
        #if os(macOS)
        // On macOS a NavigationLink row is one button to VoiceOver, which hides
        // the check mark and "+" inside it. A click on the row opens the detail
        // screen instead, so the row's own controls stay reachable.
        let link = content
            .contentShape(.rect)
            .onTapGesture { path.append(habit) }
            .accessibilityAction(named: "Show Details") { path.append(habit) }
        #else
        let link = NavigationLink(value: habit) { content }
        #endif
        return link
        .swipeActions(edge: .trailing) {
            Button("Archive", systemImage: "archivebox") {
                undo.show(actions.archive(habit, on: day.today))
            }
            .tint(.gray)
            Button("Edit", systemImage: "pencil") { sheet = .editHabit(habit) }
                .tint(.blue)
        }
        #if os(macOS)
        // Mac users reach for right-click more than swipes.
        .contextMenu {
            Button("Edit Habit", systemImage: "pencil") { sheet = .editHabit(habit) }
            Button("Archive", systemImage: "archivebox") {
                undo.show(actions.archive(habit, on: day.today))
            }
        }
        #endif
    }

    private var emptyAreaState: some View {
        ContentUnavailableView {
            Label("No \(areaFilter.name) Habits", systemImage: areaFilter.symbol)
        } description: {
            Text("Choose an area for a group in Edit Group, or for one habit in its editor.")
        } actions: {
            Button("Show All Habits") { withAnimation { areaFilter = .all } }
                .buttonStyle(.borderedProminent)
        }
    }

    private var emptyState: some View {
        ContentUnavailableView {
            Label("No Habits Yet", systemImage: "checklist")
        } description: {
            Text("Add the habits you want to build. Group them, and complete each with one tap.")
        } actions: {
            Button("Add Habit") { sheet = .newHabit }
                .buttonStyle(.borderedProminent)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        // The title is a menu in the toolbar, not a `toolbarTitleMenu`: iOS doesn't
        // open that from a large title, and a Mac window with tabs shows no title.
        #if os(iOS)
        ToolbarItem(placement: .leadingBar) { areaMenu }
            .sharedBackgroundVisibility(.hidden)
        #else
        ToolbarItem(placement: .leadingBar) { areaMenu }
        #endif
        // Not `EditButton`: inside a NavigationStack it drives the stack's own edit mode,
        // which this view can't read to switch to the flat, cross-group list.
        ToolbarItem(placement: .trailingBar) {
            if editMode.isEditing {
                Button("Done", role: .confirm) { setEditing(false) }
            } else {
                addMenu
            }
        }
    }

    private var addMenu: some View {
        Menu {
            Button("New Habit", systemImage: "plus") { sheet = .newHabit }
            Button("New Group", systemImage: "folder.badge.plus") { sheet = .newGroup }
            Divider()
            Button("Edit Habits", systemImage: "pencil") { setEditing(true) }
            Toggle("Hide Habits Not Due Today", systemImage: "eye.slash", isOn: $hideUnscheduled)
            Button("Settings", systemImage: "gearshape") { sheet = .settings }
        } label: {
            Label("Add", systemImage: "plus")
        }
    }

    /// Today's title, which opens a menu to show all habits or one area.
    @ViewBuilder
    private var areaMenu: some View {
        #if os(iOS)
        Menu {
            areaPicker
        } label: {
            HStack(spacing: 6) {
                Text(areaFilter.title)
                    .font(.largeTitle.bold())
                Image(systemName: "chevron.down.circle.fill")
                    .font(.title3)
                    .symbolRenderingMode(.hierarchical)
                    .foregroundStyle(.secondary)
            }
            .fixedSize()
            .dynamicTypeSize(...DynamicTypeSize.xxxLarge) // The bar's height is fixed
        }
        .buttonStyle(.plain)
        .accessibilityLabel(areaFilter.title)
        .accessibilityHint("Shows all habits, or only Work or Personal ones")
        #else
        Menu(areaFilter.title) { areaPicker }
            .accessibilityHint("Shows all habits, or only Work or Personal ones")
        #endif
    }

    private var areaPicker: some View {
        Picker("Show", selection: $areaFilter.animation()) {
            ForEach(AreaFilter.allCases) { filter in
                Label(filter.name, systemImage: filter.symbol).tag(filter)
            }
        }
        .pickerStyle(.inline)
    }

    @ViewBuilder
    private func sheetContent(_ sheet: TodaySheet, day: DayContext) -> some View {
        switch sheet {
        case .newHabit:
            HabitEditorView(habit: nil, today: day.today, groups: groups)
        case .editHabit(let habit):
            HabitEditorView(habit: habit, today: day.today, groups: groups)
        case .newGroup:
            GroupEditorView(group: nil)
        case .editGroup(let group):
            GroupEditorView(group: group)
        case .settings:
            SettingsView()
        case .logAmount(let habit):
            LogAmountView(habit: habit, day: day) { token in undo.show(token) }
                .presentationDetents([.medium, .large])
        case .logDrink(let habit):
            QuickDrinkView(habit: habit, day: day) { token in undo.show(token) }
                .presentationDetents([.large])
        }
    }

    // MARK: Helpers

    private func visibleHabits(
        in group: HabitGroup?, day: DayContext, records: [PersistentIdentifier: HabitRecord]
    ) -> [Habit] {
        habits.filter { habit in
            guard habit.group == group, areaFilter.includes(habit) else { return false }
            guard hideUnscheduled, let record = records[habit.persistentModelID] else { return true }
            return day.schedule.isScheduled(record, on: day.today) || record.isCompleted(on: day.today)
        }
    }

    /// With an area picked, a group shows if it's in that area or holds a habit that is.
    private func isShown(_ group: HabitGroup) -> Bool {
        guard let area = areaFilter.area else { return true }
        return group.area == area || habits.contains { $0.group == group && $0.area == area }
    }

    /// "+" logs the quick-add amount. For drink habits it opens the drink picker and number pad.
    private func quickAdd(_ habit: Habit, day: DayContext) {
        if habit.isHydration {
            sheet = .logDrink(habit)
        } else {
            undo.show(actions.add(habit.quickAddAmount, to: habit, on: day.today))
        }
    }

    private func move(_ items: [Habit], from source: IndexSet, to destination: Int) {
        var reordered = items
        reordered.move(fromOffsets: source, toOffset: destination)
        actions.setOrder(reordered)
    }
}

enum TodayEditItem: Identifiable {
    case header(HabitGroup)
    case habit(Habit)

    var id: String {
        switch self {
        case .header(let group): return "group-\(group.id)"
        case .habit(let habit): return "habit-\(habit.id)"
        }
    }
}

enum TodaySheet: Identifiable {
    case newHabit
    case editHabit(Habit)
    case newGroup
    case editGroup(HabitGroup)
    case settings
    case logAmount(Habit)
    case logDrink(Habit)

    var id: String {
        switch self {
        case .newHabit: return "newHabit"
        case .editHabit(let habit): return "habit-\(habit.id)"
        case .newGroup: return "newGroup"
        case .editGroup(let group): return "group-\(group.id)"
        case .settings: return "settings"
        case .logAmount(let habit): return "log-\(habit.id)"
        case .logDrink(let habit): return "drink-\(habit.id)"
        }
    }
}

#Preview {
    TodayView()
        .modelContainer(PreviewData.container())
}
