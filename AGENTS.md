# Agent instructions

Read this before changing code in this repository. It applies to every coding
agent and to people too.

## Every UI change comes with UI tests, on iOS and on the Mac

The iPhone app and the Mac app share their screens through
`Packages/AppFeatures`. A change made for one platform can break the other.
That happened once already: a Mac-only edit stopped the drink sheet opening
on iOS. So:

1. **Any change a user can see or touch needs a UI test**, in the same
   commit or pull request. That covers new or changed screens, rows, sheets,
   buttons, navigation, toolbars and menus, in `AppFeatures`,
   `DesignSystem`, `Habits/` or `HabitsMac/`. Fixing a UI bug counts: add a
   test that fails before the fix and passes after it.
2. **Test both platforms.** Add or update the test in `HabitsUITests` (iOS)
   **and** in `HabitsMacUITests` (macOS). The two files hold matching tests
   with matching names; keep them in step. A screen that exists on one platform
   only, such as the Mac menu bar checklist, needs a test on that platform
   only. Say so in the commit message.
3. **Run the suites before you finish**, and report the results:

   ```bash
   # iPhone
   xcodebuild test -project Habits.xcodeproj -scheme Habits \
     -destination 'platform=iOS Simulator,name=iPhone 17,OS=27.0'
   # iPad (the app runs there in iPhone compatibility mode)
   xcodebuild test -project Habits.xcodeproj -scheme Habits \
     -destination 'platform=iOS Simulator,name=iPad Pro 11-inch (M5),OS=27.0'
   # Mac (it takes over the mouse and keyboard while it runs)
   xcodebuild test -project Habits.xcodeproj -scheme HabitsMac -destination 'platform=macOS'
   ```

   Each suite takes one to two minutes.

   If a suite can't run (no simulator, signing), say so plainly. Never call the work done on untested UI.
4. **Don't weaken a test to make it pass.** If a test fails, fix the app, or
   change the test only when the behavior was meant to change, and say why.
5. **Build both apps** even for changes that look one-sided. A shared-code
   change must build for `Habits` (iOS) and `HabitsMac` (macOS), and the build
   must add no new warnings. A compiler warning ("function call causes an
   infinite recursion") flagged the drink sheet bug before anyone saw it.

## How the UI tests work

- Tests launch the app with `-UITesting` (Debug builds only, see
  `Habits/HabitsApp.swift`). The app then clears its saved settings and opens
  a fresh in-memory store filled with `SampleData` (the preview data in
  `Packages/AppFeatures/Sources/AppFeatures/Support/PreviewData.swift`). It
  uses no iCloud and no Health, so every run starts the same and no
  permission sheet gets in the way.
- Sample data: Morning (Meditate, not done today; Read 20 minutes), Health
  (Water, a drink habit at 24 of 64 oz; Lift; Close rings) and Floss. If you
  change the sample data, update the tests that rely on it.
- Find elements by their accessibility labels first, because those are what
  VoiceOver users hear. Add `.accessibilityIdentifier(...)` only where a
  label isn't stable or unique, for example the drink sheet's
  `quickDrink.log` button.
- Pin the language and region with `-AppleLanguages (en)` and
  `-AppleLocale en_US`, so amounts read in ounces.
- The Mac app has the same `-UITesting` mode (`HabitsMac/HabitsMacApp.swift`).
  XCUITest can't open a menu bar extra, so `-UITesting
  -UITestingMenuBarChecklist` shows the menu bar checklist in the main window
  for tests. A change to `MenuBarChecklist` is tested that way.
- On the Mac, static text keeps its words in `value`, not `label`, so the Mac
  tests match either. Mac controls are `click()`ed, not `tap()`ped.
- Keep every control reachable by VoiceOver on both platforms. On the Mac a
  `NavigationLink` row turns into one big button and hides the check mark and
  "+" inside it, so Today's Mac rows open their detail on click instead. If a
  test can't find a control, fix the app's accessibility rather than clicking
  at a coordinate.

## Other conventions

- iOS-only SwiftUI APIs go behind the wrappers in
  `Packages/AppFeatures/Sources/AppFeatures/Support/Platform.swift`. On iOS
  each wrapper must do exactly what the original call did.
- Dependencies only flow downward: `AppFeatures` → `DesignSystem`,
  `HabitStore` → `HealthService` → `HabitCore`.
