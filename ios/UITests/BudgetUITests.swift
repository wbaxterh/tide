import XCTest

/// C-21: validation, correction and reset in the native budget form.
final class BudgetUITests: XCTestCase {
    // C-22, C-23, L-02: inspect the accessible screen in both appearances.
    func testBudgetThemesAndEmptyHistory() {
        continueAfterFailure = false
        let app = XCUIApplication()
        defer { XCUIDevice.shared.appearance = .light }
        for dark in [false, true] {
            XCUIDevice.shared.appearance = dark ? .dark : .light
            app.launchArguments = ["-tide.reset", "YES"]
            app.launch()
            XCTAssertTrue(app.buttons["Recent saves"].waitForExistence(timeout: 30))
            app.buttons["Recent saves"].tap()
            XCTAssertTrue(app.staticTexts["No saves yet"].waitForExistence(timeout: 5))
            app.buttons["Back to budget"].tap()
            let theme = app.buttons[dark ? "Plum" : "Ocean"]
            XCTAssertTrue(theme.waitForExistence(timeout: 5))
            theme.tap()
            XCTAssertTrue(app.staticTexts["Current spending limit"].exists)
            let limit = app.textFields["Monthly limit"]
            limit.tap()
            limit.typeText("x")
            app.buttons["Save"].tap()
            XCTAssertTrue(app.staticTexts["Budget not saved"].waitForExistence(timeout: 5))
            XCTAssertTrue(app.staticTexts["Unsaved changes"].exists)
            XCTAssertTrue(app.buttons["Reset"].isEnabled)
            app.terminate()
        }
    }

    func testBudget() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        let limit = app.textFields["Monthly limit"]
        XCTAssertTrue(limit.waitForExistence(timeout: 30))
        let end = limit.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5))
        end.tap()
        limit.typeText("x")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["Use digits only."].waitForExistence(timeout: 5))
        XCTAssertTrue(app.staticTexts["$450"].exists)
        end.tap()
        limit.typeText(XCUIKeyboardKey.delete.rawValue + "0")
        app.buttons["Save"].tap()
        XCTAssertTrue(app.staticTexts["$4500"].waitForExistence(timeout: 5))
        end.tap()
        limit.typeText("9")
        XCTAssertEqual(limit.value as? String, "45009")
        app.buttons["Reset"].tap()
        app.alerts.buttons["Discard"].tap()
        // The alert can return from tap before SwiftUI publishes the restored draft.
        let restored = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value == %@", "4500"), object: limit)
        XCTAssertEqual(XCTWaiter.wait(for: [restored], timeout: 5), .completed)
        XCTAssertEqual(limit.value as? String, "4500")
        XCTAssertFalse(app.buttons["Reset"].isEnabled)
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["$4500"].waitForExistence(timeout: 10))
        app.buttons["Recent saves"].tap()
        app.buttons["View Groceries"].tap()
        XCTAssertTrue(app.staticTexts["Saved budget"].waitForExistence(timeout: 5))
        let edge = app.coordinate(withNormalizedOffset: CGVector(dx: 0.02, dy: 0.5))
        edge.press(forDuration: 0.1, thenDragTo: app.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)))
        XCTAssertTrue(app.buttons["Back to budget"].waitForExistence(timeout: 5))
        app.buttons["Back to budget"].tap()
        XCTAssertEqual(limit.value as? String, "4500")
    }
}
