import XCTest

/// Reads the gallery of every component, examples/gallery, off the Simulator: what iOS
/// shows and says for each one, and that touching it reaches the core (spec C-02, C-03,
/// C-05, I-03, I-09, V-04). It needs the gallery's core in the app: scripts/ios-build.sh
/// gallery, then scripts/ios-touch.sh gallery.
final class GalleryUITests: XCTestCase {
    override func setUp() {
        continueAfterFailure = false
    }

    private func shown(_ app: XCUIApplication, _ text: String, _ why: String) {
        XCTAssertTrue(app.staticTexts[text].waitForExistence(timeout: 5), why)
    }

    func testEveryComponentShowsSaysAndReports() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Gallery"].waitForExistence(timeout: 30), "the gallery should be on screen")

        // Text: what is shown, and the words a screen reader is given in its place.
        for text in ["Plain text", "Muted text", "Accent text", "Danger text", "In the middle", "At the end"] {
            XCTAssertTrue(app.staticTexts[text].exists, "the text \(text) should be on screen")
        }
        XCTAssertTrue(app.staticTexts["3 of 9"].exists, "3/9 is read as 3 of 9")
        XCTAssertFalse(app.staticTexts["3/9"].exists, "and not as 3/9")
        print("TideGallery: seven texts are shown, and 3/9 is read as 3 of 9")

        // Button: a tap reaches the core, and disabled is a state the system reports.
        XCTAssertFalse(app.buttons["Clear"].isEnabled, "with nothing counted, Clear is disabled")
        app.buttons["Count"].tap()
        shown(app, "Tapped 1 times", "a tap on Count is counted")
        XCTAssertTrue(app.buttons["Clear"].isEnabled, "with something counted, Clear is enabled")
        app.buttons["Clear"].tap()
        shown(app, "Tapped 0 times", "Clear sets the count to 0")
        XCTAssertFalse(app.buttons["Clear"].isEnabled)
        print("TideGallery: a button counts, and Clear is disabled until there is something to clear")

        XCTAssertTrue(app.buttons["One"].isSelected, "One is the selected one at first")
        XCTAssertFalse(app.buttons["Two"].isSelected)
        app.buttons["Two"].tap()
        let two = NSPredicate(format: "label == %@ AND isSelected == true", "Two")
        XCTAssertTrue(app.buttons.matching(two).firstMatch.waitForExistence(timeout: 5), "a tap on Two selects it")
        XCTAssertFalse(app.buttons["One"].isSelected)
        print("TideGallery: the selected one of two buttons moved from One to Two")

        XCTAssertFalse(app.buttons["+1"].exists, "a button with spoken words is not known by its label")
        app.buttons["Add one"].tap()
        shown(app, "Tapped 1 times", "the button that says Add one counts")
        print("TideGallery: a button with spoken words says Add one, and still counts")

        // Field: typing reaches the core as the new value. A disabled field takes none.
        let name = app.textFields["Name"]
        XCTAssertTrue(name.exists, "the field is known by its label")
        XCTAssertLessThanOrEqual(app.staticTexts["Nobody yet"].frame.maxY, name.frame.minY)
        name.tap()
        name.typeText("W")
        let greeting = app.staticTexts["Hello, W"]
        XCTAssertTrue(greeting.waitForExistence(timeout: 5))
        XCTAssertLessThanOrEqual(name.frame.maxY, greeting.frame.minY)
        // I-07: a second input must reach the moved field without another tap.
        name.typeText("es")
        shown(app, "Hello, Wes", "what is typed reaches the core")
        XCTAssertEqual(name.value as? String, "Wes")
        XCTAssertTrue(name.isHittable, "the field being typed in stays in view above the keyboard")
        name.typeText("\n") // return puts the keyboard away
        let off = app.textFields["A field that is off"]
        XCTAssertTrue(off.exists)
        XCTAssertFalse(off.isEnabled, "the disabled field is reported as disabled")
        XCTAssertEqual(off.value as? String, "Set by the app")
        print("TideGallery: typing Wes reached the core, and the disabled field is reported as disabled")

