import XCTest

/// Presses the real buttons in the Simulator, found the way a screen reader finds them.
/// scripts/ios-touch.sh runs this. It is the iOS proof that touch reaches the core.
final class SudokuUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func seconds(_ app: XCUIApplication) -> Int {
        let clock = app.staticTexts.matching(NSPredicate(format: "label MATCHES %@", "[0-9]+:[0-9][0-9]")).firstMatch
        XCTAssertTrue(clock.waitForExistence(timeout: 10), "the game clock should be on screen")
        let parts = clock.label.split(separator: ":").compactMap { Int($0) }
        return parts[0] * 60 + parts[1]
    }

    func testAFingerPlaysAndTheClockStopsInTheBackground() {
        let app = XCUIApplication()
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["41 to go"].waitForExistence(timeout: 30), "an Easy game starts with 41 to go")

        // Every square is a button that says where it is and what it holds.
        XCTAssertTrue(app.buttons["Row 1, column 2, 2, given"].exists)
        app.buttons["Row 1, column 1, empty"].tap()
        XCTAssertTrue(app.buttons["Row 1, column 1, empty, selected"].waitForExistence(timeout: 5))
        app.buttons["7, 6 left"].tap()
        XCTAssertTrue(app.staticTexts["40 to go"].waitForExistence(timeout: 5), "a touch on the pad should place the digit")
        XCTAssertTrue(app.buttons["Row 1, column 1, 7, selected"].exists)
        XCTAssertTrue(app.buttons["7, 5 left"].exists)

        app.buttons["Undo"].tap()
        XCTAssertTrue(app.staticTexts["41 to go"].waitForExistence(timeout: 5), "undo should take the digit back")

        let first = seconds(app)
        sleep(3)
        let running = seconds(app)
        XCTAssertGreaterThan(running, first, "the clock should tick while the app is in front")

        XCUIDevice.shared.press(.home)
        sleep(8)
        app.activate()
        let resumed = seconds(app)
        XCTAssertLessThanOrEqual(resumed - running, 4, "the clock should stop in the background: it gained \(resumed - running)s in 8s away")
    }
}
