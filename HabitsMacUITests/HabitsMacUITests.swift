import XCTest

/// The Mac app's versions of the iOS UI tests in HabitsUITests, plus the menu
/// bar checklist. Each test launches the app with `-UITesting`, which clears
/// the app's saved settings and opens a fresh in-memory store filled with the
/// preview sample data (no iCloud), so every run starts the same, on Today:
///
/// - Morning: Meditate (not done today), Read 20 minutes
/// - Health: Water (a drink habit, 24 of 64 oz today), Lift, Close rings
/// - Office (area Work): Plan the day (not done today)
/// - Other: Floss
///
/// Every group but Office is in the Personal area.
@MainActor
final class HabitsMacUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
    }

    override func tearDown() async throws {
        app?.terminate()
        app = nil
    }

    private func launch(_ extraArguments: [String] = []) {
        app = XCUIApplication()
        app.launchArguments = [
            // Pin the language and units so labels and amounts are predictable.
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            // Keep bare flags last. macOS reads launch arguments as "-key value"
            // pairs, so a bare flag placed first swallows "-AppleLanguages" and
            // leaves "(en)" to be opened as a document, with no window.
            // Must match `UITesting.argument` in HabitsMac/HabitsMacApp.swift.
            "-UITesting",
        ] + extraArguments
        app.launch()
        app.activate()
    }

    private func launchToday() {
        launch()
        XCTAssertTrue(app.buttons["Log a drink to Water"].waitForExistence(timeout: 15), "Today didn't appear")
    }

    // MARK: Tests

    /// "+" on a drink habit opens Log a Drink; logging the default 8 oz of
    /// Water takes the row from 24 to 32 of 64 oz.
    func testPlusOnDrinkHabitOpensLogADrinkAndLogs() {
        launchToday()
        let plus = app.buttons["Log a drink to Water"]
        XCTAssertEqual(plus.value as? String, "38 percent")

        plus.click()

        let log = app.buttons["quickDrink.log"]
        XCTAssertTrue(log.waitForExistence(timeout: 5), "The Log a Drink sheet didn't appear")
        XCTAssertTrue(app.staticTexts["Log a Drink"].exists || app.sheets.firstMatch.exists)
        app.buttons["Water"].firstMatch.click()
        XCTAssertEqual(log.label, "Log 8 oz Water")
        log.click()

        XCTAssertTrue(log.waitForNonExistence(timeout: 5), "The sheet didn't close after logging")
        XCTAssertTrue(waitForValue("50 percent", of: plus), "Water is \(plus.value ?? "nil"), not 50 percent")
        XCTAssertTrue(text(of: element(startingWith: "Water")).contains("32 of 64 oz"))
    }

    /// Typing an amount on the drink sheet's number pad logs that amount.
    func testDrinkSheetNumberPadLogsTypedAmount() {
        launchToday()
        let plus = app.buttons["Log a drink to Water"]
        plus.click()
        let log = app.buttons["quickDrink.log"]
        XCTAssertTrue(log.waitForExistence(timeout: 5), "The Log a Drink sheet didn't appear")
        app.buttons["Water"].firstMatch.click()

        app.buttons["1"].click()
        app.buttons["6"].click()
        XCTAssertEqual(log.label, "Log 16 oz Water")
        log.click()

        XCTAssertTrue(waitForValue("63 percent", of: plus), "Water is \(plus.value ?? "nil"), not 63 percent")
    }

    /// The check mark completes a check habit, and clicking again undoes it.
    func testTogglingCheckHabit() {
        launchToday()
        let check = app.buttons["Complete Meditate"]
        XCTAssertTrue(check.waitForExistence(timeout: 5), "Meditate's check mark isn't reachable")
        XCTAssertEqual(check.value as? String, "Not done")

        check.click()
        XCTAssertTrue(waitForValue("Done", of: check))

        check.click()
        XCTAssertTrue(waitForValue("Not done", of: check))
    }

    /// Clicking a row (not its control) opens the habit's detail screen.
    func testOpeningHabitDetail() {
        launchToday()
        element(startingWith: "Read 20 minutes").click()

        XCTAssertTrue(waitFor(app.windows.firstMatch, title: "Read 20 minutes"), "The detail screen didn't open")
        _ = element(startingWith: "", containing: "Best day streak")

        app.buttons["Back"].click()
        XCTAssertTrue(app.buttons["Log a drink to Water"].waitForExistence(timeout: 5), "Back didn't return to Today")
    }

    /// The Stats tab shows the stats screen with its range picker.
    func testSwitchingToStats() {
        launchToday()
        app.tabs["Stats"].click()

        XCTAssertTrue(waitFor(app.windows.firstMatch, title: "Stats"), "Stats didn't appear")
        XCTAssertTrue(app.radioGroups.firstMatch.waitForExistence(timeout: 5)
                      || app.segmentedControls.firstMatch.waitForExistence(timeout: 1), "No range picker")
        XCTAssertFalse(app.staticTexts["No stats yet"].exists)

        app.tabs["Today"].click()
        XCTAssertTrue(app.buttons["Log a drink to Water"].waitForExistence(timeout: 5))
    }

    /// The menu bar checklist: checking a habit off updates the score line.
    /// XCUITest can't open a menu bar extra, so `-UITestingMenuBarChecklist`
    /// shows the same view in the main window.
    func testMenuBarChecklistChecksHabitOff() {
        launch(["-UITestingMenuBarChecklist"])
        let check = app.buttons["Complete Meditate"]
        XCTAssertTrue(check.waitForExistence(timeout: 15), "The checklist didn't appear")
        let score = element(startingWith: "1 of 6 done")
        let before = text(of: score)

        check.click()

        XCTAssertTrue(waitForValue("Done", of: check))
        let after = element(startingWith: "2 of 6 done")
        XCTAssertNotEqual(text(of: after), before, "The score didn't change")
        XCTAssertTrue(app.staticTexts["Completed Meditate"].exists || app.buttons["Undo"].exists, "No undo after checking off")
    }

    /// The menu on Today's title shows only Work or only Personal habits,
    /// and All Habits brings everything back.
    func testFilteringTodayByArea() {
        launchToday()
        chooseArea("Work", from: "Today")
        XCTAssertTrue(waitFor(app.windows.firstMatch, title: "Work"), "The title didn't change to Work")
        XCTAssertTrue(app.buttons["Complete Plan the day"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Complete Meditate"].exists, "A personal habit showed under Work")

        chooseArea("Personal", from: "Work")
        XCTAssertTrue(waitFor(app.windows.firstMatch, title: "Personal"), "The title didn't change to Personal")
        XCTAssertTrue(app.buttons["Complete Meditate"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Complete Plan the day"].exists, "A work habit showed under Personal")

        chooseArea("All Habits", from: "Personal")
        XCTAssertTrue(waitFor(app.windows.firstMatch, title: "Today"), "The title didn't go back to Today")
        XCTAssertTrue(app.buttons["Complete Meditate"].waitForExistence(timeout: 5))
    }

    /// Edit Habits in the "+" menu switches to the edit list, and Done, which
    /// takes the place of "+", switches back.
    func testEditingFromAddMenu() {
        launchToday()
        startEditing()
        XCTAssertFalse(addMenu.exists, "Add stayed next to Done while editing")

        app.buttons["Done"].firstMatch.click()
        XCTAssertTrue(app.buttons["Edit Group"].firstMatch.waitForNonExistence(timeout: 5), "Done didn't leave the edit list")
        XCTAssertTrue(addMenu.waitForExistence(timeout: 5))
    }

    /// Setting a group's area in Edit Group moves its habits to that area.
    func testSettingGroupAreaInEditor() {
        launchToday()
        startEditing()
        let editGroup = app.buttons["Edit Group"].firstMatch // Morning, the first group
        XCTAssertTrue(editGroup.waitForExistence(timeout: 5))
        editGroup.click()
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 5), "Edit Group didn't open")

        let work = app.radioButtons["Work"]
        (work.exists ? work : app.buttons["Work"].firstMatch).click()
        save.click()
        XCTAssertTrue(save.waitForNonExistence(timeout: 5))
        app.buttons["Done"].firstMatch.click()

        chooseArea("Work", from: "Today")
        XCTAssertTrue(app.buttons["Complete Meditate"].waitForExistence(timeout: 5), "Morning's habits didn't move to Work")
        XCTAssertTrue(app.buttons["Complete Plan the day"].exists)
    }

    // MARK: Helpers

    private var addMenu: XCUIElement { app.windows.firstMatch.toolbars.menuButtons["Add"].firstMatch }

    /// Opens the "+" menu, picks Edit Habits and waits for the edit list.
    private func startEditing(file: StaticString = #filePath, line: UInt = #line) {
        addMenu.click()
        let edit = app.menuItems["Edit Habits"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "No Edit Habits in the Add menu", file: file, line: line)
        edit.click()
        XCTAssertTrue(app.buttons["Edit Group"].firstMatch.waitForExistence(timeout: 5), "The edit list didn't appear", file: file, line: line)
        XCTAssertTrue(app.buttons["Done"].firstMatch.exists, "No Done button while editing", file: file, line: line)
    }

    /// Opens the menu on the window's title, which reads `title`, and picks `area`.
    private func chooseArea(_ area: String, from title: String, file: StaticString = #filePath, line: UInt = #line) {
        let window = app.windows.firstMatch
        let titleMenu = window.descendants(matching: .any)
            .matching(NSPredicate(format: "elementType IN %@ AND (label == %@ OR value == %@ OR title == %@)",
                                  [XCUIElement.ElementType.popUpButton.rawValue,
                                   XCUIElement.ElementType.menuButton.rawValue,
                                   XCUIElement.ElementType.button.rawValue,
                                   XCUIElement.ElementType.staticText.rawValue],
                                  title, title, title))
            .firstMatch
        XCTAssertTrue(titleMenu.waitForExistence(timeout: 5), "No \(title) title menu", file: file, line: line)
        titleMenu.click()
        let item = app.menuItems[area].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "No \(area) in the title menu", file: file, line: line)
        item.click()
    }

    /// The first element whose text starts with `prefix` and contains `text`,
    /// such as a row's title (VoiceOver reads the title, streak and subtitle
    /// as one). Mac static text keeps its words in `value`, not `label`.
    private func element(startingWith prefix: String, containing text: String? = nil) -> XCUIElement {
        // Note: BEGINSWITH and CONTAINS "" never match, so skip empty parts.
        var format = prefix.isEmpty ? "TRUEPREDICATE" : "(label BEGINSWITH %@ OR value BEGINSWITH %@)"
        var arguments: [Any] = prefix.isEmpty ? [] : [prefix, prefix]
        if let text {
            format += " AND (label CONTAINS %@ OR value CONTAINS %@)"
            arguments += [text, text]
        }
        let match = app.descendants(matching: .any)
            .matching(NSPredicate(format: format, argumentArray: arguments))
            .firstMatch
        XCTAssertTrue(match.waitForExistence(timeout: 5), "No element reading \(prefix)…\(text ?? "")")
        return match
    }

    /// What VoiceOver reads for `element`: its label, else its value.
    private func text(of element: XCUIElement) -> String {
        element.label.isEmpty ? (element.value as? String ?? "") : element.label
    }

    private func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        wait(NSPredicate(format: "value == %@", value), on: element, timeout: timeout)
    }

    private func waitFor(_ window: XCUIElement, title: String, timeout: TimeInterval = 5) -> Bool {
        wait(NSPredicate(format: "title == %@", title), on: window, timeout: timeout)
    }

    private func wait(_ predicate: NSPredicate, on element: XCUIElement, timeout: TimeInterval) -> Bool {
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
