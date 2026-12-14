"""Add one Recap link workout on the disposable iPhone verification checkout."""
from pathlib import Path
import sys

path = Path(sys.argv[1])
source = path.read_text()
anchor = "    func testLeagueHistoryAfterTheSeason() throws {"
assert source.count(anchor) == 1
method = '''    func testAlmanacRecapShowsTheClubLeaderAndLeagueRank() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["League history"], app: app)
        openAlmanac("Recap", in: app)
        let leader = app.buttons["recap-leader-passYards"]
        tap(leader, app: app, pastName: true)
        let athlete = app.navigationBars["Player file"]
        let archived = app.navigationBars["Career file"]
        let opened = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in athlete.exists || archived.exists }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [opened], timeout: 20), .completed, app.debugDescription)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(leader.waitForExistence(timeout: 15))
        let ranked = app.staticTexts.containing(NSPredicate(format: "label ENDSWITH %@", " in league")).firstMatch
        XCTAssertTrue(leader.label.contains("in league") || ranked.exists, leader.label)
    }

'''
path.write_text(source.replace(anchor, method + anchor, 1))
