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

    /// Apple's accessibility audit over what is on screen now (spec I-09). Every issue is
    /// printed. Returns how many are left after the one exemption.
    private func audit(_ app: XCUIApplication, _ what: String) throws -> Int {
        var found: [String] = []
        var exempt = 0
        var dimmed = 0
        // One pass for each kind of check. All of them in one pass ran out of Apple's time
        // limit on the first screen once every text had a text style to try at other sizes.
        let kinds: [(String, XCUIAccessibilityAuditType)] = [
            ("contrast", .contrast), ("element detection", .elementDetection), ("hit region", .hitRegion),
            ("description", .sufficientElementDescription), ("dynamic type", .dynamicType),
            ("clipped text", .textClipped), ("trait", .trait),
        ]
        for (kind, type) in kinds {
            do {
                try app.performAccessibilityAudit(for: type) { issue in
                    let label = issue.element?.label ?? ""
                    // The one exemption. The board and the digit pad are nine across, and nine
                    // targets of 44 points do not fit across a phone.
                    let nineAcross = label.range(of: "^(Row [1-9], column [1-9], |[1-9], -?[0-9] left$)", options: .regularExpression) != nil
                    if issue.auditType == .hitRegion && nineAcross {
                        exempt += 1
                    } else if issue.auditType == .contrast && issue.element?.isEnabled == false {
                        // A disabled control is dimmed on purpose. Contrast rules do not apply to it.
                        dimmed += 1
                    } else {
                        found.append("\(issue.compactDescription) [\(label)] \(issue.detailedDescription)")
                    }
                    return true
                }
            } catch {
                print("TideAudit: \(what): the \(kind) pass did not finish: \(error)")
                throw error
            }
        }
        print("TideAudit: \(what): \(found.count) findings, \(exempt) hit regions exempt as nine across, \(dimmed) disabled controls exempt from contrast")
        for line in found { print("TideAudit:   \(line)") }
        return found.count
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
        var findings = try audit(app, "first screen")

        // Every state a square can be in: selected, clashing, the player's own digit, notes.
        app.buttons["Row 1, column 1, empty"].tap()
        pad(app, 2).tap() // row 1 already holds a 2, so this clashes
        app.buttons["Row 1, column 3, empty"].tap()
        pad(app, 5).tap()
        app.buttons["Row 1, column 5, empty"].tap()
        app.buttons["Notes off"].tap()
        pad(app, 3).tap()
        pad(app, 8).tap()
        app.buttons["Row 1, column 1, 2, clashes"].tap()
        XCTAssertTrue(app.buttons["Row 1, column 1, 2, clashes"].isSelected)
        XCTAssertTrue(app.buttons["Undo"].isEnabled, "after a move, Undo is enabled")
        findings += try audit(app, "a game in play")

        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        sleep(2)
        findings += try audit(app, "a game in play, dark")
        XCTAssertEqual(findings, 0, "accessibility findings, see the lines marked TideAudit")
    }
}
