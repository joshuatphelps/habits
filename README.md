# Habits

A personal habit tracker for iOS 26+. It shows a simple grouped list with one-tap completion. Water and other drinks are logged and written to Apple Health. Apple Watch activity rings are read from HealthKit. It has flexible schedules, forgiving streaks, a daily score and full stats. Widgets, notifications and an MCP server come later.

The full plan and phases are in [docs/PLAN.md](docs/PLAN.md).

## Layout

```
project.yml                 XcodeGen spec for the app target (the .xcodeproj is generated, not committed)
Habits/HabitsApp.swift      App entry point
Packages/
  HabitCore/                Pure Swift logic: days, schedules, streaks, daily score, drink math
  HabitStore/               SwiftData models (CloudKit-ready), HabitActions, container, seeding
  DesignSystem/             Tokens (spacing, type, colors) and components (rows, buttons, rings, toast)
  AppFeatures/              Screens: Today, habit and group editors, habit detail, settings
docs/PLAN.md                Requirements, architecture and phases
```

Dependencies only flow downward: `AppFeatures` → `DesignSystem`, `HabitStore` → `HabitCore`. Widgets will reuse `HabitStore`, `HabitCore` and `DesignSystem`.

## Requirements

- Xcode 26 or later, which gives Swift 6.2 and the iOS 26 SDK
- [XcodeGen](https://github.com/yonaskolb/XcodeGen): `brew install xcodegen`
- An iPhone on iOS 26 with a paired Apple Watch, to test activity rings (later phase)

## Build and run (Mac)

1. In `project.yml`, change `bundleIdPrefix` and `PRODUCT_BUNDLE_IDENTIFIER` (e.g. `com.yourname.habits`). Set `DEVELOPMENT_TEAM`, or pick your team in Xcode's Signing & Capabilities tab.
2. Generate and open the project:

   ```bash
   xcodegen generate
   ```

   ```bash
   open Habits.xcodeproj
   ```

3. Choose an iPhone simulator or your phone and press ⌘R.

Run `xcodegen generate` again after pulling changes that add files or targets.

## Tests (Mac)

The logic packages build without a simulator:

```bash
swift test --package-path Packages/HabitCore
```

```bash
swift test --package-path Packages/HabitStore
```

SwiftUI previews use in-memory sample data (`PreviewData`). Open any view in `Packages/AppFeatures` or `Packages/DesignSystem` and show the canvas (⌥⌘↩).

## How it behaves

- **One tap, on a button.** Each row has a trailing button: a circle for check habits, and "+" with a progress ring for counters. Only that button completes the habit or logs an amount. Tapping the rest of the row opens the habit's detail screen. Every change shows an Undo toast for 4 seconds.
- **Groups** are collapsible sections. Habits can be reordered with Edit, and swiped to edit or archive. Archived habits keep their history and can be restored from Settings.
- **Detail** shows current and best streak, the last-30-days rate, and a 5-week calendar. Tap a past day to back-fill a check habit.
- **Settings:** the hour your day starts (for late nights) and the first day of the week.

## Rules the engines implement

- **Days** are stored as `yyyy-MM-dd` keys, not timestamps. A "day starts at" hour (e.g. 3 am) decides which day a late-night tap belongs to.
- **Schedules:** daily, chosen weekdays, or N times per week. A habit is done at most once per day.
- **Streaks:** one missed scheduled day is forgiven, and two in a row reset the streak. The number of forgiven misses is set per habit. N-per-week habits count weeks that hit N. Today, and the current week, never count as misses until they are over. Pauses never break a streak.
- **Daily score (0–100):** 80 points come from completion, with partial credit for counters. N-per-week habits count only on days they are done or on a "must-do" day. 20 points come from streaks of 2 or more that are still alive. A part with nothing to measure drops out, and the other is scaled to 100.
