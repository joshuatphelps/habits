# Habits

A personal habit tracker for iOS 26+. It shows a simple grouped list with one-tap completion. Water and other drinks are logged and written to Apple Health. Apple Watch activity rings are read from HealthKit. It has flexible schedules, forgiving streaks, a daily score and full stats. Widgets, notifications and an MCP server come later.

The full plan and phases are in [docs/PLAN.md](docs/PLAN.md).

## Layout

```
Habits.xcodeproj            Xcode project for the app target
Habits/HabitsApp.swift      App entry point
Habits/Info.plist           App Info.plist (HealthKit usage strings)
Habits/Habits.entitlements  HealthKit and App Group entitlements
HabitsWidgets/              Widget extension: score ring (Lock and Home Screen) and water
HabitsMac/                  Mac app: Today and Stats in a window, plus a menu bar checklist
HabitsUITests/              iOS UI tests (run with -UITesting sample data)
HabitsMacUITests/           Mac UI tests, matching the iOS ones, plus the menu bar checklist
Packages/
  HabitCore/                Pure Swift logic: days, schedules, streaks, daily score, drink math
  HabitStore/               SwiftData models (CloudKit-ready), HabitActions, container, seeding
  DesignSystem/             Tokens (spacing, type, colors) and components (rows, buttons, rings, toast)
  HealthService/            HealthKit behind a protocol (HealthKitStore), plus MockHealthStore for tests and previews
  AppFeatures/              Screens: Today, editors, habit detail, drink logging, drink types, settings
docs/PLAN.md                Requirements, architecture and phases
```

Dependencies only flow downward: `AppFeatures` → `DesignSystem`, `HabitStore` → `HealthService` → `HabitCore`. Widgets will reuse `HabitStore`, `HabitCore` and `DesignSystem`.

## Requirements

- Xcode 26 or later, which gives Swift 6.2 and the iOS 26 SDK
- An iPhone on iOS 26 with a paired Apple Watch, to test activity rings (the simulator has no ring data)

## Build and run (Mac)

1. Open the project:

   ```bash
   open Habits.xcodeproj
   ```

2. In the Habits target's Signing & Capabilities tab, pick your team and change the bundle identifier from `com.example.habits` to your own (e.g. `com.yourname.habits`).
3. Choose an iPhone simulator or your phone and press ⌘R.

## Mac app

The `HabitsMac` target is a native macOS 26 app built from the same packages. Pick the HabitsMac scheme and "My Mac", then press ⌘R.

- The window has the same Today and Stats tabs, editors and detail screens as the iPhone. Right-click a habit to edit or archive it.
- The menu bar icon opens a checklist of today's habits with the same one-click buttons. "+" on a drink habit logs your usual drink at its serving size; right-click it for other drinks.
- It syncs through the iPhone app's iCloud container (`iCloud.com.jtphelps.steady`). It shares the iPhone app's bundle id (`com.jtphelps.steady`), so App Store Connect sells both as one app (Universal Purchase): add macOS to the existing app record.
- Macs have no Apple Health. Ring habits show what the iPhone read from Health and synced. Drinks logged on the Mac count toward the goal but aren't saved to Health.
- Builds run from Xcode use the CloudKit Development environment; TestFlight and App Store builds use Production. To see the same habits as a TestFlight iPhone, run the Mac app from TestFlight too, or archive it.

## Tests (Mac)

The logic packages build without a simulator:

```bash
swift test --package-path Packages/HabitCore
```

```bash
swift test --package-path Packages/HabitStore
```

HealthKit is tested through `MockHealthStore`. To check real Health writes, run on a simulator or device. Log a drink, then open the Health app → Browse → Nutrition → Water (and Caffeine).

SwiftUI previews use in-memory sample data (`PreviewData`). Open any view in `Packages/AppFeatures` or `Packages/DesignSystem` and show the canvas (⌥⌘↩).

## How it behaves

- **One tap, on a button.** Each row has a trailing button: a circle for check habits, and "+" with a progress ring for counters. Only that button completes the habit or logs an amount. Tapping the rest of the row opens the habit's detail screen. Every change shows an Undo toast for 4 seconds.
- **Drinks.** A counter with "Track drinks" on is a hydration habit. Tapping "+" logs the first drink type (Water) at the quick-add amount. Long-pressing "+" opens a sheet where you pick a drink, an amount and a time, and see or delete today's entries. Each drink type has a hydration % (coffee ≈ 90%), and only that share counts toward the goal. It also has optional caffeine per serving. Edit drink types in Settings → Drinks.
- **Apple Health.** With "Save to Apple Health" on, each drink saves its hydrating amount as dietary water, plus dietary caffeine. The sample IDs are stored on the entry, so deleting or undoing an entry deletes those samples too. Permission is requested when you save such a habit, or at the first log.
- **Activity rings.** A ring habit (Move, Exercise or Stand) completes itself from Apple Health. `RingSync` reads each day's ring and saves it as an entry (progress, plus "320 of 500 Cal"). It refreshes at launch, when the app comes forward, on pull-to-refresh and, through HealthKit background delivery, when the watch syncs. Days without watch data count as neither done nor missed. A new ring habit starts 30 days back so its history shows up straight away. Move-time mode is supported.
- **Groups** are collapsible sections. Habits can be reordered with Edit, and swiped to edit or archive. Archived habits keep their history and can be restored from Settings.
- **Detail** shows current and best streak, the last-30-days rate, a history chart (weekly completion for check habits, 30 days of totals or ring progress otherwise) and a 5-week calendar. Tap a past day to back-fill a check habit.
- **Stats tab.** Pick 7 days, 30 days, 90 days or All. It shows average score, perfect days, the share of due habits done, and the top running streak. Below that:
  - a score chart: daily bars, or weekly averages from 90 days up, with a dashed average line (drag to read a day);
  - a month calendar coloured by score (tap a day for its breakdown);
  - each habit's completion rate and streak;
  - charts for amounts and activity rings against their goals.
  Every chart has a "Show data" list, and its marks are labelled for VoiceOver.
- **Widgets:** "Today's Score" shows the score inside a ring on the Lock Screen (circular) and Home Screen (small, and medium with habits done and streaks kept). "Water" (small) shows the first drink-tracking habit's total against its goal. It reads the shared store, refreshes on every change and resets when the day starts. The app copies the day settings into the App Group so the widget can use them.
- **Settings:** the hour your day starts (for late nights) and the first day of the week.

## Rules the engines implement

- **Days** are stored as `yyyy-MM-dd` keys, not timestamps. A "day starts at" hour (e.g. 3 am) decides which day a late-night tap belongs to.
- **Schedules:** daily, chosen weekdays, or N times per week. A habit is done at most once per day.
- **Streaks:** one missed scheduled day is forgiven, and two in a row reset the streak. The number of forgiven misses is set per habit. N-per-week habits count weeks that hit N. Today, and the current week, never count as misses until they are over. Pauses never break a streak.
- **Completion rate (Stats):** for daily and weekday habits, scheduled days done ÷ scheduled days. For N-per-week habits, weeks that hit N ÷ weeks that could have. Today, and the current week, count only once they are done.
- **Daily score (0–100):** 80 points come from completion, with partial credit for counters. N-per-week habits count only on days they are done or on a "must-do" day. 20 points come from streaks of 2 or more that are still alive. A part with nothing to measure drops out, and the other is scaled to 100.
