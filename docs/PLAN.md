# Habits — native iOS habit tracker: requirements & build plan

## Context
The `habits` repo is empty (no commits). Goal: a personal, native iOS 26+ habit tracker built on modern Apple practices. The core is a simple grouped list of habits with one-tap completion. Some rows are special: water is a logging counter that writes to Apple Health, and Apple Watch activity rings are read from HealthKit and complete themselves. It also needs flexible schedules, streaks, full stats, a design system, and later widgets and notifications. Data stays local first, with iCloud sync.

Decisions so far: flexible schedules (once per day at most; daily, chosen weekdays, or **N times per week**); streaks reset only on **consecutive** misses; water **written to Apple Health**; **iOS 26+**; **full stats** in v1.

**Toolchain finding:** this container has Node 22 but no Swift, and the network blocks `download.swift.org`. **Decision: Mac only.** I write the Swift code here without compiling it. You build and run the tests in Xcode or with `swift test` on your Mac, and send back any errors. To keep that loop short, I'll keep files small, avoid APIs I'm unsure of, and put the pure engines in `HabitCore` with thorough tests. The MCP server (Node) is built and tested here.

Build constraint: this cloud container is Linux. I can write all the code and tests here, but building and running needs **Xcode 26 on your Mac** (attached later via Remote Control) and a **real iPhone with a paired Apple Watch** to test rings.

---

## Requirements you hadn't mentioned (proposed defaults)
1. **Day boundary.** A setting for when "today" starts (default midnight, e.g. 3 am for late nights). Store days as a calendar-day key (`2026-12-08`), not a timestamp, so travel across time zones doesn't move entries.
2. **Streak rules (confirmed).** For daily or weekday habits, one missed scheduled day is forgiven and **two consecutive misses reset the streak**. The number of forgiven misses is a per-habit setting. For N-per-week habits, the streak counts consecutive weeks that hit N, and the current week never counts as a miss until it ends.
3. **Editing past days.** Back-fill or undo entries for earlier days, with undo right after a tap (toast plus shake to undo).
4. **Habit lifecycle.** Create, edit, reorder, move between groups, **archive** (keeps history) vs delete, and pause or vacation mode so streaks don't break.
5. **Groups.** Collapsible, reorderable, with an "Ungrouped" default. Optionally hide habits that aren't scheduled today.
6. **Drinks, units and targets.** Water uses Health's preferred unit (oz or mL) and a daily target. Quick-add buttons (e.g. +8 oz water). Custom entry picks a **drink type and an amount**. Drink types are editable: name, symbol, whether they count toward the water goal (with a hydration %), and optional caffeine per serving. Defaults are water, coffee, tea and sparkling water. Deleting an entry in the app also deletes its Health samples.
7. **Ring edge cases.** iOS never says whether HealthKit *read* access was denied, so missing data needs a calm "No data" state rather than an error. Ring rows are read-only (no tap). Days without a watch show as "no data", not as a miss.
8. **Accessibility.** Dynamic Type, VoiceOver labels and actions on rows, Reduce Motion, contrast, and 44pt touch targets.
9. **Backup, export and MCP access.** JSON/CSV export and import, independent of iCloud. The app also writes an **automatic JSON snapshot** (habits, entries, scores, streaks) to its iCloud Drive folder after every change, with the schema versioned. A small **read-only MCP server** in this repo (`mcp/`, TypeScript, runs on your Mac) reads that file and offers tools such as `list_habits`, `get_day`, `get_range`, `get_streaks`, `get_scores` and `get_drinks`. Write tools such as "log water" can come later through the same file or App Intents.
10. **App Intents from day one.** "Complete habit" and "Log water" intents are the shared foundation for interactive widgets, Control Center controls, Siri/Shortcuts and notification actions.
11. **Privacy.** HealthKit usage strings, a privacy manifest (`PrivacyInfo.xcprivacy`), no analytics, all data on device or in your private iCloud.
12. **Daily score.** Each day gets a 0–100 score from the habits you complete and the streaks you keep alive (formula below). It shows in the Today header, on a calendar and in charts.
13. **Widgets planned from the start.** Home Screen (small, medium, large), Lock Screen (circular, rectangular, inline), StandBy and Control Center. The App Group store, the App Intents and a shared `WidgetCenter.reloadTimelines` call on every change are in place from phase 1, so widgets drop in later without rework.
14. **Later.** A watchOS companion app and Live Activities are out of scope for v1, but the architecture leaves room for them.

