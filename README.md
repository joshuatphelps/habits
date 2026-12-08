# Habits

A personal habit tracker for iOS 26+. It shows a simple grouped list with one-tap completion. Water and other drinks are logged and written to Apple Health. Apple Watch activity rings are read from HealthKit. It has flexible schedules, forgiving streaks, a daily score and full stats. Widgets, notifications and an MCP server come later.

The full plan and phases are in [docs/PLAN.md](docs/PLAN.md).

## Layout

```
Packages/HabitCore/    Pure Swift logic: days, schedules, streaks, daily score, drink math. Fully tested.
docs/PLAN.md           Requirements, architecture and phases.
```

More packages (`DesignSystem`, `HealthService`, `AppFeatures`), the app target and `mcp/` arrive in later phases.

## Requirements

- Xcode 26 or later, which gives Swift 6.2 and the iOS 26 SDK
- An iPhone on iOS 26 with a paired Apple Watch, to test activity rings

## Run the core tests (Mac)

```bash
cd Packages/HabitCore
```

```bash
swift test
```

`HabitCore` depends only on Foundation, so it builds and tests without a simulator. You can also open `Packages/HabitCore/Package.swift` in Xcode and press ⌘U.

## Rules the engines implement

- **Days** are stored as `yyyy-MM-dd` keys, not timestamps. A "day starts at" hour (e.g. 3 am) decides which day a late-night tap belongs to.
- **Schedules:** daily, chosen weekdays, or N times per week. A habit is done at most once per day.
- **Streaks:** one missed scheduled day is forgiven, and two in a row reset the streak. The number of forgiven misses is set per habit. N-per-week habits count weeks that hit N. Today, and the current week, never count as misses until they are over. Pauses never break a streak.
- **Daily score (0–100):** 80 points come from completion, with partial credit for counters. N-per-week habits count only on days they are done or on a "must-do" day. 20 points come from streaks of 2 or more that are still alive. A part with nothing to measure drops out, and the other is scaled to 100.
