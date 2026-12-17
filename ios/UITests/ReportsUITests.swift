import XCTest

final class ReportsUITests: XCTestCase {
    func testRetryRefreshAndCancel() {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.staticTexts["HTTP 503"].waitForExistence(timeout: 20))
        app.buttons["Retry"].tap()
        XCTAssertTrue(app.staticTexts["No reports today"].waitForExistence(timeout: 10))
        app.buttons["Refresh"].tap()
        XCTAssertTrue(app.staticTexts["2 to 3 ft"].waitForExistence(timeout: 10))
        app.buttons["Refresh"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].tap()
        app.buttons["Load"].tap()
        XCTAssertTrue(app.staticTexts["3 to 4 ft"].waitForExistence(timeout: 10))
    }
}
