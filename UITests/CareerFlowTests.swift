import XCTest

final class CareerFlowTests: XCTestCase {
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
