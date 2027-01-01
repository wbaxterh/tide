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
        let chosen = NSPredicate(format: "label == %@ AND isSelected == true", "Row 1, column 1, empty")
        XCTAssertTrue(app.buttons.matching(chosen).firstMatch.waitForExistence(timeout: 5), "a tapped square is selected")
        app.buttons["7, 6 left"].tap()
        XCTAssertTrue(app.staticTexts["40 to go"].waitForExistence(timeout: 5), "a touch on the pad should place the digit")
        XCTAssertTrue(app.buttons["Row 1, column 1, 7"].isSelected)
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

    func testNewDealsAfterRestartAreDifferent() {
        let app = XCUIApplication()
        func board() -> Set<String> {
            let squares = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Row "))
            let labels = Set(squares.allElementsBoundByIndex.map(\.label))
            XCTAssertEqual(labels.count, 81)
            return labels
        }
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["41 to go"].waitForExistence(timeout: 30))
        let first = board()
        app.buttons["Hard"].tap()
        XCTAssertTrue(app.staticTexts["53 to go"].waitForExistence(timeout: 10))
        let hard = board()
        app.terminate()
        app.launchArguments = []
        app.launch()
        XCTAssertTrue(app.staticTexts["53 to go"].waitForExistence(timeout: 30))
        XCTAssertEqual(board(), hard)
        app.buttons["New game"].tap()
        XCTAssertNotEqual(board(), hard)
        app.buttons["Easy"].tap()
        XCTAssertTrue(app.staticTexts["41 to go"].waitForExistence(timeout: 10))
        XCTAssertNotEqual(board(), first)
    }

    /// The pad button for a digit. Its label also says how many are left, which changes.
    private func pad(_ app: XCUIApplication, _ digit: Int) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "\(digit), ")).firstMatch
    }

    func testTheGamePassesTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["41 to go"].waitForExistence(timeout: 30), "an Easy game starts with 41 to go")
        XCTAssertTrue(app.staticTexts["Sudoku"].firstMatch.exists)
        XCTAssertTrue(app.buttons["Easy"].isSelected, "the level in play is the selected one")
        XCTAssertFalse(app.buttons["Hard"].isSelected)
        XCTAssertFalse(app.buttons["Undo"].isEnabled, "with nothing to undo, Undo is disabled")
        var findings = try tideAudit(app, "first screen")

        // Every state a square can be in: selected, clashing, the player's own digit, notes.
        app.buttons["Row 1, column 1, empty"].tap()
        pad(app, 2).tap() // row 1 already holds a 2, so this clashes
        XCTAssertTrue(app.buttons["Row 1, column 1, 2, clashes"].isSelected)
        XCTAssertFalse(app.buttons["Undo"].isEnabled)
        app.buttons["Row 1, column 3, empty"].tap()
        pad(app, 5).tap()
        app.buttons["Row 1, column 5, empty"].tap()
        app.buttons["Notes off"].tap()
        pad(app, 3).tap()
        pad(app, 8).tap()
        app.buttons["Row 1, column 1, empty"].tap()
        XCTAssertTrue(app.buttons["Row 1, column 1, empty"].isSelected)
        XCTAssertTrue(app.buttons["Undo"].isEnabled, "after a move, Undo is enabled")
        findings += try tideAudit(app, "a game in play")

        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        sleep(2)
        findings += try tideAudit(app, "a game in play, dark")
        XCTAssertEqual(findings, 0, "accessibility findings, see the lines marked TideAudit")
    }
}
