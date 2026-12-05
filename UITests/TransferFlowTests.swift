import XCTest

final class TransferFlowTests: XCTestCase {
    func testMigrateAnArchivedCareerThroughFilesAndReopenAfterExport() throws {
        continueAfterFailure = false
        let app = XCUIApplication()
        app.launch()
        app.buttons["Import career"].tap()
        chooseFile("Archived GM", in: app)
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

        app.buttons["Careers"].tap()
        app.buttons["Import career"].tap()
        chooseFile("Archived GM", in: app)
        let replace = app.buttons["Replace and open"]
        if !replace.waitForExistence(timeout: 3), app.buttons["Open"].exists { app.buttons["Open"].tap() }
        XCTAssertTrue(replace.waitForExistence(timeout: 20), app.debugDescription)
        replace.tap()
        XCTAssertTrue(app.buttons["Advance week 1"].waitForExistence(timeout: 30))
    }

    private func chooseFile(_ namePart: String, in app: XCUIApplication) {
        let file = app.cells.matching(NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] 'career'", namePart)).firstMatch
        if !file.waitForExistence(timeout: 12) {
            // Files can label both its Browse tab and a back button "Browse". The tab returns straight to the
            // locations list, so prefer it and fall back to the back button.
            let browse = app.buttons.matching(NSPredicate(format: "label == 'Browse'")).allElementsBoundByIndex.filter { $0.isHittable }
            (browse.first { $0.identifier != "BackButton" } ?? browse.first)?.tap()
            let phone = app.cells["DOC.sidebar.item.On My iPhone"]
            if phone.waitForExistence(timeout: 5), phone.isHittable { phone.tap() }
            // Match the folder row. Files also puts its name on a menu in the navigation bar.
            let folder = app.cells.matching(NSPredicate(format: "label BEGINSWITH[c] 'Sunday Personnel,'")).firstMatch
            if folder.waitForExistence(timeout: 20), folder.isHittable, !file.exists { folder.tap() }
        }
        XCTAssertTrue(file.waitForExistence(timeout: 30), app.debugDescription)
        file.tap()
    }
}
