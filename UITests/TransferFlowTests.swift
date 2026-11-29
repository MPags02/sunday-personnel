import XCTest

final class TransferFlowTests: XCTestCase {
    func testBringWindowsCareerThroughFilesAndExportNextWeek() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.buttons["Import career"].tap()
        let items = app.descendants(matching: .any)
        let file = items.matching(NSPredicate(format: "label BEGINSWITH[c] 'Windows GM'")).firstMatch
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
        let save = app.buttons["Save"]
        XCTAssertTrue(save.waitForExistence(timeout: 20), app.debugDescription)
        save.tap()
        let dismissed = NSPredicate { _, _ in !save.exists && export.isHittable }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: dismissed, object: nil)], timeout: 30), .completed)
    }
}
