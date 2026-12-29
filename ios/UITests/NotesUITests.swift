import XCTest

/// C-24 and D-24: edit through SwiftUI, then read the saved collection on fresh launches.
final class NotesUITests: XCTestCase {
    func testFilteredEditsSurviveRestart() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        let name = app.textFields["Name"]
        func tap(_ label: String) {
            let button = app.buttons[label]
            XCTAssertTrue(button.waitForExistence(timeout: 10), label)
            button.tap()
        }
        func append(_ text: String) {
            XCTAssertTrue(name.waitForExistence(timeout: 5))
            name.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
            name.typeText(text)
        }
        func restart() {
            app.terminate()
            app.launchArguments = []
            app.launch()
            XCTAssertTrue(app.buttons["Work only"].waitForExistence(timeout: 30))
            XCTAssertTrue(app.buttons["Work only"].isSelected)
        }

        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        XCTAssertTrue(app.buttons["New"].waitForExistence(timeout: 30))
        tap("New")
        tap("Save")
        XCTAssertTrue(app.staticTexts["Enter a name"].waitForExistence(timeout: 5))
        append("Plan")
        tap("Home")
        XCTAssertTrue(app.buttons["Home"].isSelected)
        tap("Save")
        tap("New")
        append("Plan")
        tap("Save")
        XCTAssertTrue(app.staticTexts["Name taken"].waitForExistence(timeout: 5))
        append("A")
        tap("Save")
        tap("Edit PlanA")
        append("X")
        tap("Home")
        tap("Cancel")
        tap("Edit PlanA")
        XCTAssertTrue(app.buttons["Work"].isSelected)
        append("B")
        tap("Save")
        XCTAssertTrue(app.buttons["Edit PlanAB"].waitForExistence(timeout: 5))

        restart()
        XCTAssertTrue(app.buttons["Edit PlanAB"].exists)
        XCTAssertFalse(app.buttons["Edit Plan"].exists)
        tap("All notes")
        XCTAssertTrue(app.buttons["Edit Plan"].waitForExistence(timeout: 5))
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Edit '")).allElementsBoundByIndex.map(\.label), ["Edit Plan", "Edit PlanAB"])
        try app.performAccessibilityAudit()
        tap("Delete PlanAB")
        XCTAssertTrue(app.buttons["Delete PlanAB"].waitForNonExistence(timeout: 5))
        restart()
        tap("All notes")
        XCTAssertTrue(app.buttons["Edit Plan"].waitForExistence(timeout: 5))
        XCTAssertFalse(app.buttons["Edit PlanAB"].exists)
        tap("Edit Plan")
        XCTAssertTrue(app.buttons["Home"].isSelected)
    }
}
