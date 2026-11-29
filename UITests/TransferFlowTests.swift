import XCTest

final class TransferFlowTests: XCTestCase {
    func testBringWindowsCareerThroughFilesAndExportNextWeek() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.buttons["Import career"].tap()
        chooseFile("Windows GM", in: app)
        let approve = app.buttons["Import and open"]
        if !approve.waitForExistence(timeout: 3), app.buttons["Open"].exists { app.buttons["Open"].tap() }
        XCTAssertTrue(approve.waitForExistence(timeout: 20), app.debugDescription)
        approve.tap()
        let week = app.buttons["Advance week 1"]
        XCTAssertTrue(week.waitForExistence(timeout: 30), app.debugDescription)
        week.tap()
        XCTAssertTrue(app.buttons["Advance week 2"].waitForExistence(timeout: 35), app.debugDescription)
        app.buttons["Careers"].tap()
        let export = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Export ' AND label CONTAINS 'Week 2'")).firstMatch
        XCTAssertTrue(export.waitForExistence(timeout: 20), app.debugDescription)
        export.tap()
        XCTAssertTrue(app.navigationBars["Career exported"].waitForExistence(timeout: 30), app.debugDescription)
        XCTAssertTrue(app.buttons["Share career"].isHittable)
        XCTAssertTrue(app.descendants(matching: .any).matching(identifier: "exported-filename").firstMatch.exists, app.debugDescription)
        app.buttons["Done"].tap()
        app.buttons["Import career"].tap()
        chooseFile("Week 2", in: app)
        let open = app.buttons["Open saved career"]
        if !open.waitForExistence(timeout: 3), app.buttons["Open"].exists { app.buttons["Open"].tap() }
        XCTAssertTrue(open.waitForExistence(timeout: 20), app.debugDescription)
        open.tap()
        XCTAssertTrue(app.buttons["Advance week 2"].waitForExistence(timeout: 30))
    }

    private func chooseFile(_ namePart: String, in app: XCUIApplication) {
        let items = app.descendants(matching: .any)
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS[c] %@", namePart)).firstMatch
        if !file.waitForExistence(timeout: 5) {
            let browse = app.buttons["Browse"]
            if browse.exists { browse.tap() }
            let phone = items.matching(NSPredicate(format: "label == 'On My iPhone'")).firstMatch
            if phone.waitForExistence(timeout: 3) { phone.tap() }
            let folder = items.matching(NSPredicate(format: "label BEGINSWITH 'Sunday Personnel'")).firstMatch
            if folder.waitForExistence(timeout: 3) { folder.tap() }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 15), app.debugDescription)
        file.tap()
    }
}
