import XCTest

final class CareerFlowTests: XCTestCase {
    private func tap(_ element: XCUIElement, app: XCUIApplication, timeout: TimeInterval = 40) {
        XCTAssertTrue(element.waitForExistence(timeout: timeout))
        for _ in 0..<5 where !element.isHittable { app.swipeUp() }
        element.tap()
    }

    private func awaitIdle(_ app: XCUIApplication) {
        let predicate = NSPredicate { _,_ in !app.activityIndicators.firstMatch.exists }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 90), .completed)
    }

    func testCompleteOffseasonFromTheOffice() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Start a career"].tap()
        let jobs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accept '")).firstMatch
        tap(jobs, app: app)
        let multi = app.buttons["Advance several weeks"]
        let retain = app.buttons["Open retention period"]
        for _ in 0..<24 {
            if retain.exists { break }
            tap(multi, app: app)
            tap(app.buttons["To season review"], app: app)
            awaitIdle(app)
        }
        tap(retain, app: app)
        awaitIdle(app)
        if jobs.exists { tap(jobs, app: app); awaitIdle(app) }
        tap(app.buttons["Open free agency"], app: app)
        tap(app.buttons["Resolve bidding round 1"], app: app)
        tap(app.buttons["Start the draft"], app: app)
        awaitIdle(app)
        let board = app.buttons["Make your draft pick"]
        var selections = 0
        while board.exists && selections < 24 {
            tap(board, app: app)
            let candidate = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'")).firstMatch
            tap(candidate, app: app)
            let film = app.buttons["Assign game film"]
            if film.exists && film.isEnabled { tap(film, app: app); awaitIdle(app) }
            let select = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Draft ' AND label != 'Draft board'")).firstMatch
            tap(select, app: app)
            awaitIdle(app)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            app.navigationBars.buttons.element(boundBy: 0).tap()
            selections += 1
        }
        XCTAssertGreaterThan(selections, 0)
        tap(app.buttons["Have staff fill and trim the roster"], app: app)
        awaitIdle(app)
        tap(app.buttons["Start next season"], app: app)
        XCTAssertTrue(app.buttons["Advance week 1"].waitForExistence(timeout: 90))
    }

    func testHireSetDepthChartScoutAndReadGameFilm() throws {
        let app = XCUIApplication()
        app.launch()
        app.buttons["Start a career"].tap()
        let accept = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accept '")).firstMatch
        XCTAssertTrue(accept.waitForExistence(timeout: 30))
        accept.tap()
        let advance = app.buttons["Advance week 1"]
        XCTAssertTrue(advance.waitForExistence(timeout: 30))
        let attachment = XCTAttachment(screenshot: app.screenshot())
        attachment.name = "Front office"
        attachment.lifetime = .keepAlways
        add(attachment)

        app.tabBars.buttons["Team"].tap()
        XCTAssertTrue(app.navigationBars["Depth chart"].exists)
        app.buttons["Edit"].tap()
        XCTAssertTrue(app.buttons["Done"].exists)
        app.buttons["Done"].tap()

        app.tabBars.buttons["Personnel"].tap()
        app.buttons["College scouting and draft"].tap()
        XCTAssertTrue(app.navigationBars["Draft board"].exists)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .dynamicType])
        app.tabBars.buttons["Office"].tap()
        advance.tap()
        XCTAssertTrue(app.buttons["Advance week 2"].waitForExistence(timeout: 45))
        app.tabBars.buttons["Game day"].tap()
        XCTAssertTrue(app.navigationBars["Game film"].exists)
        app.buttons["All plays"].tap()
        XCTAssertTrue(app.staticTexts.containing(NSPredicate(format: "label CONTAINS 'Q1'")).firstMatch.exists)

        app.terminate()
        app.launch()
        let saved = app.buttons.matching(NSPredicate(format: "label CONTAINS 'Week 2'")).firstMatch
        XCTAssertTrue(saved.waitForExistence(timeout: 30))
        saved.tap()
        XCTAssertTrue(app.buttons["Advance week 2"].waitForExistence(timeout: 30))
    }
}