---

## Architecture
- **Swift 6** with strict concurrency, **SwiftUI**, **SwiftData**, **Observation** (`@Observable`), **Swift Testing**.
- **SwiftData model designed for CloudKit from day one**: every property optional or defaulted, no `@Attribute(.unique)`, optional inverse relationships. Turning iCloud on later then needs no migration. The store lives in an **App Group** container so widgets can share it.
- **Local Swift packages** keep logic testable and separate from the UI:
  - `DesignSystem`: tokens and components
  - `HabitCore`: models, schedule engine, streak engine, stats math (pure Swift, heavily unit-tested)
  - `HealthService`: HealthKit wrapper (water write and delete, activity summary read, observers) behind a protocol, with a mock for previews and tests
  - `AppFeatures`: screens (Today list, Habit editor, Habit detail and stats, Settings)
- App target, plus later a widget extension that reuses `HabitCore`, `DesignSystem` and the intents.

### Proposed repo layout
```
Habits.xcodeproj
Habits/                    app target (App entry, ModelContainer setup, Info.plist, entitlements)
Packages/DesignSystem/
Packages/HabitCore/        Models/, Scheduling/, Streaks/, Stats/  + Tests/
Packages/HealthService/
Packages/AppFeatures/      Today/, Editor/, Detail/, Settings/
HabitsWidgets/             (phase 7)
```

### Data model (SwiftData)
- **HabitGroup**: id, name, symbol, colorToken, sortOrder, isCollapsed, habits
- **Habit**: id, name, symbol, colorToken, sortOrder, group?, createdAt, archivedAt?, pausedRanges
  - `kind`: `.check` | `.counter(unit, dailyTarget, quickAddSteps, healthType: .dietaryWater?)` | `.activityRing(.move | .exercise | .stand)`
  - `schedule`: `.daily` | `.weekdays(Set<Weekday>)` | `.timesPerWeek(n)`
  - `streakGraceDays` (default 1), reminders (phase 7)
- **DrinkType**: id, name, symbol, hydrationPercent (0–100, counts toward the water goal), caffeineMgPerServing?, defaultAmount, sortOrder
- **HabitEntry**: id, habit, dayKey (`yyyy-MM-dd`), value, createdAt, source (`manual` / `health`), drinkType?, rawAmount?, healthSampleIDs (water and caffeine)
  - A check habit is complete when there is an entry for that day. A counter is complete when the sum of the day's values reaches the target. A ring habit is complete when the ring is closed.
  - Ring results are cached as daily entries, so history and stats work offline and quickly.

### Design system (iOS 26 / Liquid Glass)
- **Tokens:** semantic colors (habit palette from asset-catalog colors with light/dark/high-contrast variants), spacing scale, corner radii, typography mapped to Dynamic Type text styles, and motion and haptics (`sensoryFeedback`).
- **Components:** `HabitRow` (icon, title, subtitle with streak and progress, trailing control), `CompletionButton`, `CounterControl`, `ProgressRing` (also used for Watch rings), `GroupHeader`, `StatTile`, `EmptyState`.
- Use system list and navigation chrome so Liquid Glass comes for free. Add `glassEffect` only on custom floating controls. Use SF Symbols throughout.
- Add a preview-based catalog screen (DEBUG only) to review all components.

### Key behaviors
- **One tap, on a button.** Only a trailing button in each row is the tap target (at least 44pt): a check circle for check habits, and "+" for counters, which adds the default quick-add amount. Each tap gives a haptic and an undo toast. Tapping the rest of the row opens the habit's detail screen. Long-pressing "+" opens the drink sheet (type plus amount) and today's entries. Ring rows show a progress ring with no button.
- **Rings.** `HKActivitySummaryQuery` for today and history. `HKObserverQuery` with background delivery on active energy, exercise minutes and stand hours triggers refreshes, which the app then writes into cached entries.
- **Drinks.** Each entry saves `HKQuantitySample(.dietaryWater)` = amount × hydration %, plus `.dietaryCaffeine` when the drink has caffeine. The sample UUIDs are stored on the entry so deleting it removes them from Health too. Water goal progress uses the hydrated amount.
- **Daily score engine** (pure, in `HabitCore/Scoring`):
  - **Completion, 80 pts.** Credit for the day's scheduled habits divided by how many were scheduled. A check scores 0 or 1. A counter scores progress toward its target, capped at 1. A ring scores whether it closed. A habit can carry a weight (default 1).
  - **N-per-week habits** count only as credit on days you do them, and never as a miss on a given day. The exception is a "must-do" day, when the days left in the week equal the completions still needed; then it joins the denominator.
  - **Streaks kept alive, 20 pts.** The share of habits with a running streak (≥2) that are still alive at the end of the day.
  - Days with nothing scheduled show "—". Paused habits are left out. The weights live in one struct so the formula can be tuned.
