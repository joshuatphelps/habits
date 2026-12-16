import XCTest

/// End-to-end checks of the iPhone app's main flows. Each test launches the
/// app with `-UITesting`, which clears the app's saved settings and opens a
/// fresh in-memory store filled with the preview sample data (no iCloud, no
/// Health), so every run starts the same, on Today:
///
/// - Morning: Meditate (not done today), Read 20 minutes
/// - Health: Water (a drink habit, 24 of 64 oz today), Lift, Close rings
/// - Office (area Work): Plan the day (not done today)
/// - Other: Floss
///
/// Every group but Office is in the Personal area.
@MainActor
final class HabitsUITests: XCTestCase {
    private var app: XCUIApplication!

    override func setUp() async throws {
        continueAfterFailure = false
        app = XCUIApplication()
        app.launchArguments = [
            // Pin the language and units so labels and amounts are predictable.
            "-AppleLanguages", "(en)",
            "-AppleLocale", "en_US",
            // Keep bare flags last. macOS reads launch arguments as "-key value"
            // pairs, so a bare flag placed first swallows "-AppleLanguages" and
            // leaves "(en)" to be opened as a document, with no window.
            // Must match `UITesting.argument` in Habits/HabitsApp.swift.
            "-UITesting",
        ]
        app.launch()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 15), "Today didn't appear")
    }

    override func tearDown() async throws {
        app.terminate()
        app = nil
    }

    // MARK: Tests

    /// "+" on a drink habit opens Log a Drink; logging the default 8 oz of
    /// Water takes the row from 24 to 32 of 64 oz.
    func testPlusOnDrinkHabitOpensLogADrinkAndLogs() {
        let plus = app.buttons["Log a drink to Water"]
        scrollTo(plus)
        XCTAssertEqual(plus.value as? String, "38 percent")

        plus.tap()

        let sheetTitle = app.navigationBars["Log a Drink"]
        XCTAssertTrue(sheetTitle.waitForExistence(timeout: 5), "The Log a Drink sheet didn't appear")
        app.buttons["Water"].firstMatch.tap()

        let log = app.buttons["quickDrink.log"]
        XCTAssertTrue(log.waitForExistence(timeout: 2))
        XCTAssertEqual(log.label, "Log 8 oz Water")
        log.tap()

        XCTAssertTrue(sheetTitle.waitForNonExistence(timeout: 5), "The sheet didn't close after logging")
        XCTAssertTrue(waitForValue("50 percent", of: plus), "Water is \(plus.value ?? "nil"), not 50 percent")
        XCTAssertTrue(element(startingWith: "Water").label.contains("32 of 64 oz"))
    }

    /// Typing an amount on the drink sheet's number pad logs that amount.
    func testDrinkSheetNumberPadLogsTypedAmount() {
        let plus = app.buttons["Log a drink to Water"]
        scrollTo(plus)
        plus.tap()
        XCTAssertTrue(app.navigationBars["Log a Drink"].waitForExistence(timeout: 5))
        app.buttons["Water"].firstMatch.tap()

        app.buttons["1"].tap()
        app.buttons["6"].tap()
        let log = app.buttons["quickDrink.log"]
        XCTAssertEqual(log.label, "Log 16 oz Water")
        log.tap()

        XCTAssertTrue(waitForValue("63 percent", of: plus), "Water is \(plus.value ?? "nil"), not 63 percent")
    }

    /// The check mark completes a check habit, and tapping again undoes it.
    func testTogglingCheckHabit() {
        let check = app.buttons["Complete Meditate"]
        XCTAssertTrue(check.waitForExistence(timeout: 5))
        XCTAssertEqual(check.value as? String, "Not done")

        check.tap()
        XCTAssertTrue(waitForValue("Done", of: check))

        check.tap()
        XCTAssertTrue(waitForValue("Not done", of: check))
    }

    /// Tapping a row (not its control) opens the habit's detail screen.
    func testOpeningHabitDetail() {
        element(startingWith: "Read 20 minutes").tap()

        XCTAssertTrue(app.navigationBars["Read 20 minutes"].waitForExistence(timeout: 5),
                      "The detail screen didn't open")
        XCTAssertTrue(app.staticTexts["Best day streak"].exists)

        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))
    }

    /// The Stats tab shows the stats screen with its range picker.
    func testSwitchingToStats() {
        app.tabBars.buttons["Stats"].tap()

        XCTAssertTrue(app.navigationBars["Stats"].waitForExistence(timeout: 5), "Stats didn't appear")
        XCTAssertTrue(app.segmentedControls.firstMatch.waitForExistence(timeout: 5), "No range picker")
        XCTAssertFalse(app.staticTexts["No stats yet"].exists)

        app.tabBars.buttons["Today"].tap()
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5))
    }

    /// The menu on Today's title shows only Work or only Personal habits,
    /// and All Habits brings everything back.
    func testFilteringTodayByArea() {
        chooseArea("Work", from: "Today")
        XCTAssertTrue(app.navigationBars["Work"].waitForExistence(timeout: 5), "The title didn't change to Work")
        XCTAssertTrue(app.buttons["Complete Plan the day"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Complete Meditate"].exists, "A personal habit showed under Work")

        chooseArea("Personal", from: "Work")
        XCTAssertTrue(app.navigationBars["Personal"].waitForExistence(timeout: 5), "The title didn't change to Personal")
        XCTAssertTrue(app.buttons["Complete Meditate"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Complete Plan the day"].exists, "A work habit showed under Personal")

        chooseArea("All Habits", from: "Personal")
        XCTAssertTrue(app.navigationBars["Today"].waitForExistence(timeout: 5), "The title didn't go back to Today")
        XCTAssertTrue(app.buttons["Complete Meditate"].waitForExistence(timeout: 5))
    }

    /// Edit Habits in the "+" menu switches to the edit list, and Done, which
    /// takes the place of "+", switches back.
    func testEditingFromAddMenu() {
        let bar = app.navigationBars["Today"]
        startEditing()
        XCTAssertFalse(bar.buttons["Add"].exists, "Add stayed next to Done while editing")

        bar.buttons["Done"].tap()
        XCTAssertTrue(app.buttons["Edit Group"].firstMatch.waitForNonExistence(timeout: 5), "Done didn't leave the edit list")
        XCTAssertTrue(bar.buttons["Add"].waitForExistence(timeout: 5))
    }

    /// Setting a group's area in Edit Group moves its habits to that area.
    func testSettingGroupAreaInEditor() {
        startEditing()
        let editGroup = app.buttons["Edit Group"].firstMatch // Morning, the first group
        XCTAssertTrue(editGroup.waitForExistence(timeout: 5))
        editGroup.tap()
        XCTAssertTrue(app.navigationBars["Edit Group"].waitForExistence(timeout: 5), "Edit Group didn't open")

        app.buttons["Work"].firstMatch.tap()
        app.navigationBars["Edit Group"].buttons["Save"].tap()
        XCTAssertTrue(app.navigationBars["Edit Group"].waitForNonExistence(timeout: 5))
        app.navigationBars["Today"].buttons["Done"].tap()

        chooseArea("Work", from: "Today")
        XCTAssertTrue(app.buttons["Complete Meditate"].waitForExistence(timeout: 5), "Morning's habits didn't move to Work")
        XCTAssertTrue(app.buttons["Complete Plan the day"].exists)
    }

    // MARK: Helpers

    /// Opens the "+" menu, picks Edit Habits and waits for the edit list.
    private func startEditing(file: StaticString = #filePath, line: UInt = #line) {
        app.navigationBars["Today"].buttons["Add"].tap()
        let edit = app.buttons["Edit Habits"].firstMatch
        XCTAssertTrue(edit.waitForExistence(timeout: 5), "No Edit Habits in the Add menu", file: file, line: line)
        edit.tap()
        XCTAssertTrue(app.buttons["Edit Group"].firstMatch.waitForExistence(timeout: 5), "The edit list didn't appear", file: file, line: line)
        XCTAssertTrue(app.navigationBars["Today"].buttons["Done"].exists, "No Done button while editing", file: file, line: line)
    }

    /// Opens the menu on Today's title, which reads `title`, and picks `area`.
    private func chooseArea(_ area: String, from title: String, file: StaticString = #filePath, line: UInt = #line) {
        let bar = app.navigationBars[title]
        XCTAssertTrue(bar.waitForExistence(timeout: 5), "No \(title) title", file: file, line: line)
        let menu = bar.buttons[title].firstMatch
        XCTAssertTrue(menu.waitForExistence(timeout: 5), "The \(title) title has no menu", file: file, line: line)
        menu.tap()
        let item = app.buttons[area].firstMatch
        XCTAssertTrue(item.waitForExistence(timeout: 5), "No \(area) in the title menu", file: file, line: line)
        item.tap()
    }

    /// The first element whose label starts with `prefix`, such as a row's
    /// title (VoiceOver reads the title, streak and subtitle as one).
    private func element(startingWith prefix: String) -> XCUIElement {
        let match = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label BEGINSWITH %@", prefix))
            .firstMatch
        scrollTo(match)
        return match
    }

    /// Scrolls the Today list until `element` is on screen.
    private func scrollTo(_ element: XCUIElement, file: StaticString = #filePath, line: UInt = #line) {
        let list = app.collectionViews.firstMatch
        for _ in 0..<6 where !(element.exists && element.isHittable) {
            list.swipeUp()
        }
        XCTAssertTrue(element.waitForExistence(timeout: 2) && element.isHittable,
                      "Couldn't find \(element)", file: file, line: line)
    }

    private func waitForValue(_ value: String, of element: XCUIElement, timeout: TimeInterval = 5) -> Bool {
        let predicate = NSPredicate(format: "value == %@", value)
        let expectation = XCTNSPredicateExpectation(predicate: predicate, object: element)
        return XCTWaiter().wait(for: [expectation], timeout: timeout) == .completed
    }
}
