import HabitCore
import HabitStore
import HealthService
import SwiftData
import SwiftUI
import WidgetKit

struct SettingsView: View {
    @Environment(\.dismiss) private var dismiss
    @AppStorage(SettingsKeys.dayStartHour) private var dayStartHour = 0
    @AppStorage(SettingsKeys.firstWeekday) private var firstWeekdayRaw = Calendar.current.firstWeekday
    @Query(filter: #Predicate<Habit> { $0.archivedDayRaw != nil }, sort: \Habit.name)
    private var archived: [Habit]
    @Environment(\.modelContext) private var context
    @Environment(\.healthStore) private var health

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Picker("Day starts at", selection: $dayStartHour) {
                        ForEach(0..<6, id: \.self) { hour in
                            Text(hourText(hour)).tag(hour)
                        }
                    }
                    Picker("Week starts on", selection: $firstWeekdayRaw) {
                        ForEach(Weekday.allCases, id: \.self) { day in
                            Text(Calendar.current.weekdaySymbols[day.rawValue - 1]).tag(day.rawValue)
                        }
                    }
                } header: {
                    Text("Days and weeks")
                } footer: {
                    Text("Taps before the day starts count for the previous day, for late nights.")
                }

                Section {
                    NavigationLink("Drinks") { DrinkTypesView() }
                } header: {
                    Text("Drinks")
                } footer: {
                    Text("The drinks you can log, how much each hydrates, and their caffeine.")
                }

                Section {
                    if health?.isAvailable == true {
                        Button("Allow Saving Drinks to Apple Health") {
                            Task { try? await health?.requestDrinkAuthorization() }
                        }
                        Button("Allow Reading Activity Rings") {
                            Task { try? await health?.requestActivityAuthorization() }
                        }
                    } else {
                        Text("Apple Health isn't available on this device.")
                            .foregroundStyle(.secondary)
                    }
                } header: {
                    Text("Apple Health")
                } footer: {
                    Text("Drink habits with \"Save to Apple Health\" on write water and caffeine to Health. Ring habits read your Move, Exercise and Stand rings. iOS asks only once; to change access later, open Settings > Health > Data Access & Devices > Habits.")
                }

                Section("Archived habits") {
                    if archived.isEmpty {
                        Text("None").foregroundStyle(.secondary)
                    }
                    ForEach(archived) { habit in
                        LabeledContent(habit.name) {
                            Button("Restore") { HabitActions(context: context).unarchive(habit) }
                                .buttonStyle(.borderless)
                        }
                    }
                }
            }
            .navigationTitle("Settings")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("Done") { dismiss() }
                }
            }
        }
        .onChange(of: dayStartHour) { publishToWidgets() }
        .onChange(of: firstWeekdayRaw) { publishToWidgets() }
    }

    /// Widgets read a copy of these settings from the App Group.
    private func publishToWidgets() {
        SharedSettings.publish()
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func hourText(_ hour: Int) -> String {
        guard hour > 0,
              let date = Calendar.current.date(bySettingHour: hour, minute: 0, second: 0, of: .now)
        else { return "Midnight" }
        return date.formatted(date: .omitted, time: .shortened)
    }
}
