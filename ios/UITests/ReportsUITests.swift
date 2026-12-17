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
        for beach in ["Seal Beach", "Huntington Pier", "Newport"] {
            let photo = app.images.matching(NSPredicate(format: "label == %@", beach + " coastline")).firstMatch
            let state = beach == "Newport" ? NSPredicate(format: "value == 'View unavailable'")
                : NSPredicate(format: "value == nil OR value == ''")
            XCTAssertTrue(photo.waitForExistence(timeout: 10))
            let loaded = XCTNSPredicateExpectation(predicate: state, object: photo)
            XCTAssertEqual(XCTWaiter.wait(for: [loaded], timeout: 10), .completed)
        }
        app.buttons["Refresh"].tap()
        XCTAssertTrue(app.buttons["Cancel"].waitForExistence(timeout: 10))
        app.buttons["Cancel"].tap()
        app.buttons["Load"].tap()
        XCTAssertTrue(app.staticTexts["3 to 4 ft"].waitForExistence(timeout: 10))
    }
}