        // Toggle: a switch reports its new value. A disabled one stays put.
        let wifi = app.switches["Wi-Fi"]
        XCTAssertEqual(wifi.value as? String, "0", "Wi-Fi starts off")
        wifi.tap()
        shown(app, "Wi-Fi is on", "a switch reports its new value")
        XCTAssertEqual(wifi.value as? String, "1")
        let locked = app.switches["Locked on"]
        XCTAssertFalse(locked.isEnabled, "the disabled toggle is reported as disabled")
        XCTAssertEqual(locked.value as? String, "1")
        print("TideGallery: a toggle switched Wi-Fi on, and the disabled one is reported as disabled")

        XCTAssertTrue(app.staticTexts["A wave"].exists, "an image is described")
        print("TideGallery: an image is described as A wave")
        // C-12: XCTest distinguishes a spinning activity indicator from a bar.
        let spinner = app.activityIndicators["Connecting"]
        XCTAssertTrue(spinner.exists)
        XCTAssertEqual(spinner.label, "Connecting")
        let bar = app.progressIndicators["Downloading"]
        XCTAssertTrue(bar.exists)
        XCTAssertEqual(bar.label, "Downloading")
        XCTAssertEqual(bar.value as? String, "40%")

        // Grid: four cells, two to a line, each a button.
        let cells = (1...4).map { app.buttons["Cell \($0)"].frame }
        XCTAssertEqual(cells[0].minY, cells[1].minY, accuracy: 0.5, "cells 1 and 2 are on one line")
        XCTAssertEqual(cells[0].minX, cells[2].minX, accuracy: 0.5, "cells 1 and 3 are in one column")
        XCTAssertEqual(cells[0].width, cells[3].width, accuracy: 1, "cells are one width")
        XCTAssertGreaterThan(cells[1].minX, cells[0].maxX)
        XCTAssertGreaterThan(cells[2].minY, cells[0].maxY)
        app.buttons["Cell 3"].tap()
        shown(app, "Tapped 2 times", "a cell in the grid counts")
        print("TideGallery: a grid of four is two by two, and a cell counts")

        // List, as it is by default: its rows one under the other, moving with the screen.
        let rows = (1...3).map { app.staticTexts["Row \($0)"] }
        for row in rows { XCTAssertTrue(row.exists, "the list's rows are on the screen") }
        XCTAssertLessThanOrEqual(rows[0].frame.maxY, rows[1].frame.minY + 0.5, "row 2 is under row 1")
        XCTAssertLessThanOrEqual(rows[1].frame.maxY, rows[2].frame.minY + 0.5, "row 3 is under row 2")
        // Tapping Cell 3 can scroll the gallery. Compare both frames after the tap.
        let lastCell = app.buttons["Cell 4"]
        XCTAssertTrue(lastCell.exists)
        XCTAssertGreaterThan(rows[0].frame.minY, lastCell.frame.maxY - 0.5, "the list is under the grid")
        print("TideGallery: a list of three rows is one under the other, at the end of the scrolling screen")
    }

    func testEveryComponentPassesTheAccessibilityAudit() throws {
        let app = XCUIApplication()
        app.launchArguments = ["-tide.reset", "YES"]
        app.launch()
        XCTAssertTrue(app.staticTexts["Gallery"].waitForExistence(timeout: 30), "the gallery should be on screen")
        var findings = try tideAudit(app, "gallery at rest")
        // And scrolled to its end: what the foot of the screen cut off above is whole here.
        app.swipeUp()
        app.swipeUp()
        XCTAssertTrue(app.staticTexts["Row 3"].isHittable, "the end of the gallery is on screen")
        findings += try tideAudit(app, "gallery at rest, scrolled to the end")
        app.swipeDown()
        app.swipeDown()

        // Every control in its other state: counted, the second choice, a name typed, Wi-Fi on.
        app.buttons["Count"].tap()
        app.buttons["Two"].tap()
        let name = app.textFields["Name"]
        name.tap()
        name.typeText("Wes\n")
        app.switches["Wi-Fi"].tap()
        XCTAssertTrue(app.staticTexts["Wi-Fi is on"].waitForExistence(timeout: 5))
        findings += try tideAudit(app, "gallery in use")

        XCUIDevice.shared.appearance = .dark
        defer { XCUIDevice.shared.appearance = .light }
        sleep(2)
        findings += try tideAudit(app, "gallery in use, dark")
        XCTAssertEqual(findings, 0, "accessibility findings, see the lines marked TideAudit")
    }
}
