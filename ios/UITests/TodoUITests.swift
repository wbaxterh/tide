import XCTest

/// Reads the to-do list, examples/todo, off the Simulator. Its list fills: the screen is
/// fixed and the list is the part that scrolls. It needs the to-do list's core in the app:
/// scripts/ios-build.sh todo, then scripts/ios-touch.sh todo.
final class TodoUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    func testTheListScrollsAndTheScreenStaysPut() throws {
        let items = 16
        let app = XCUIApplication()
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        let count = app.staticTexts.matching(NSPredicate(format: "label ENDSWITH %@", " left")).firstMatch
        XCTAssertTrue(count.waitForExistence(timeout: 30), "the to-do list should be on screen")
        XCTAssertEqual(count.label, "0 left")
        let clear = app.buttons["Clear done"]
        // Where the count starts. Its width follows its words, so its whole frame would not do.
        let countAt = count.frame.origin
        let clearAt = clear.frame
        XCTAssertGreaterThan(clearAt.maxY, app.frame.height - 120, "with an empty list that fills, Clear done is at the foot of the screen")
        print("TideTodo: with nothing in it, the list fills the screen and Clear done sits at the foot")

        let draft = app.textFields.firstMatch
        draft.tap()
        for number in 1...items {
            draft.typeText("Task\(number)")
            app.buttons["Add"].tap()
        }
        draft.typeText("\n") // return puts the keyboard away
        XCTAssertTrue(app.staticTexts["\(items) left"].waitForExistence(timeout: 5), "every item typed was added")
        XCTAssertEqual(count.frame.origin, countAt, "the count did not move")
        XCTAssertEqual(clear.frame, clearAt, "Clear done did not move: the screen did not grow")
        let first = app.switches["Task1"]
        let last = app.switches["Task\(items)"]
        XCTAssertTrue(first.isHittable, "the first item is at the top of the list")
        XCTAssertFalse(last.isHittable, "the last item is below what the list has room for")
        print("TideTodo: \(items) items are more than the list has room for, and Clear done is where it was")

        // Drag in the list's margin, from its foot to its head. A drag that starts on a switch
        // is the switch's own, and the switches are in the middle, where a swipe would start.
        let corner = app.coordinate(withNormalizedOffset: .zero)
        let foot = corner.withOffset(CGVector(dx: 30, dy: clearAt.minY - 30))
        let head = corner.withOffset(CGVector(dx: 30, dy: draft.frame.maxY + 30))
        for _ in 0..<8 where !last.isHittable {
            foot.press(forDuration: 0.05, thenDragTo: head)
        }
        if !last.isHittable {
            print("TideTodo: after dragging, the first item is at \(first.frame), the last at \(last.frame), Clear done at \(clearAt)")
        }
        XCTAssertTrue(last.isHittable, "scrolling the list reaches the last item")
        XCTAssertLessThanOrEqual(last.frame.maxY, clearAt.minY + 1, "the last item is above Clear done, not under it")
        XCTAssertFalse(first.isHittable, "the first item scrolled out of view")
        XCTAssertEqual(count.frame.origin, countAt, "the count stayed where it was")
        XCTAssertEqual(clear.frame, clearAt, "Clear done stayed where it was")
        print("TideTodo: scrolling the list reached the last item, and the count and Clear done stayed put")

        last.tap()
        XCTAssertTrue(app.staticTexts["\(items - 1) left"].waitForExistence(timeout: 5), "a switch in the scrolled list reaches the core")
        clear.tap()
        XCTAssertFalse(last.waitForExistence(timeout: 2), "Clear done takes the finished item away")
        print("TideTodo: a switch in the scrolled list reached the core, and Clear done took the item away")
        XCTAssertEqual(try tideAudit(app, "to-do list, scrolled"), 0, "accessibility findings, see the lines marked TideAudit")
    }
}