- **Schedule engine** (pure): `isScheduled(habit, day)`, `weekProgress(habit, week)`.
- **Streak engine** (pure): walks scheduled days or weeks backwards, applies grace days and pauses, and returns current and best streak.
- **Stats** (Swift Charts): completion rate (7/30/90 days, all time), a month calendar heatmap per habit, water intake trend against target, ring closure history, and a summary across all habits.

---

## Phased plan
| Phase | Scope | Done when |
|---|---|---|
| 0 | Swift packages and sources written here. On your Mac: create the Xcode 26 app project in Xcode (a hand-written `.pbxproj` is fragile), add the local packages, set entitlements (HealthKit, App Group, iCloud/CloudKit container), swift-format, README | App launches to an empty list on device |
| 1 | Models, Today list grouped by `HabitGroup`, one-tap check, add/edit/archive/reorder habits and groups, undo | Daily check habits usable end to end |
| 2 | Schedule engine plus N-per-week UI ("2/3 this week"), day-boundary setting, editing past days | Engine unit tests pass |
| 3 | Counter habits, drink types, quick-add plus drink/amount sheet, HealthKit write and delete (water, caffeine) | Drinks show in the Health app and deletes sync |
| 4 | Activity-ring habits (read, observe, cache) | Rings complete automatically on a real device |
| 5 | Streak engine with grace days and pauses, daily score engine, score in the Today header, detail screen, Swift Charts stats (score calendar and trend) | Streak and score tests pass |
| 6 | Turn on CloudKit sync, JSON/CSV export and import, automatic iCloud Drive JSON snapshot, read-only MCP server in `mcp/` | Data syncs between two devices; Claude can query habits through the MCP |
| 7 | App Intents; Home Screen widgets (today's list with interactive check buttons, water progress with "+", rings, score); Lock Screen widgets (circular score, water or rings gauge, rectangular next habits, inline score); StandBy; Control Center "Log water" control | Complete a habit from a widget; Lock Screen gauges update |
| 8 | Local notifications per habit (time-based, plus "behind on water by 3 pm") with "Complete" and "Log water" actions | Act on a habit from a notification |
| Later | watchOS app, Live Activity for the water goal, Siri phrases | Not in v1 |

---

## Verification
- **Unit tests (Swift Testing) in `HabitCore`:** schedule matching (weekdays, N per week, week boundaries by locale), streak rules (single miss forgiven, two consecutive misses reset, pauses, current week not yet failed), day-boundary and time-zone cases, counter completion math. Run with `swift test` in `Packages/HabitCore` on your Mac (it stays Foundation-only, so it builds without a simulator).
- **SwiftUI previews** with the mock `HealthService` and an in-memory `ModelContainer` for every screen and component.
- **On device (your Mac + iPhone + Watch):** grant HealthKit, log water and confirm it appears in Health then delete it; close a ring and watch the row complete; check that widgets and notification actions complete habits; check iCloud sync between two devices.
- **Accessibility pass** with the Accessibility Inspector at the largest Dynamic Type sizes.

- **Score tests:** all done gives 100, partial counter credit, N-per-week must-do day, empty day gives "—".
- **MCP**, tested in two places:
  1. **Here, in this cloud container (development):** automated tests start the server over stdio, point it at a checked-in sample snapshot (`mcp/fixtures/snapshot.json`), and call each tool. No Apple hardware needed.
  2. **On your Mac (real use):** the app's snapshot syncs through iCloud Drive to `~/Library/Mobile Documents/iCloud~<bundle-id>/Documents/habits-snapshot.json`. You register the server as a stdio MCP server in Claude Desktop or Claude Code on that Mac (`node mcp/dist/index.js --snapshot <path>`), log a habit on your phone, and ask Claude about it.
  - Limit: a stdio server on your Mac only serves Claude on that Mac, not claude.ai on the web or phone. Reaching it from anywhere would need a hosted remote MCP server (for example one reading CloudKit Web Services), which is a later option and not in v1.
