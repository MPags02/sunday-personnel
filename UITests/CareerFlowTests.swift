import XCTest
import UIKit

final class CareerFlowTests: XCTestCase {
    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    private func capture(_ name: String, in app: XCUIApplication) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
    }

    /// A row that names a player holds his name as its own link to his file (#500), so a tap meant for the
    /// row lands on its figures, past the name.
    private func tapPastName(_ row: XCUIElement) {
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.8, dy: 0.5)).tap()
    }

    private func tap(_ element: XCUIElement, app: XCUIApplication, timeout: TimeInterval = 40, pastName: Bool = false) {
        _ = element.waitForExistence(timeout: 3)
        for _ in 0..<6 where !element.exists || !element.isHittable { app.swipeUp() }
        if !element.exists || !element.isHittable {
            for _ in 0..<6 where !element.exists || !element.isHittable { app.swipeDown() }
        }
        XCTAssertTrue(element.waitForExistence(timeout: timeout))
        // A partially visible button can report hittable while its center lies at the home indicator.
        for _ in 0..<6 {
            let frame = element.frame
            if frame.maxY > app.frame.maxY { app.swipeUp(velocity: .slow) }
            else if frame.minY < app.frame.minY { app.swipeDown(velocity: .slow) }
            else { break }
        }
        clearOfBottomBars(element, in: app)
        XCTAssertTrue(element.isHittable)
        if pastName { tapPastName(element) } else { element.tap() }
    }

    /// A row low on the screen can sit under a pinned bar (the Office desk's Advance bar, a sheet's action bar)
    /// and still report hittable, so a tap would press the bar. Scroll it up toward the middle first. A button
    /// pinned in that bar does not move and is tapped where it is.
    private func clearOfBottomBars(_ element: XCUIElement, in app: XCUIApplication) {
        let comfortable = app.frame.maxY - 150
        for _ in 0..<4 where element.exists && element.frame.midY > comfortable {
            let before = element.frame.midY
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            let shift = min(before - app.frame.midY, app.frame.height * 0.3)
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -shift)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
            if abs(element.frame.midY - before) < 1 { break }
        }
    }

    private func tapTrailingPartOfRow(_ row: XCUIElement, in app: XCUIApplication) {
        revealBetweenBars(top: row, bottom: row, in: app)
        XCTAssertTrue(row.waitForExistence(timeout: 15))
        XCTAssertTrue(row.isHittable)
        // Verify the content shape accepts a tap past the text, inside the row.
        row.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).tap()
    }

    /// Scrolls a lazy list down until `element` is on screen and takes taps.
    private func scrollUntilShown(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.exists || !element.isHittable { app.swipeUp(velocity: .slow) }
    }

    /// Scrolls back up until `element` sits clear below the navigation bar.
    private func scrollBackTo(_ element: XCUIElement, in app: XCUIApplication) {
        for _ in 0..<6 where !element.exists || !element.isHittable
            || element.frame.minY < app.navigationBars.firstMatch.frame.maxY {
            app.swipeDown(velocity: .slow)
        }
    }

    /// Opens one tab of the League almanac (#487) from the League tab's "Almanac" button.
    private func openAlmanac(_ tab: String, in app: XCUIApplication) {
        let tabs = app.segmentedControls["almanac-tabs"]
        XCTAssertTrue(tabs.waitForExistence(timeout: 20))
        let choice = tabs.buttons[tab]
        XCTAssertTrue(choice.waitForExistence(timeout: 10))
        choice.tap()
    }

    private func awaitIdle(_ app: XCUIApplication) {
        let predicate = NSPredicate { _,_ in !app.activityIndicators.firstMatch.exists }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: predicate, object: nil)], timeout: 90), .completed)
    }

    /// The screen's pixels per point. Frames come back in floating point, so a row that sits flush against a bar can
    /// read a rounding error past it (168.0 against a bar ending at 168.00000000000003); edges are compared on the
    /// screen's own pixel grid instead.
    private lazy var screenScale: CGFloat = XCUIScreen.main.screenshot().image.scale
    private func onPixelGrid(_ value: CGFloat) -> CGFloat { (value * screenScale).rounded() }

    private func assertVisibleWithoutScrolling(_ element: XCUIElement, in app: XCUIApplication,
                                               file: StaticString = #filePath, line: UInt = #line) {
        XCTAssertTrue(element.waitForExistence(timeout: 10), file: file, line: line)
        XCTAssertTrue(element.isHittable, "\(element.identifier) at \(element.frame) is covered", file: file, line: line)
        XCTAssertGreaterThanOrEqual(onPixelGrid(element.frame.minY), onPixelGrid(app.navigationBars.firstMatch.frame.maxY),
                                    "\(element.frame.minY) against the navigation bar's \(app.navigationBars.firstMatch.frame.maxY)",
                                    file: file, line: line)
        XCTAssertLessThanOrEqual(onPixelGrid(element.frame.maxY), onPixelGrid(app.tabBars.firstMatch.frame.minY),
                                 "\(element.frame.maxY) against the tab bar's \(app.tabBars.firstMatch.frame.minY)",
                                 file: file, line: line)
    }

    /// Scrolls in small held drags until the rows clear the navigation bar and the bottom bar.
    /// Each drag ends with a hold so the list does not coast, and each step is measured on the device in use,
    /// so the check holds on any screen size and any runner speed.
    private func revealBetweenBars(top: XCUIElement, bottom: XCUIElement, in app: XCUIApplication,
                                   above lowerBar: XCUIElement? = nil) {
        for _ in 0..<8 {
            let ceiling = app.navigationBars.firstMatch.frame.maxY
            let floor = (lowerBar ?? app.tabBars.firstMatch).frame.minY
            let below = bottom.exists ? bottom.frame.maxY - floor : app.frame.height * 0.3
            let above = top.exists ? ceiling - top.frame.minY : 0
            if below <= 0 && above <= 0 { return }
            let limit = app.frame.height * 0.3
            let shift = below > 0 ? -min(below + 16, limit) : min(above + 16, limit)
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: shift)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
    }

    private func selectTab(_ label: String, in app: XCUIApplication, file: StaticString = #filePath, line: UInt = #line) {
        // The career view can appear before its tabs accept input.
        let matches = app.tabBars.buttons.matching(NSPredicate(format: "label == %@ AND enabled == YES", label))
        // A tab transition can expose two accessibility buttons for the same destination.
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            matches.allElementsBoundByIndex.contains { $0.isHittable }
        }, object: nil)
        // The first accessibility snapshot after a fixture opens can take most of a minute on a loaded runner, the same
        // budget launch gives the tab bar to appear.
        guard XCTWaiter.wait(for: [ready], timeout: 60) == .completed,
              let button = matches.allElementsBoundByIndex.first(where: { $0.isHittable }) else {
            XCTFail("Could not find the visible \(label) tab", file: file, line: line)
            return
        }
        button.tap()
        func selectionConfirmed() -> Bool {
            let selected = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                matches.allElementsBoundByIndex.contains { $0.isSelected && $0.isHittable }
            }, object: nil)
            return XCTWaiter.wait(for: [selected], timeout: 5) == .completed
        }
        if !selectionConfirmed() {
            matches.allElementsBoundByIndex.first(where: { $0.isHittable })?.tap()
            XCTAssertTrue(selectionConfirmed(), "Could not select the \(label) tab", file: file, line: line)
        }
    }

    /// Opens a frozen career from UITests/Fixtures through the player's import path. Tools/CareerFixtures
    /// describes each fixture and rebuilds them. Tests that start here no longer depend on how a seed plays out.
    private func launch(fixture name: String, arguments: [String] = []) throws -> XCUIApplication {
        let bundle = Bundle(for: CareerFlowTests.self)
        let file = try XCTUnwrap(bundle.url(forResource: "\(name).career", withExtension: "lzma")
            ?? bundle.url(forResource: "\(name).career", withExtension: "lzma", subdirectory: "Fixtures"),
            "The UI test bundle is missing the \(name) fixture.")
        let app = XCUIApplication()
        app.launchEnvironment["SUNDAY_CAREER_FIXTURE"] = file.path
        // The tests share one simulator. An appearance an earlier test chose stays on it, so a test that names
        // none draws in the system appearance rather than inheriting it.
        let appearance = arguments.contains("-appearance") ? [] : ["-appearance", "system"]
        app.launchArguments = arguments + appearance + Self.tourSeen
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60), "The \(name) fixture did not open.")
        return app
    }

    /// A new iPhone opens on the welcome tour (#449). Tests that are not about the tour start past it.
    private static let tourSeen = ["-welcomeTourSeen", "YES"]

    private func firstJob(in app: XCUIApplication) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'job-offer-'")).firstMatch
    }

    func testRestructureShowsTheFutureChargeAndPostsTheBonus() throws {
        let app = try launch(fixture: "week1-918")
        // The Personnel tab opens on the payroll table.
        selectTab("Personnel", in: app)
        // This frozen contract has two remaining years and enough future cap room for the quoted bonus.
        let veteran = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Manuel Lowe")).firstMatch
        func figure(_ label: String, from details: String) throws -> String {
            let prefix = label + " "
            let column = try XCTUnwrap(details.split(separator: ",").map {
                $0.trimmingCharacters(in: .whitespaces)
            }.first { $0.hasPrefix(prefix + "$") && $0.hasSuffix("M") })
            return String(column.dropFirst(prefix.count))
        }
        func payrollCapHit() throws -> Decimal {
            for _ in 0..<6 where !veteran.isHittable { app.swipeUp() }
            let details = try XCTUnwrap(veteran.value as? String)
            let amount = try figure("Cap hit", from: details).dropFirst().dropLast()
            return try XCTUnwrap(Decimal(string: String(amount), locale: Locale(identifier: "en_US_POSIX")))
        }
        let originalCapHit = try payrollCapHit()
        tap(veteran, app: app)
        tap(app.buttons["Restructure contract"], app: app)
        let room = app.descendants(matching: .any)["restructure-room-created"]
        XCTAssertTrue(room.waitForExistence(timeout: 10))
        XCTAssertEqual(room.value as? String, "$0.50M")
        tap(app.buttons["confirm-restructure"], app: app)
        awaitIdle(app)
        XCTAssertTrue(app.navigationBars["Contract"].waitForExistence(timeout: 20))
        let bonus = app.descendants(matching: .any)["contract-bonus-current"]
        for _ in 0..<4 where !bonus.exists { app.swipeUp() }
        XCTAssertTrue(bonus.waitForExistence(timeout: 15))
        tap(app.buttons["release-player"], app: app)
        XCTAssertTrue(app.descendants(matching: .any)["release-cap-years"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["release-room-after"].exists)
        let releaseYear = app.descendants(matching: .any).matching(NSPredicate(
            format: "label MATCHES %@", "^[0-9]{4}, Dead cap .+, Cap savings .+$")).firstMatch
        XCTAssertTrue(releaseYear.waitForExistence(timeout: 10))
        let quotedSavings = try figure("Cap savings", from: releaseYear.label)
        tap(app.buttons["keep-player"], app: app)
        XCTAssertTrue(app.navigationBars["Contract"].waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Personnel"].waitForExistence(timeout: 10))
        XCTAssertEqual(try payrollCapHit(), originalCapHit - Decimal(5) / 10)
        XCTAssertEqual(try figure("Cap savings this season if cut", from: XCTUnwrap(veteran.value as? String)), quotedSavings)
    }

    func testScheduleDeskArchiveRoutesOpenTheSamePlayoffGames() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["Season schedule"], app: app)
        XCTAssertTrue(app.navigationBars["Season schedule"].waitForExistence(timeout: 10))
        tap(app.segmentedControls.buttons["League"], app: app)
        let film = app.buttons["schedule-film-284"]
        let box = app.buttons["schedule-box-282"]
        tap(film, app: app)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.descendants(matching: .any)["game-day-home-score"].waitForExistence(timeout: 15))
        XCTAssertTrue(app.segmentedControls.buttons["Film"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        tap(app.buttons["Conference finals"], app: app)
        XCTAssertTrue(box.waitForExistence(timeout: 15))
        XCTAssertFalse(film.exists)
        tap(app.segmentedControls.buttons["My club"], app: app)
        XCTAssertTrue(box.waitForNonExistence(timeout: 10))
        tap(app.segmentedControls.buttons["League"], app: app)
        tap(box, app: app)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 20))
        tap(app.segmentedControls.buttons["Box score"], app: app)
        let savedPlayer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'box-player-'")).firstMatch
        XCTAssertTrue(savedPlayer.waitForExistence(timeout: 15))
    }

    func testOfficeAndLeagueScoreStripsOpenTheSameSavedGame() throws {
        let app = try launch(fixture: "week2-918")
        selectTab("Office", in: app)
        tap(app.segmentedControls["office-desk"].buttons["News"], app: app)
        let officeScore = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'office-score-'")).firstMatch
        XCTAssertTrue(officeScore.waitForExistence(timeout: 20))
        let fixture = String(officeScore.identifier.dropFirst("office-score-".count))
        XCTAssertFalse(fixture.isEmpty)
        tap(officeScore, app: app)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 15))
        let homeScore = app.descendants(matching: .any)["game-day-home-score"]
        XCTAssertTrue(homeScore.waitForExistence(timeout: 15))
        let expectedScore = homeScore.label
        app.navigationBars.buttons.element(boundBy: 0).tap()

        selectTab("League", in: app)
        tap(app.segmentedControls["league-board"].buttons["Standings"], app: app)
        tap(app.buttons["league-score-\(fixture)"], app: app)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 15))
        XCTAssertTrue(homeScore.waitForExistence(timeout: 15))
        XCTAssertEqual(homeScore.label, expectedScore)
    }

    func testWeeklyStarterInjuryOpensTheAffectedDepthChart() throws {
        // The fixture stops at the first week that reports a new starter injury.
        let app = try launch(fixture: "injury-26901")
        let injury = app.buttons["week-starter-injuries"]
        assertVisibleWithoutScrolling(injury, in: app)
        let several = injury.label.contains("starters injured")
        tapPastName(injury)
        if several {
            XCTAssertTrue(app.navigationBars["New starter injuries"].waitForExistence(timeout: 10))
            tap(app.buttons.matching(NSPredicate(format: "label CONTAINS 'Out '")).firstMatch, app: app)
        }
        XCTAssertTrue(app.navigationBars["Depth chart"].waitForExistence(timeout: 10))
        capture("Depth chart after a new starter injury", in: app)
    }

    func testInjuredReserveWaitingPeriodSurvivesReopeningCareer() throws {
        let app = try launch(fixture: "injury-26901", arguments: ["-toastsReadable", "YES"])
        let reserve = app.buttons["Reserve lists and waivers"]
        let placement = app.buttons["place-on-injured-reserve-3009"]
        let player = app.buttons["injured-reserve-player-3009"]
        let activate = app.buttons["activate-injured-reserve-3009"]
        let waiting = NSPredicate(format: "value CONTAINS %@ AND value CONTAINS %@",
                                  "2 wk recovery", "4 games before eligible")

        selectTab("Personnel", in: app)
        tap(reserve, app: app)
        tap(placement, app: app)
        // The move asks first and says what it costs (#535), then says it went through (#536).
        let confirm = app.buttons["confirm-move"]
        XCTAssertTrue(confirm.waitForExistence(timeout: 10), "Placing a player on injured reserve asks first.")
        XCTAssertTrue(app.staticTexts["confirm-move-summary"].label.contains("at least 4 games"))
        XCTAssertFalse(player.exists, "Nothing moves before the GM confirms.")
        capture("Injured reserve confirmation", in: app)
        confirm.tap()
        let toast = app.descendants(matching: .any)["action-toast"]
        XCTAssertTrue(toast.waitForExistence(timeout: 30), "A finished move says so.")
        XCTAssertTrue(toast.label.contains("placed on injured reserve"), toast.label)
        capture("Injured reserve success banner", in: app)
        awaitIdle(app)
        XCTAssertTrue(player.waitForExistence(timeout: 10))
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: waiting, object: player)], timeout: 10), .completed)
        XCTAssertFalse(placement.exists)
        XCTAssertFalse(activate.exists)

        app.terminate()
        app.launchEnvironment.removeValue(forKey: "SUNDAY_CAREER_FIXTURE")
        app.launch()
        let save = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@ AND label CONTAINS %@",
                                                  "Redwood City Lynx", "Week 8")).firstMatch
        tap(save, app: app)
        selectTab("Personnel", in: app)
        tap(reserve, app: app)
        XCTAssertTrue(player.waitForExistence(timeout: 10))
        XCTAssertEqual(XCTWaiter().wait(for: [XCTNSPredicateExpectation(predicate: waiting, object: player)], timeout: 10), .completed)
        XCTAssertFalse(activate.exists)
    }

    func testSplitReturnDepthAndRestoreCoachAtCompactSize() throws {
        let app = try launch(fixture: "week1-111428")
        selectTab("Team", in: app)
        assertVisibleWithoutScrolling(app.buttons["return-depth"], in: app)
        app.buttons["return-depth"].tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'return-candidate-'"))
        assertVisibleWithoutScrolling(rows.element(boundBy: 1), in: app)
        tapPastName(rows.element(boundBy: 1))
        tap(app.buttons["Let coach select"], app: app)
        XCTAssertTrue(app.staticTexts["Coach selects"].waitForExistence(timeout: 15) || !app.buttons["Let coach select"].exists)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15))
        tapPastName(rows.firstMatch)
        tap(app.buttons["Punt returns"], app: app)
        XCTAssertFalse(app.buttons["Let coach select"].exists)
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 15))
        tapPastName(rows.firstMatch)
        tap(app.buttons["Kick returns"], app: app)
        tap(app.buttons["Let coach select"], app: app)
        tap(app.buttons["Punt returns"], app: app)
        XCTAssertTrue(app.buttons["Let coach select"].waitForExistence(timeout: 15))
    }

    func testRunningBackStudyShowsItsReadsBesideAnUnstudiedBack() throws {
        let app = try launch(fixture: "week1-31")
        selectTab("Personnel", in: app)
        tap(app.buttons["College scouting and draft"], app: app)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Board filters'")).firstMatch, app: app)
        tap(app.buttons["board-position"], app: app)
        tap(app.buttons["RB"], app: app)
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'")).firstMatch, app: app)
        tap(app.buttons["study-film-Zone runner"], app: app)
        let filed = app.staticTexts["filed-film-Zone runner"]
        XCTAssertTrue(filed.waitForExistence(timeout: 20))
        XCTAssertTrue(filed.label.contains("Pressed a developing block"))
        let compare = app.navigationBars.buttons["compare-prospects"]
        XCTAssertTrue(compare.isHittable)
        compare.tap()
        XCTAssertTrue(app.navigationBars["Compare prospects"].waitForExistence(timeout: 15))
        let timing = app.staticTexts["Pressed a developing block"]
        assertVisibleWithoutScrolling(timing, in: app)
        capture("Running back reads", in: app)
    }

    func testFindLateRoundProspectWithoutScrolling() throws {
        let app = try launch(fixture: "week1-31")
        selectTab("Personnel", in: app)
        tap(app.buttons["College scouting and draft"], app: app)
        let search = app.buttons["search-draft-board"]
        let field = app.textFields["prospect-query"]
        func openSearch() {
            let ready = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                search.exists && search.isHittable
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 10), .completed)
            search.tap()
            XCTAssertTrue(field.waitForExistence(timeout: 10))
            field.tap()
        }
        openSearch()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'"))
        // Each class is different, so find a school with a late-round prospect and at least one other.
        let late = rows.matching(NSPredicate(format: "label CONTAINS 'Rounds 6' OR label CONTAINS '· Round 7'")).firstMatch
        var school = "", lateLabel = ""
        for candidate in ["St. Arden", "Kingsport", "Port Union", "Briar Hill", "Ironwood", "Red Clay", "Copper Ridge", "Silver Pines"] {
            field.typeText(candidate.lowercased())
            if rows.element(boundBy: 1).waitForExistence(timeout: 5), late.exists {
                school = candidate
                lateLabel = late.label
                break
            }
            app.buttons["clear-prospect-query"].tap()
        }
        XCTAssertFalse(school.isEmpty, "No searched school has a late-round prospect and another player.")
        XCTAssertTrue(rows.allElementsBoundByIndex.allSatisfy { $0.label.contains(school) })
        let name = try XCTUnwrap(lateLabel.components(separatedBy: " · ").dropFirst().first, lateLabel)
        let query = name.lowercased()
        app.buttons["clear-prospect-query"].tap()
        field.typeText(query)
        let prospect = rows.matching(NSPredicate(format: "label CONTAINS %@", name)).firstMatch
        XCTAssertTrue(prospect.waitForExistence(timeout: 10))
        let single = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in rows.count == 1 }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [single], timeout: 10), .completed, "Searching \(name) must leave one prospect.")
        XCTAssertTrue(prospect.isHittable)
        XCTAssertEqual(prospect.label, lateLabel)
        capture("Find a late-round prospect", in: app)
        prospect.tap()
        XCTAssertTrue(app.navigationBars["Scouting report"].waitForExistence(timeout: 10))
        app.buttons["Back to board"].tap()
        XCTAssertTrue(prospect.waitForExistence(timeout: 10))
        XCTAssertEqual(rows.count, 1)
        XCTAssertEqual(field.value as? String, query)
        field.tap()
        app.buttons["clear-prospect-query"].tap()
        field.typeText(school.lowercased())
        XCTAssertTrue(rows.element(boundBy: 1).waitForExistence(timeout: 10))
        XCTAssertTrue(rows.allElementsBoundByIndex.allSatisfy { $0.label.contains(school) })
        search.tap()
        let pinned = app.segmentedControls["board-list"].buttons["Pinned"]
        XCTAssertTrue(pinned.waitForExistence(timeout: 10))
        pinned.tap()
        XCTAssertTrue(pinned.isSelected)
        openSearch()
        field.typeText(query)
        XCTAssertTrue(app.staticTexts["No matching prospects"].waitForExistence(timeout: 10),
                      "Searching a pinned board must exclude unpinned prospects.")
        XCTAssertFalse(prospect.exists)
        search.tap()
        XCTAssertTrue(pinned.isSelected)
    }

    func testFullRosterOfferRetainsItsNamedRelease() throws {
        // The club with the most cap room, so a minimum contract fits after a release.
        let app = try launch(fixture: "week1-918")
        selectTab("Personnel", in: app)
        tap(app.buttons["Free agents"], app: app)
        // The market opens on every position at once (#480). The receivers are one chip away.
        XCTAssertTrue(app.buttons["position-chip-All"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["position-chip-All"].isSelected)
        capture("Free agent market, all positions", in: app)
        tap(app.buttons["position-chip-WR"], app: app)
        // The top receiver can cost more than the club's cap room.
        let agents = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "free-agent-[0-9]+"))
        let player = agents.element(boundBy: 1)
        XCTAssertTrue(player.waitForExistence(timeout: 10))
        XCTAssertTrue(player.label.contains("WR · ") && player.label.contains(" OVR"), player.label)
        capture("Free agent list", in: app)
        // A contested job shows its own role line. Capture one when this market has it.
        let contested = agents.matching(NSPredicate(format: "label CONTAINS 'Competing to start'")).firstMatch
        if contested.waitForExistence(timeout: 3) {
            tap(contested, app: app)
            tap(app.buttons["make-offer"], app: app)
            XCTAssertTrue(app.textFields["annual-offer"].waitForExistence(timeout: 10))
            capture("Free agent card competing to start", in: app)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            tap(app.navigationBars.buttons["Free agents"], app: app)
            XCTAssertTrue(player.waitForExistence(timeout: 10))
        }
        tap(player, app: app)
        // A free agent opens his player file first: ratings and potential, then the offer.
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        assertVisibleWithoutScrolling(app.buttons["make-offer"], in: app)
        capture("Free agent player file", in: app)
        app.buttons["make-offer"].tap()
        let priority = app.descendants(matching: .any).matching(identifier: "contract-agent-priority").firstMatch
        assertVisibleWithoutScrolling(priority, in: app)
        XCTAssertTrue(["An early return to market", "Guaranteed pay", "Pay for the projected role"].contains(priority.value as? String ?? ""))
        let salary = app.textFields["annual-offer"]
        assertVisibleWithoutScrolling(salary, in: app)
        XCTAssertLessThan(priority.frame.maxY, salary.frame.minY)
        assertVisibleWithoutScrolling(app.buttons["Submit offer"], in: app)
        capture("Free agent card", in: app)
        let openingRoom = app.descendants(matching: .any).matching(identifier: "contract-room-2026").firstMatch
        for _ in 0..<8 where !openingRoom.exists || !openingRoom.isHittable { app.swipeUp() }
        XCTAssertTrue(openingRoom.exists, "Price the offer even before nominating a release.")
        tap(app.buttons["conditional-release"], app: app)
        let receiver = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'WR'")).firstMatch
        XCTAssertTrue(receiver.waitForExistence(timeout: 10))
        XCTAssertTrue(receiver.label.hasSuffix(" OVR"), receiver.label)
        tap(receiver, app: app)
        let agreement = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'stays on your roster until'")).firstMatch
        XCTAssertTrue(agreement.waitForExistence(timeout: 10))
        capture("Conditional roster spot", in: app)
        assertVisibleWithoutScrolling(app.buttons["Submit offer"], in: app)
        XCTAssertTrue(app.buttons["Submit offer"].isEnabled, "Choose a player whose offer fits the club's cap room.")

        tap(app.buttons["conditional-release"], app: app)
        let firstQB = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'QB1'")).firstMatch
        let secondQB = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'QB2'")).firstMatch
        for _ in 0..<6 where !firstQB.isHittable { app.swipeUp() }
        XCTAssertTrue(firstQB.isHittable)
        XCTAssertTrue(secondQB.exists)
        let backup = try XCTUnwrap(secondQB.label.components(separatedBy: " · ").dropFirst().first)
        tap(firstQB, app: app)
        let passer = app.descendants(matching: .any).matching(identifier: "receiving-qb").firstMatch
        for _ in 0..<6 where !passer.isHittable { app.swipeUp() }
        XCTAssertTrue(passer.isHittable)
        XCTAssertEqual(passer.value as? String, backup)
        capture("Receiver offer outlook", in: app)

        // In season one tap sends the offer and brings back his answer (#499). The named release goes with it.
        XCTAssertTrue(app.buttons["Submit offer"].isEnabled)
        app.buttons["Submit offer"].tap()
        awaitIdle(app)
        let verdict = app.descendants(matching: .any).matching(identifier: "offer-answer-verdict").firstMatch
        XCTAssertTrue(verdict.waitForExistence(timeout: 15), "The answer opens without a second tap.")
        tap(app.buttons["offer-answer-done"], app: app)
        let signed = app.descendants(matching: .any).matching(identifier: "offer-outcome").firstMatch
        XCTAssertTrue(signed.waitForExistence(timeout: 5) || app.buttons["Submit offer"].waitForExistence(timeout: 5),
                      "He signed, or the offer screen is ready for new terms.")
        XCTAssertFalse(app.buttons["Withdraw offer"].exists, "Nothing is left waiting on an answer.")
    }

    func testPersonnelWireShowsTheNewestNamedTransactions() throws {
        let app = try launch(fixture: "week1-918", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Personnel", in: app)
        tap(app.segmentedControls["personnel-desk"].buttons["Results"], app: app)

        let toggle = app.buttons["personnel-wire-toggle"]
        let newest = app.staticTexts["personnel-wire-0"]
        XCTAssertFalse(newest.exists)
        tap(toggle, app: app)
        for _ in 0..<8 where !newest.isHittable { app.swipeUp() }
        XCTAssertTrue(newest.waitForExistence(timeout: 10))
        XCTAssertTrue(newest.label.contains("Quincy Bowen (") && newest.label.contains("OVR)"), newest.label)
        let second = app.staticTexts["personnel-wire-1"]
        XCTAssertTrue(second.label.contains("Donovan Felton ("), second.label)

        let last = app.staticTexts["personnel-wire-15"]
        for _ in 0..<8 where !last.isHittable { app.swipeUp() }
        XCTAssertTrue(last.exists)
        XCTAssertTrue(last.label.contains("Tariq Gibbs"), last.label)
        XCTAssertFalse(app.staticTexts["personnel-wire-16"].exists)
        tap(toggle, app: app)
        XCTAssertTrue(newest.waitForNonExistence(timeout: 10))
    }

    func testInSeasonOfferIsAnsweredWithAVerdictAndTheAgentsFigures() throws {
        // The club with the most cap room, so an offer at the staff's valuation fits after a release.
        let app = try launch(fixture: "week1-918")
        selectTab("Personnel", in: app)
        tap(app.buttons["Free agents"], app: app)
        tap(app.buttons["position-chip-WR"], app: app)
        let agents = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "free-agent-[0-9]+"))
        let player = agents.element(boundBy: 1)
        XCTAssertTrue(player.waitForExistence(timeout: 10))
        tap(player, app: app)
        tap(app.buttons["make-offer"], app: app)
        XCTAssertTrue(app.textFields["annual-offer"].waitForExistence(timeout: 10))
        let release = app.buttons["conditional-release"]
        for _ in 0..<8 where !release.exists || !release.isHittable { app.swipeUp() }
        tap(release, app: app)
        let receiver = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'WR'")).firstMatch
        XCTAssertTrue(receiver.waitForExistence(timeout: 10))
        tap(receiver, app: app)
        XCTAssertTrue(app.buttons["Submit offer"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Submit offer"].isEnabled, "Choose a player whose offer fits the club's cap room.")
        app.buttons["Submit offer"].tap()
        // In season the same tap brings back his answer, without playing the week (#468, #499).
        awaitIdle(app)
        let verdict = app.descendants(matching: .any).matching(identifier: "offer-answer-verdict").firstMatch
        XCTAssertTrue(verdict.waitForExistence(timeout: 15), "Every offer gets a yes or a no.")
        XCTAssertFalse(app.buttons["offer-answer-now"].exists, "One tap, not two.")
        let answer = verdict.value as? String ?? ""
        XCTAssertTrue(["Yes", "No", "Not yet", "Not sent"].contains { answer.hasPrefix($0 + ", ") }, answer)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Your offer · '")).firstMatch.exists)
        capture("Offer answer", in: app)
    }

    func testBroadcastBoxScoreWaitsForEachPlay() throws {
        let app = try launch(fixture: "week1-72431")
        tapTrailingPartOfRow(app.buttons["Watch this game"], in: app)
        XCTAssertTrue(app.navigationBars["Broadcast"].waitForExistence(timeout: 60))
        let reports = app.segmentedControls["broadcast-report"]
        XCTAssertFalse(reports.exists, "There is nothing to report before the first play.")
        tap(app.buttons["Next snap"], app: app)
        capture("Broadcast plays", in: app)
        tap(reports.buttons["Team"], app: app)
        capture("Broadcast team figures", in: app)
        tap(reports.buttons["Leaders"], app: app)
        capture("Broadcast leaders", in: app)
        tap(reports.buttons["Box score"], app: app)
        let points = app.buttons["box-stat-Points"]
        for _ in 0..<4 where !points.exists { app.swipeUp() }
        XCTAssertTrue(points.waitForExistence(timeout: 10))
        XCTAssertFalse(points.isEnabled, "The club has not scored after one play.")
        XCTAssertFalse(app.buttons["Scoring plays"].exists, "The scoring summary gives away the result.")
        capture("Box score after one play", in: app)
        let whistle = app.buttons["Final whistle"]
        for _ in 0..<4 where !whistle.exists || !whistle.isHittable { app.swipeDown() }
        tap(whistle, app: app)
        XCTAssertTrue(reports.buttons["Box score"].isSelected, "Keep the selected report as the game advances.")
        XCTAssertTrue(app.buttons["Scoring plays"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !points.exists { app.swipeUp() }
        XCTAssertTrue(points.waitForExistence(timeout: 10) && points.isEnabled)
        capture("Box score at the final whistle", in: app)

        tap(app.buttons["Scoring plays"], app: app)
        XCTAssertTrue(app.navigationBars["Scoring plays"].waitForExistence(timeout: 10))
        let scoringPlay = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'scoring-play-'")).firstMatch
        XCTAssertTrue(scoringPlay.waitForExistence(timeout: 15))
        tap(scoringPlay, app: app)
        XCTAssertTrue(app.navigationBars["Scoring play"].waitForExistence(timeout: 10))
        let scoreChange = app.staticTexts["scoring-play-score-change"]
        XCTAssertTrue(scoreChange.waitForExistence(timeout: 10))
        XCTAssertTrue(scoreChange.label.contains("away–home"), scoreChange.label)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Scoring plays"].waitForExistence(timeout: 10))
    }

    func testFileEditAndWithdrawWaiverClaimFromFullRoster() throws {
        // The same club as the free agent test, after its first week.
        let app = try launch(fixture: "week2-918")
        tap(app.buttons["Waiver wire report"], app: app)
        tap(app.buttons["Claimed"], app: app)
        let claimed = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Claimed ·'")).firstMatch
        XCTAssertTrue(claimed.waitForExistence(timeout: 15))
        tap(app.buttons["Cleared"], app: app)
        let cleared = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH[c] 'Cleared waivers ·'")).firstMatch
        XCTAssertTrue(cleared.waitForExistence(timeout: 15))
        tap(app.buttons["Available"], app: app)
        let firstPlayer = app.buttons.matching(NSPredicate(format: "identifier MATCHES 'waiver-[0-9]+'")).firstMatch
        XCTAssertTrue(firstPlayer.waitForExistence(timeout: 10))
        let wire = app.buttons[firstPlayer.identifier]
        tap(wire, app: app)
        let file = app.buttons["File claim"]
        XCTAssertTrue(file.waitForExistence(timeout: 10))
        XCTAssertFalse(file.isEnabled)
        tap(app.buttons["waiver-release"], app: app)
        let reserve = app.buttons.matching(NSPredicate(format: "label MATCHES '^[A-Z]+[0-9]+ · .+'")).firstMatch
        XCTAssertTrue(reserve.waitForExistence(timeout: 10))
        let parts = reserve.label.components(separatedBy: " · ")
        XCTAssertEqual(parts.count, 3, reserve.label)
        let release = parts.dropFirst().joined(separator: " · ")
        XCTAssertTrue(release.hasSuffix(" OVR"), release)
        tap(reserve, app: app)
        capture("Waiver claim", in: app)
        XCTAssertTrue(file.isEnabled)
        tap(file, app: app)
        awaitIdle(app)
        let saved = app.staticTexts["filed-waiver-release"]
        XCTAssertTrue(saved.waitForExistence(timeout: 15))
        tap(app.navigationBars.buttons["BackButton"], app: app)
        XCTAssertTrue(app.navigationBars["Waiver wire report"].waitForExistence(timeout: 10))
        XCTAssertTrue(wire.label.contains("Claim filed"), wire.label)
        tap(wire, app: app)
        XCTAssertTrue(saved.waitForExistence(timeout: 10))
        XCTAssertTrue(saved.label.contains(release), saved.label)
        tap(app.buttons["Withdraw claim"], app: app)
        awaitIdle(app)
        tap(app.navigationBars.buttons["BackButton"], app: app)
        XCTAssertTrue(app.navigationBars["Waiver wire report"].waitForExistence(timeout: 10))
        XCTAssertFalse(wire.label.contains("Claim filed"), wire.label)
        tap(wire, app: app)
        let spot = app.buttons["waiver-release"]
        XCTAssertTrue(spot.waitForExistence(timeout: 10))
        XCTAssertTrue(spot.label.contains("Use an open spot") || String(describing: spot.value).contains("Use an open spot"))
        XCTAssertFalse(saved.exists)
    }

    func testRetentionAfterTheSeasonFromTheOffice() throws {
        // The fixture has played the season and playoffs. The loop below finds the retention action at once.
        let app = try launch(fixture: "review-731")
        let jobs = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accept '")).firstMatch
        let calendarAction = app.buttons.matching(NSPredicate(
            format: "label IN %@", ["Advance several weeks", "Open retention period"]
        )).firstMatch
        let retain = app.buttons["Open retention period"]
        assertVisibleWithoutScrolling(calendarAction, in: app)
        for _ in 0..<24 {
            // A calendar pause can shorten the office list (for example, on a bye).
            // XCTest can report a partially covered row as hittable under the navigation bar.
            var visible = false
            for attempt in 0..<18 {
                let frame = calendarAction.exists ? calendarAction.frame : .zero
                if !frame.isEmpty, onPixelGrid(frame.minY) >= onPixelGrid(app.navigationBars.firstMatch.frame.maxY),
                   onPixelGrid(frame.maxY) <= onPixelGrid(app.tabBars.firstMatch.frame.minY), calendarAction.isHittable {
                    visible = true
                    break
                }
                if !frame.isEmpty {
                    if frame.midY < app.frame.midY { app.swipeDown(velocity: .slow) } else { app.swipeUp(velocity: .slow) }
                } else if attempt < 6 {
                    // The list creates rows only near the screen. After the season ends the action sits near the
                    // top, and the office can still be scrolled down from the playoffs, so look above first.
                    app.swipeDown(velocity: .slow)
                } else {
                    app.swipeUp(velocity: .slow)
                }
            }
            XCTAssertTrue(visible, "The weekly calendar action must be clear of both bars.")
            if calendarAction.label == "Open retention period" { break }
            calendarAction.tap()
            tap(app.buttons["To season review"], app: app)
            tap(app.buttons["advance-go"], app: app)
            awaitIdle(app)
        }
        tap(retain, app: app)
        awaitIdle(app)
        // The owner can dismiss the GM after the season. The tab bar returns once he takes another job.
        let nextJob = firstJob(in: app)
        let team = app.tabBars.buttons["Team"].firstMatch
        let decided = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in nextJob.exists || team.exists }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [decided], timeout: 20), .completed)
        if nextJob.exists {
            XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH 'Dismissed by '")).firstMatch.exists,
                          "The job board must explain the owner's decision.")
            capture("Job offers after a dismissal", in: app)
            tap(nextJob, app: app)
            tap(jobs, app: app)
            awaitIdle(app)
        }
        selectTab("Team", in: app)
        let passer = app.buttons.matching(NSPredicate(format: "identifier MATCHES 'depth-[0-9]+' AND label BEGINSWITH 'QB1'")).firstMatch
        tap(passer, app: app)
        tap(app.buttons["player-area-Development"], app: app)
        let development = app.buttons["Development · 2026"]
        assertVisibleWithoutScrolling(development, in: app)
        development.tap()
        XCTAssertTrue(app.navigationBars["Development"].waitForExistence(timeout: 10))
        capture("Player development", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        // The closed season says whether a backup was signed, on the practice squad, injured or between teams.
        let yearStatus = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'career-year-status-'")).firstMatch
        var filedStatus = false
        statusSearch: for position in ["QB", "TE", "RB", "WR"] {
            if position != "QB" {
                tap(app.buttons[position], app: app)
            }
            for slot in (2...5).reversed() {
                let backup = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'depth-' AND label BEGINSWITH %@", "\(position)\(slot)")).firstMatch
                guard backup.waitForExistence(timeout: 3) else { continue }
                tap(backup, app: app)
                tap(app.buttons["player-area-Stats"], app: app)
                let history = app.buttons["Career history"]
                // The season table sits above the link, and the list creates rows only near the screen.
                for _ in 0..<2 where !history.waitForExistence(timeout: 3) { app.swipeUp() }
                if history.exists {
                    tap(history, app: app)
                    if yearStatus.waitForExistence(timeout: 3) { filedStatus = true; break statusSearch }
                    app.navigationBars.buttons.element(boundBy: 0).tap()
                }
                app.navigationBars.buttons.element(boundBy: 0).tap()
            }
        }
        XCTAssertTrue(filedStatus, "No listed backup has a season status in his career history.")
        assertVisibleWithoutScrolling(yearStatus, in: app)
        XCTAssertTrue(["weekly check", "Practice squad", "Injury on file"].contains { yearStatus.label.contains($0) }, yearStatus.label)
        capture("Career history season status", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        selectTab("Office", in: app)
        tap(app.buttons["Review expiring contracts"], app: app)
        XCTAssertTrue(app.navigationBars["Expiring contracts"].waitForExistence(timeout: 10))
        capture("Expiring contracts", in: app)
        let expiring = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'expiring-player-'")).firstMatch
        // A tap opens the row's moves: extend, tag or the contract.
        tap(expiring, app: app, pastName: true)
        XCTAssertTrue(app.buttons["Negotiate extension"].waitForExistence(timeout: 10))
        tap(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'expiring-contract-'")).firstMatch, app: app)
        XCTAssertTrue(app.navigationBars["Contract"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["contract-morale"].exists)
        assertVisibleWithoutScrolling(app.buttons["Negotiate extension"], in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    func testRetentionBoardRefreshesQuotesAfterUsingTheTag() throws {
        let app = try launch(fixture: "retention-731", arguments: ["-welcomeTourSeen", "YES"])
        tap(app.buttons["Review expiring contracts"], app: app)
        let board = app.navigationBars["Expiring contracts"]
        XCTAssertTrue(board.waitForExistence(timeout: 10))

        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'expiring-player-'"))
        let first = rows.firstMatch
        XCTAssertTrue(first.waitForExistence(timeout: 10))
        let player = app.buttons[first.identifier]
        let estimates = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Club estimate $"))
        let tagFigures = app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS %@", "Tag $"))
        XCTAssertTrue(estimates.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(tagFigures.firstMatch.waitForExistence(timeout: 10))

        tap(player, app: app, pastName: true)
        let tag = app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", "Franchise tag ·")).firstMatch
        tap(tag, app: app)
        tap(app.buttons["confirm-move"], app: app)
        awaitIdle(app)
        if !board.exists { app.navigationBars.buttons.element(boundBy: 0).tap() }

        XCTAssertTrue(board.waitForExistence(timeout: 10))
        let status = app.descendants(matching: .any)["retention-tag-status"]
        let used = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value BEGINSWITH %@", "Used on "), object: status)
        XCTAssertEqual(XCTWaiter.wait(for: [used], timeout: 10), .completed)
        XCTAssertFalse(player.exists)
        XCTAssertTrue(estimates.firstMatch.waitForExistence(timeout: 10))
        XCTAssertFalse(tagFigures.firstMatch.exists)
    }

    func testFreeAgencyBiddingRoundFromTheOffice() throws {
        // Retention is open, after any dismissal and new job.
        let app = try launch(fixture: "retention-731")
        tap(app.buttons["Open free agency"], app: app)
        tap(app.buttons["End retention and open free agency"], app: app)
        tap(app.buttons["Resolve bidding round 1"], app: app)
        awaitIdle(app)
        tap(app.buttons["Last bidding round"], app: app)
        XCTAssertTrue(app.navigationBars["Bidding results"].waitForExistence(timeout: 15))
        let signing = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'market-result-'")).firstMatch
        tap(signing, app: app, pastName: true)
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'guaranteed'")).firstMatch.waitForExistence(timeout: 10))
        capture("Free agency decision", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    func testDraftPickTradeOfferAndFiledRole() throws {
        // The first bidding round has resolved and the draft has not started.
        let app = try launch(fixture: "draft-731")
        tap(app.buttons["Start the draft"], app: app)
        tap(app.buttons["Begin the draft"], app: app)
        awaitIdle(app)
        tap(app.buttons["Make your draft pick"], app: app)
        let camp = app.buttons["Opening roster"]
        var selections = 0
        var filedRole = ""
        var filedTakeaway = ""
        var watchedTwoPicks = false
        while selections < 24 {
            // Draft day is live (#490): rivals pick one at a time while the GM watches, or he skips to his turn.
            let skip = app.buttons["draft-my-pick"]
            if skip.waitForExistence(timeout: 3) {
                XCTAssertFalse(app.buttons["draft-player"].exists)
                if !watchedTwoPicks {
                    watchedTwoPicks = true
                    XCTAssertTrue(app.buttons["draft-reel-play"].isHittable)
                    let tracker = app.descendants(matching: .any).matching(identifier: "draft-latest-pick").firstMatch
                    XCTAssertTrue(tracker.waitForExistence(timeout: 10))
                    let nextPick = app.buttons["draft-next-pick"]
                    for _ in 0..<2 {
                        let before = tracker.value as? String ?? ""
                        XCTAssertTrue(nextPick.waitForExistence(timeout: 10))
                        XCTAssertTrue(nextPick.isHittable)
                        nextPick.tap()
                        let moved = NSPredicate { _, _ in
                            guard tracker.exists, let value = tracker.value as? String else { return false }
                            return value.hasPrefix("Latest pick:") && value != before
                        }
                        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: moved, object: nil)], timeout: 30), .completed)
                    }
                    capture("Watching the draft", in: app)
                }
                if skip.exists { skip.tap(); awaitIdle(app) }
            }
            if camp.exists { break }
            if app.staticTexts["draft-complete"].exists {
                app.navigationBars.buttons.element(boundBy: 0).tap()
                break
            }
            XCTAssertTrue(app.navigationBars["Draft board"].waitForExistence(timeout: 30))
            // The list's rows need not come in screen order, so take the prospect nearest the top.
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-' AND NOT (identifier BEGINSWITH 'prospect-board-')"))
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
            let topRow = rows.allElementsBoundByIndex.filter { $0.exists }.min { $0.frame.minY < $1.frame.minY } ?? rows.firstMatch
            let candidate = app.buttons[topRow.identifier]
            assertVisibleWithoutScrolling(candidate, in: app)
            if selections == 0 {
                capture("On the clock", in: app)
                let filters = app.buttons["draft-board-filters"]
                tap(filters, app: app)
                XCTAssertEqual(filters.value as? String, "Expanded")
                app.buttons["trade-live-pick"].tap()
                if app.buttons["Build a different trade"].waitForExistence(timeout: 2) {
                    XCTAssertTrue(app.buttons["Accept trade"].exists)
                    XCTAssertTrue(app.buttons["Keep our pick"].exists)
                    app.buttons["Build a different trade"].tap()
                }
                let partner = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'draft-partner-'")).firstMatch
                XCTAssertTrue(partner.waitForExistence(timeout: 10))
                XCTAssertTrue(partner.isHittable)
                XCTAssertTrue(partner.label.contains("#"))
                partner.tap()
                let outgoing = app.buttons["trade-sending"]
                XCTAssertTrue(outgoing.waitForExistence(timeout: 10))
                XCTAssertTrue(outgoing.isHittable)
                XCTAssertTrue((outgoing.value as? String)?.contains("#") == true)
                capture("Offer the current draft pick", in: app)
                outgoing.tap()
                app.buttons["Players"].tap()
                let player = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-player-'")).firstMatch
                XCTAssertTrue(player.waitForExistence(timeout: 10))
                XCTAssertTrue(player.isHittable)
                let selection = app.buttons[player.identifier]
                selection.tap()
                XCTAssertTrue(selection.isSelected)
                selection.tap()
                XCTAssertFalse(selection.isSelected)
                // Both rosters switch in place on the trade table, so one step back leaves the proposal.
                app.navigationBars.buttons.element(boundBy: 0).tap()
                app.buttons["Back to board"].tap()
                XCTAssertEqual(filters.value as? String, "Expanded")
                tap(filters, app: app)
                // The filters fold away with an animation; the first prospect is hittable once it settles.
                let settled = NSPredicate { _, _ in candidate.isHittable }
                XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: settled, object: nil)], timeout: 5), .completed,
                               "\(candidate.identifier) at \(candidate.frame), filters \(filters.value as? String ?? "-")")
            }
            let row = app.buttons[candidate.identifier]
            XCTAssertTrue(row.isEnabled)
            row.tap()
            let report = app.navigationBars["Scouting report"]
            XCTAssertTrue(report.waitForExistence(timeout: 20))
            let pick = app.buttons["draft-player"]
            XCTAssertTrue(pick.isHittable)
            XCTAssertTrue(app.frame.contains(pick.frame))
            if selections == 0 {
                let draftLabel = pick.label
                let pin = app.buttons["pin-prospect"]
                XCTAssertEqual(pin.label, "Pin to board")
                tap(pin, app: app)
                awaitIdle(app)
                XCTAssertEqual(pin.label, "Remove pin")
                tap(app.buttons["Back to board"], app: app)

                let recommendation = app.buttons["top-of-board"]
                let name = String(draftLabel.dropFirst("Draft ".count))
                let refreshed = NSPredicate(format: "label CONTAINS %@ AND label CONTAINS %@", "Top pin:", name)
                XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: refreshed, object: recommendation)],
                                              timeout: 10), .completed)
                tap(recommendation, app: app)
                XCTAssertTrue(report.waitForExistence(timeout: 10))
                XCTAssertEqual(pick.label, draftLabel)
                tap(pin, app: app)
                awaitIdle(app)
                XCTAssertEqual(pin.label, "Pin to board")

                capture("Draft decision", in: app)
                let depth = app.buttons["prospect-position-depth"]
                XCTAssertTrue(depth.isHittable)
                XCTAssertLessThan(depth.frame.maxY, pick.frame.minY)
                depth.tap()
                let supply = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Draft supply ·'")).firstMatch
                // A deep position room lists every player first, so the supply line can start below the fold.
                scrollUntilShown(supply, in: app)
                XCTAssertTrue(supply.waitForExistence(timeout: 5))
                scrollBackTo(depth, in: app)
                depth.tap()
                let menu = app.buttons["prospect-board-role"]
                scrollBackTo(menu, in: app)
                XCTAssertTrue(menu.isHittable)
                XCTAssertLessThan(menu.frame.maxY, pick.frame.minY)
                menu.tap()
                let alternate = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'file-alternate-role-'")).firstMatch
                XCTAssertTrue(alternate.waitForExistence(timeout: 10))
                filedRole = alternate.label
                tap(alternate, app: app)
                awaitIdle(app)
                XCTAssertEqual(menu.value as? String, filedRole)
            }
            let film = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'study-film-'")).firstMatch
            if film.exists && film.isEnabled { tap(film, app: app); awaitIdle(app) }
            XCTAssertTrue(pick.isHittable, "The pick stays available while reading the report.")
            if selections == 0 {
                let brief = app.staticTexts["scout-role-brief"]
                // Studying film leaves the report on a lower row in the lazy list.
                for _ in 0..<6 where !brief.exists { app.swipeDown(velocity: .slow) }
                XCTAssertTrue(brief.waitForExistence(timeout: 10))
                filedTakeaway = brief.label
                XCTAssertFalse(filedTakeaway.isEmpty)
            }
            pick.tap()
            tap(app.buttons["confirm-move"], app: app)
            awaitIdle(app)
            let closed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: report)
            XCTAssertEqual(XCTWaiter.wait(for: [closed], timeout: 30), .completed)
            selections += 1
            if selections == 1 {
                tap(app.buttons["Draft tracker"], app: app)
                let ours = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'selected-prospect-'")).firstMatch
                tap(ours, app: app)
                XCTAssertTrue(app.navigationBars["Scouting report"].waitForExistence(timeout: 10))
                XCTAssertFalse(app.buttons["draft-player"].exists)
                XCTAssertTrue(app.staticTexts["draft-role-projection"].label.contains(filedRole))
                let archivedBrief = app.staticTexts["scout-role-brief"]
                for _ in 0..<6 where !archivedBrief.exists { app.swipeUp(velocity: .slow) }
                XCTAssertTrue(archivedBrief.waitForExistence(timeout: 10))
                XCTAssertEqual(archivedBrief.label, filedTakeaway)
                app.navigationBars.buttons.element(boundBy: 0).tap()
                tap(app.buttons["All selections"], app: app)
                XCTAssertTrue(app.navigationBars["Draft tracker"].exists)
                app.navigationBars.buttons.element(boundBy: 0).tap()
            }
        }
        XCTAssertTrue(watchedTwoPicks)
        XCTAssertGreaterThan(selections, 0)
        // Camp opens with its development report (#267): the drafted rookies take their first camp step.
        let campReport = app.buttons["camp-report"]
        XCTAssertTrue(campReport.waitForExistence(timeout: 30))
        tap(campReport, app: app)
        XCTAssertTrue(app.navigationBars["Training camp"].waitForExistence(timeout: 10))
        // The report opens on the club's own movers; the battles and the league's camp stories are one tap away.
        XCTAssertTrue(app.buttons["Our camp"].waitForExistence(timeout: 10))
        capture("Camp report", in: app)
        // The tab bar also has a League button, so the camp switch is named.
        let campView = app.segmentedControls["camp-view"]
        tap(campView.buttons["League"], app: app)
        tap(campView.buttons["Battles"], app: app)
        XCTAssertTrue(app.buttons["position-chip-QB"].waitForExistence(timeout: 10))
        capture("Camp battles", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        // The finished draft leads to camp and its proposed roster.
        tap(camp, app: app)
        XCTAssertTrue(app.navigationBars["Opening roster"].waitForExistence(timeout: 30))
    }

    func testBoardFilterRowsOpenMenusAndScoutReportsInBothAppearances() throws {
        for appearance in ["light", "dark"] {
            let app = try launch(fixture: "week1-31", arguments: ["-appearance", appearance])
            selectTab("Personnel", in: app)
            tap(app.buttons["College scouting and draft"], app: app)
            let filters = app.buttons["draft-board-filters"]
            assertVisibleWithoutScrolling(filters, in: app)
            XCTAssertEqual(filters.value as? String, "Collapsed")
            XCTAssertGreaterThanOrEqual(filters.frame.height, 44)
            tap(filters, app: app)
            XCTAssertEqual(filters.value as? String, "Expanded")

            let position = app.buttons["board-position"]
            XCTAssertTrue(position.waitForExistence(timeout: 5))
            XCTAssertGreaterThanOrEqual(position.frame.minY, filters.frame.maxY)
            tap(position, app: app)
            tap(app.buttons["QB"], app: app)
            XCTAssertEqual(position.value as? String, "QB")
            XCTAssertEqual(filters.value as? String, "Expanded")
            waitForBrightness(app, dark: appearance == "dark", "The draft board did not use \(appearance) appearance.")
            capture("Expanded draft board filters in \(appearance)", in: app)

            let firstProspect = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'")).firstMatch
            if appearance == "light" {
                XCTAssertTrue(firstProspect.waitForExistence(timeout: 10))
                let publicFirst = firstProspect.identifier
                let order = app.buttons["board-order"]
                for reading in ["Staff projection", "Potential"] {
                    tap(order, app: app)
                    tap(app.buttons[reading], app: app)
                    XCTAssertEqual(order.value as? String, reading)
                    let reviewed = XCTNSPredicateExpectation(
                        predicate: NSPredicate(format: "exists == YES AND label CONTAINS %@", "Overall ·"), object: firstProspect)
                    XCTAssertEqual(XCTWaiter.wait(for: [reviewed], timeout: 15), .completed)
                }
                tap(order, app: app)
                tap(app.buttons["Public board"], app: app)
                XCTAssertTrue(firstProspect.waitForExistence(timeout: 10))
                XCTAssertEqual(firstProspect.identifier, publicFirst)
            }
            tap(firstProspect, app: app)
            XCTAssertTrue(app.navigationBars["Scouting report"].waitForExistence(timeout: 10))
            let depth = app.buttons["prospect-position-depth"]
            tap(depth, app: app)
            XCTAssertEqual(depth.value as? String, "Expanded")
            let supply = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'Draft supply ·'")).firstMatch
            XCTAssertTrue(supply.waitForExistence(timeout: 5))
            let evidence = app.buttons["Scout’s evidence"]
            // The open depth list pushes the evidence below the fold of the lazy report.
            scrollUntilShown(evidence, in: app)
            XCTAssertTrue(evidence.waitForExistence(timeout: 5))
            XCTAssertEqual(evidence.value as? String, "Collapsed")
            capture("Expanded prospect depth in \(appearance)", in: app)
            scrollBackTo(depth, in: app)
            depth.tap()
            XCTAssertEqual(depth.value as? String, "Collapsed")
            XCTAssertFalse(supply.exists)

            // The scouting sheet pins the Pin action below its scrollable report.
            let pin = app.buttons["pin-prospect"]
            XCTAssertTrue(pin.waitForExistence(timeout: 10))
            revealBetweenBars(top: evidence, bottom: evidence, in: app, above: pin)
            XCTAssertTrue(evidence.isHittable)
            XCTAssertGreaterThanOrEqual(onPixelGrid(evidence.frame.minY), onPixelGrid(app.navigationBars.firstMatch.frame.maxY))
            XCTAssertLessThanOrEqual(onPixelGrid(evidence.frame.maxY), onPixelGrid(pin.frame.minY))
            evidence.coordinate(withNormalizedOffset: CGVector(dx: 0.72, dy: 0.5)).tap()
            let expanded = NSPredicate(format: "value == %@", "Expanded")
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: expanded, object: evidence)],
                                          timeout: 10), .completed)
            app.terminate()
        }
    }

    func testCutdownAndOpeningDayFromCamp() throws {
        // The draft is complete and camp has not played an exhibition.
        let app = try launch(fixture: "camp-731")
        let camp = app.buttons["Opening roster"]
        tap(camp, app: app)
        XCTAssertTrue(app.navigationBars["Opening roster"].waitForExistence(timeout: 30))
        let approve = app.buttons["approve-cutdown"]
        XCTAssertTrue(approve.waitForExistence(timeout: 10))
        XCTAssertTrue(approve.isHittable)
        // An incumbent who played last regular season shows that dated workload beside his cutdown decision.
        // The staff's cuts open first. Veterans who played last season are sure to be among the keeps.
        tap(app.buttons["Sign"], app: app)
        tap(app.buttons["Keep"], app: app)
        let worked = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'cutdown-worked-'")).firstMatch
        tap(worked, app: app, pastName: true)
        let workload = app.staticTexts.matching(NSPredicate(format: "label MATCHES '[0-9]{4} regular season · [0-9].*'")).firstMatch
        let playerFile = app.buttons.matching(NSPredicate(format: "label == 'Player file'")).firstMatch
        XCTAssertTrue(workload.waitForExistence(timeout: 10))
        // The expanded row may open near either bar. Move it until the whole decision reads in place.
        _ = playerFile.waitForExistence(timeout: 3)
        revealBetweenBars(top: workload, bottom: playerFile, in: app)
        // The approval is pinned above the tab bar, so the decision also has to clear it.
        for _ in 0..<4 where playerFile.frame.maxY > approve.frame.minY - 8 {
            let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.4))
            start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: approve.frame.minY - playerFile.frame.maxY - 24)),
                        withVelocity: .slow, thenHoldForDuration: 0.3)
        }
        assertVisibleWithoutScrolling(workload, in: app)
        assertVisibleWithoutScrolling(playerFile, in: app)
        XCTAssertLessThan(workload.frame.maxY, playerFile.frame.minY)
        capture("Cutdown incumbent's previous season", in: app)
        playerFile.tap()
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        tap(app.buttons["player-area-Stats"], app: app)
        XCTAssertTrue(app.descendants(matching: .any)["player-season-headline"].waitForExistence(timeout: 10))
        capture("Player file from the cutdown", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.navigationBars["Opening roster"].waitForExistence(timeout: 10))
        XCTAssertTrue(approve.isHittable)

        // The healthy starting center remains a keep while his protection changes.
        let center = app.descendants(matching: .any)["cutdown-worked-1826"]
        tap(center, app: app)
        let protection = app.buttons["cutdown-protection-1826"]
        func waitForProtection(_ label: String) {
            let ready = NSPredicate { _, _ in protection.exists && protection.label == label && protection.isEnabled }
            XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: ready, object: nil)], timeout: 25),
                           .completed)
        }
        waitForProtection("Protect roster spot")
        tap(protection, app: app)
        waitForProtection("Let staff decide")
        tap(protection, app: app)
        waitForProtection("Protect roster spot")
        XCTAssertTrue(approve.isEnabled)
        approve.tap()
        tap(app.buttons["confirm-move"], app: app)
        awaitIdle(app)
        // Approving the roster immediately after the draft leaves three exhibitions to simulate.
        tap(app.buttons["Sim to opening day"], app: app)
        tap(app.buttons["Begin the season"], app: app)
        XCTAssertTrue(app.buttons["Advance week 1"].waitForExistence(timeout: 90))
        selectTab("League", in: app)
        // The standings open on the GM's conference; club 1 plays in the Continental.
        tap(app.segmentedControls.buttons["Continental"], app: app)
        tap(app.buttons["standings-club-1"], app: app)
        let decision = app.staticTexts.matching(NSPredicate(format: "label CONTAINS 'earned a starting job ahead of'")).firstMatch
        for _ in 0..<8 where !decision.exists || !decision.isHittable { app.swipeUp() }
        XCTAssertTrue(decision.waitForExistence(timeout: 15))
        capture("Opening depth chart decision", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
    }

    func testRecordBookFiltersAndClubCareerLeaders() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["League almanac"], app: app)
        XCTAssertTrue(app.navigationBars["League almanac"].waitForExistence(timeout: 15))
        openAlmanac("Records", in: app)

        func seeRecords(_ title: String) {
            let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH %@", "record-entry-\(title)-"))
            XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 25), "Missing \(title) record")
        }
        seeRecords("Single season")
        let spans = app.segmentedControls["record-book-span"]
        tap(spans.buttons["Single game"], app: app)
        tap(spans.buttons["Career"], app: app)
        seeRecords("Career")
        tap(spans.buttons["Single game"], app: app)
        seeRecords("Single game")

        openAlmanac("History", in: app)
        tap(app.buttons["Club histories"], app: app)
        tap(app.buttons["club-history-0"], app: app)
        let leader = app.buttons["club-career-leader-Passing yards"]
        for _ in 0..<5 where !leader.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(leader.waitForExistence(timeout: 25))
        XCTAssertTrue(leader.label.contains("Passing yards"))
        tap(app.buttons["Club record book"], app: app)
        seeRecords("Single season")
    }

    func testRetiredPlayersKeepTheClubFilterAndCareerLinks() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["League almanac"], app: app)
        openAlmanac("History", in: app)
        tap(app.buttons["Retired players"], app: app)
        let rival = app.buttons["retired-player-2917"]
        let own = app.buttons["retired-player-1833"]
        let sought = app.buttons["retired-player-1829"]
        func waitUntilHidden(_ row: XCUIElement) {
            let hidden = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == false"), object: row)
            XCTAssertEqual(XCTWaiter.wait(for: [hidden], timeout: 10), .completed, row.identifier)
        }
        XCTAssertTrue(rival.waitForExistence(timeout: 15))
        let clubOnly = app.switches["My club only"]
        if !clubOnly.isHittable { app.swipeDown() }
        XCTAssertTrue(clubOnly.waitForExistence(timeout: 10))
        XCTAssertTrue(clubOnly.isHittable)
        XCTAssertEqual(clubOnly.value as? String, "0")
        // SwiftUI exposes a full-width row, but the switch control is on the right.
        clubOnly.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        let enabled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == '1'"), object: clubOnly)
        XCTAssertEqual(XCTWaiter.wait(for: [enabled], timeout: 10), .completed)
        waitUntilHidden(rival)
        XCTAssertTrue(own.waitForExistence(timeout: 10))

        let seasons = app.buttons["retired-sort-Sea"]
        tap(seasons, app: app)
        XCTAssertTrue(seasons.isSelected)
        XCTAssertTrue(own.waitForExistence(timeout: 10))
        waitUntilHidden(rival)

        let search = app.searchFields["Player, position, last club or year"]
        if !search.isHittable { app.swipeDown() }
        tap(search, app: app)
        let miss = "NoMatchingRetiree"
        search.typeText(miss)
        waitUntilHidden(own)
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: miss.count) + "Pablo Andrade")
        XCTAssertTrue(sought.waitForExistence(timeout: 10))
        waitUntilHidden(own)
        tap(sought, app: app)
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
    }

    func testLegacyHonorsFromLeagueHistoryAndSeason() throws {
        let app = try launch(fixture: "week1-918-first")
        selectTab("League", in: app)
        tap(app.buttons["League almanac"], app: app)
        openAlmanac("Awards", in: app)
        let quarterback = app.buttons["season-honoree-QB-2303"]
        _ = quarterback.waitForExistence(timeout: 15)
        // The awards and the vote sit above the All-Pro table, which the list builds as it scrolls.
        for _ in 0..<4 where !quarterback.exists { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(quarterback.waitForExistence(timeout: 15))

        openAlmanac("History", in: app)
        tap(app.buttons["season-history-2025"], app: app)
        let link = app.buttons["All-Pro and Pro Bowl"]
        for _ in 0..<4 where !link.isHittable { app.swipeUp(velocity: .slow) }
        tap(link, app: app)
        XCTAssertTrue(quarterback.waitForExistence(timeout: 15))

        tap(quarterback, app: app)
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        tap(app.buttons["player-area-Stats"], app: app)
        let careerHistory = app.buttons["Career history"]
        for _ in 0..<4 where !careerHistory.isHittable { app.swipeUp(velocity: .slow) }
        tap(careerHistory, app: app)
        XCTAssertTrue(app.navigationBars["Career history"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["2025 · First-team All-Pro · QB"].waitForExistence(timeout: 15))
    }

    func testTransactionHistoryShowsTheSelectedSeason() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["League almanac"], app: app)
        openAlmanac("History", in: app)
        tap(app.buttons["Transaction history"], app: app)
        // The League wire opens on its Moves tab at the latest league year, newest move first.
        XCTAssertTrue(app.navigationBars["League wire"].waitForExistence(timeout: 10))
        let year = app.staticTexts["wire-year"]
        XCTAssertTrue(year.waitForExistence(timeout: 10))
        XCTAssertEqual(year.label, "2026")
        let current = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "Samuel Farley")).firstMatch
        XCTAssertTrue(current.waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts.matching(NSPredicate(format: "label ==[c] %@", "Championship")).firstMatch.exists)
        XCTAssertFalse(app.buttons["wire-year-next"].isEnabled)

        tap(app.buttons["wire-year-previous"], app: app)
        let earlier = NSPredicate(format: "label == %@", "2025")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: earlier, object: year)], timeout: 10), .completed)
        let previous = app.staticTexts.matching(NSPredicate(format: "label CONTAINS %@", "André Hart")).firstMatch
        XCTAssertTrue(previous.waitForExistence(timeout: 15))
        XCTAssertFalse(current.exists)
    }

    func testLeagueWireCountsMovesByKindAndShowsTheGMCareerAndCoachingHires() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["League almanac"], app: app)
        openAlmanac("History", in: app)
        tap(app.buttons["GM career"], app: app)
        XCTAssertTrue(app.navigationBars["League wire"].waitForExistence(timeout: 10))
        let tenure = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'gm-tenure-'")).firstMatch
        XCTAssertTrue(tenure.waitForExistence(timeout: 20))
        XCTAssertTrue(app.staticTexts["Career log"].firstMatch.waitForExistence(timeout: 10)
                      || app.staticTexts["CAREER LOG"].firstMatch.exists)

        let tabs = app.segmentedControls["wire-tabs"]
        tabs.buttons["Moves"].tap()
        let all = app.buttons["wire-moves-All"]
        XCTAssertTrue(all.waitForExistence(timeout: 20))
        let move = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'wire-move-'")).firstMatch
        XCTAssertTrue(move.waitForExistence(timeout: 20))
        let leagueCount = all.label
        // Every kind's tile counts fewer rows than All, and choosing one keeps player rows on screen.
        let released = app.buttons["wire-moves-Released"]
        if released.waitForExistence(timeout: 5) {
            released.tap()
            XCTAssertTrue(released.isSelected)
            XCTAssertTrue(move.waitForExistence(timeout: 10))
            all.tap()
        }
        let club = app.descendants(matching: .any).matching(identifier: "wire-moves-my-club").firstMatch
        XCTAssertTrue(club.waitForExistence(timeout: 5))
        club.tap()
        let clubCount = NSPredicate(format: "label != %@ AND label != %@", leagueCount, "All, 0")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: clubCount, object: all)], timeout: 10), .completed)
        XCTAssertTrue(move.waitForExistence(timeout: 10))
        club.tap()
        let restoredCount = NSPredicate(format: "label == %@", leagueCount)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: restoredCount, object: all)], timeout: 10), .completed)

        tabs.buttons["Coaches"].tap()
        XCTAssertTrue(app.buttons["wire-filter-Head coach"].waitForExistence(timeout: 10))
        tabs.buttons["News"].tap()
        XCTAssertTrue(app.buttons["wire-filter-Contracts"].waitForExistence(timeout: 20))
        tabs.buttons["Retired"].tap()
        XCTAssertTrue(app.switches["Hall of Fame only"].waitForExistence(timeout: 20))
    }

    func testLeagueHistoryAfterTheSeason() throws {
        let app = try launch(fixture: "review-731")
        selectTab("League", in: app)
        tap(app.buttons["League almanac"], app: app)
        // The almanac lists every champion on its History tab and opens on the latest season's recap.
        openAlmanac("History", in: app)
        let season = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'season-history-'")).firstMatch
        assertVisibleWithoutScrolling(season, in: app)
        openAlmanac("Recap", in: app)
        let leaders = app.buttons["League leaders"]
        assertVisibleWithoutScrolling(leaders, in: app)
        let finalFilm = app.buttons["Championship film"]
        assertVisibleWithoutScrolling(finalFilm, in: app)
        let mvp = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'season-award-Most valuable player-'")).firstMatch
        tap(mvp, app: app, pastName: true)
        XCTAssertTrue(app.staticTexts["award-season-stats"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Career player card"].exists)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(finalFilm, app: app)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.descendants(matching: .any)["game-day-home-score"].waitForExistence(timeout: 10))
        let reports = app.segmentedControls["game-day-report"]
        XCTAssertTrue(reports.waitForExistence(timeout: 10))
        reports.buttons["Box score"].tap()
        let archivedPasser = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'box-player-'")).firstMatch
        XCTAssertTrue(archivedPasser.waitForExistence(timeout: 10))
        XCTAssertTrue(archivedPasser.label.contains("QB") && archivedPasser.label.contains("TD"))
        tap(archivedPasser, app: app, pastName: true)
        let passing = app.descendants(matching: .any)["stat-line-passing"]
        for _ in 0..<4 where !passing.exists { app.swipeUp() }
        XCTAssertTrue(passing.waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        leaders.tap()
        let first = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "league-leader-[0-9]+")).firstMatch
        assertVisibleWithoutScrolling(first, in: app)
        let passingLeader = first.identifier
        let search = app.searchFields["Find a leader"]
        if !search.isHittable { app.swipeDown() }
        tap(search, app: app)
        let missingName = "NoSuchLeader443"
        search.typeText(missingName)
        XCTAssertTrue(app.descendants(matching: .any)["leaders-no-results"].waitForExistence(timeout: 10))
        search.typeText(String(repeating: XCUIKeyboardKey.delete.rawValue, count: missingName.count))
        XCTAssertTrue(app.buttons[passingLeader].waitForExistence(timeout: 10))
        search.typeText("\n")

        tap(app.buttons["leader-statistic"], app: app)
        tap(app.buttons["Rushing yards"], app: app)
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        tap(first, app: app, pastName: true)
        let total = app.descendants(matching: .any)["league-leader-total"]
        XCTAssertTrue(total.waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Rushing yards"].exists || total.label.contains("Rushing yards"))

        tap(app.buttons["Games"], app: app)
        let appearance = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'player-game-log-entry-'")).firstMatch
        XCTAssertTrue(appearance.waitForExistence(timeout: 15))
        XCTAssertTrue(appearance.isHittable)
    }

    func testSeasonStatsTableSortsSwitchesGroupsAndOpensAPlayersSeasons() throws {
        let app = try launch(fixture: "review-731", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("League", in: app)
        tap(app.segmentedControls.buttons["Stats"], app: app)
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'season-stats-row-'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        assertVisibleWithoutScrolling(rows.firstMatch, in: app)
        XCTAssertTrue(app.buttons["stat-sort-passYards"].isSelected, "Passing yards is the opening sort.")
        capture("Season stats passing", in: app)
        let seasons = app.buttons["season-stats-season"]
        XCTAssertTrue(seasons.waitForExistence(timeout: 10))
        XCTAssertEqual(seasons.value as? String, "2026")

        // Header status and table order update together when the ranking is ready.
        let touchdowns = app.buttons["stat-sort-passTouchdowns"]
        tap(touchdowns, app: app)
        let highest = NSPredicate(format: "value == %@", "Sorted highest first")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: highest, object: touchdowns)],
                                      timeout: 10), .completed)
        let highestRow = rows.firstMatch.identifier
        tap(touchdowns, app: app)
        let lowest = NSPredicate(format: "value == %@", "Sorted lowest first")
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: lowest, object: touchdowns)],
                                      timeout: 10), .completed)
        XCTAssertNotEqual(rows.firstMatch.identifier, highestRow)

        let rushing = app.buttons["stat-group-rushing"]
        for _ in 0..<6 where !rushing.isHittable { app.swipeDown(velocity: .slow) }
        XCTAssertTrue(rushing.isHittable)
        rushing.tap()
        XCTAssertTrue(rushing.isSelected)
        XCTAssertTrue(app.buttons["stat-sort-rushYards"].waitForExistence(timeout: 5))
        XCTAssertTrue(app.buttons["stat-sort-rushYards"].isSelected)
        capture("Season stats rushing", in: app)

        // The row is the pinned name cell. His name opens his file (#500), so tap his rank, ahead of the name.
        rows.firstMatch.coordinate(withNormalizedOffset: CGVector(dx: 0.05, dy: 0.5)).tap()
        let bySeason = app.buttons["season-stats-by-season"]
        tap(bySeason, app: app)
        let season = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-stat-season-'")).firstMatch
        XCTAssertTrue(season.waitForExistence(timeout: 10))
        capture("Player stats by season", in: app)
    }

    func testTeamLeadersOpenFromTheTeamTabAndSwitchToTheLeague() throws {
        let app = try launch(fixture: "review-731", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Team", in: app)
        tap(app.buttons["team-leaders"], app: app)
        XCTAssertTrue(app.navigationBars["Team leaders"].waitForExistence(timeout: 10))
        let leader = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'leader-'")).firstMatch
        XCTAssertTrue(leader.waitForExistence(timeout: 10))
        capture("Team leaders", in: app)
        app.segmentedControls.buttons["League"].tap()
        XCTAssertTrue(app.navigationBars["League leaders"].waitForExistence(timeout: 10))
        XCTAssertTrue(leader.waitForExistence(timeout: 10))
        capture("League leaders", in: app)

        let seasons = app.buttons["leaders-season"]
        XCTAssertEqual(seasons.value as? String, "2026")
        tap(seasons, app: app)
        tap(app.buttons["2025"], app: app)
        XCTAssertEqual(seasons.value as? String, "2025")
        tap(seasons, app: app)
        tap(app.buttons["Career totals"], app: app)
        XCTAssertEqual(seasons.value as? String, "Career totals")
        tap(app.buttons["leaders-full-stats"], app: app)
        let statsSeasons = app.buttons["season-stats-season"]
        XCTAssertTrue(statsSeasons.waitForExistence(timeout: 10))
        XCTAssertEqual(statsSeasons.value as? String, "Career totals")
    }

    func testTop50GameLogShowsPreparedTotals() throws {
        let app = try launch(fixture: "review-731", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Team", in: app)
        tap(app.buttons["team-leaders"], app: app)
        tap(app.segmentedControls.buttons["League"], app: app)
        tap(app.buttons["Top 50 by statistic"], app: app)
        let leagueLeader = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "league-leader-[0-9]+")).firstMatch
        tap(leagueLeader, app: app, pastName: true)
        tap(app.buttons["Games"], app: app)
        let game = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'player-game-log-entry-'")).firstMatch
        XCTAssertTrue(game.waitForExistence(timeout: 20))
        let total = app.staticTexts["Total"]
        for _ in 0..<8 where !total.isHittable { app.swipeUp() }
        XCTAssertTrue(total.isHittable)
    }

    /// The coaching staff, the last game's box score and a player's file are each one tap away (#500).
    func testStaffLastGameAndPlayerNamesAreOneTapAway() throws {
        let app = try launch(fixture: "week2-918")
        selectTab("Office", in: app)
        // The staff opens from the Office's first screen.
        tap(app.buttons["office-staff"], app: app)
        XCTAssertTrue(app.navigationBars["Staff"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'staff-member-'")).firstMatch
            .waitForExistence(timeout: 10))
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // The last game sits on the desk and opens on its box score.
        let lastGame = app.buttons["office-last-game"]
        tap(lastGame, app: app, pastName: true)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 10))
        let boxPlayer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'box-player-'")).firstMatch
        XCTAssertTrue(boxPlayer.waitForExistence(timeout: 20), "The last game opens on the box score.")
        capture("Last game box score from the Office", in: app)
        // A name in a box score row opens the player's file. The rest of the row still opens his game.
        boxPlayer.coordinate(withNormalizedOffset: CGVector(dx: 0.2, dy: 0.5)).tap()
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 20))
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(boxPlayer.waitForExistence(timeout: 10))
        tap(boxPlayer, app: app, pastName: true)
        XCTAssertTrue(app.staticTexts["individual-game-line"].waitForExistence(timeout: 10))

        // A name in the payroll table opens the file. The rest of the row still opens the contract.
        selectTab("Personnel", in: app)
        let paid = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'payroll-player-'")).firstMatch
        XCTAssertTrue(paid.waitForExistence(timeout: 10))
        paid.coordinate(withNormalizedOffset: CGVector(dx: 0.22, dy: 0.3)).tap()
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        capture("Player file from a payroll name", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(paid.waitForExistence(timeout: 10))
        tap(paid, app: app, pastName: true)
        XCTAssertTrue(app.navigationBars["Contract"].waitForExistence(timeout: 10))

        // The staff also opens from the Team tab.
        selectTab("Team", in: app)
        tap(app.buttons["team-staff"], app: app)
        XCTAssertTrue(app.navigationBars["Staff"].waitForExistence(timeout: 10))
    }

    func testOfficeFiguresScoresAndLeagueNewsOpenTheirScreens() throws {
        let app = try launch(fixture: "week2-918")
        selectTab("Office", in: app)
        func goBack() { app.navigationBars.buttons.element(boundBy: 0).tap() }

        // Each figure on the Office opens the screen behind it (#520).
        tap(app.buttons["office-cap-room"], app: app)
        XCTAssertTrue(app.navigationBars["Payroll"].waitForExistence(timeout: 10))
        goBack()
        tap(app.buttons["office-active-roster"], app: app)
        XCTAssertTrue(app.descendants(matching: .any)["roster-sort-order"].firstMatch.waitForExistence(timeout: 20),
                      "The roster figure opens the roster table.")
        goBack()
        tap(app.buttons["office-injured"], app: app)
        XCTAssertTrue(app.navigationBars["Medical report"].waitForExistence(timeout: 10))
        goBack()
        tap(app.buttons["office-season-strip"], app: app)
        XCTAssertTrue(app.navigationBars["Season schedule"].waitForExistence(timeout: 10))
        goBack()

        // A score on the news desk opens that game.
        tap(app.segmentedControls["office-desk"].buttons["News"], app: app)
        let score = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'office-score-'")).firstMatch
        tap(score, app: app)
        XCTAssertTrue(app.navigationBars["Game film"].waitForExistence(timeout: 20))
        capture("Box score from an Office score", in: app)
        goBack()

        // The League wire opens from the League tab as well (#518).
        selectTab("League", in: app)
        tap(app.buttons["league-wire"], app: app)
        XCTAssertTrue(app.navigationBars["League wire"].waitForExistence(timeout: 15))
    }

    func testStaffTableOpensACoachFileAndAnAppointment() throws {
        let app = try launch(fixture: "week1-918-first", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Office", in: app)
        // The staff link sits on the Office desk's Club list (#481).
        tap(app.segmentedControls["office-desk"].buttons["Club"], app: app)
        tap(app.buttons["Manage staff"], app: app)
        XCTAssertTrue(app.navigationBars["Staff"].waitForExistence(timeout: 10))
        let coaches = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'staff-member-'"))
        XCTAssertTrue(coaches.firstMatch.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(coaches.count, 5, "The coaches on the staff are rows of one table.")
        for figure in ["Teaching", "adaptability", "evaluation", "a year"] {
            XCTAssertTrue((coaches.firstMatch.value as? String)?.contains(figure) == true, "\(figure) is missing from the row.")
        }
        XCTAssertTrue(app.descendants(matching: .any)["staff-budget-room"].exists)
        capture("Staff table", in: app)
        // The three ratings are explained in words on the same screen.
        let key = app.descendants(matching: .any)["staff-rating-key"]
        for _ in 0..<4 where !key.exists { app.swipeUp() }
        XCTAssertTrue(key.exists, "The staff table explains what the ratings mean.")
        capture("Staff rating key", in: app)
        for _ in 0..<4 { app.swipeDown() }

        app.segmentedControls.buttons["Schemes"].tap()
        capture("Staff schemes", in: app)
        app.segmentedControls.buttons["Moves"].tap()
        capture("Staff moves", in: app)
        app.segmentedControls.buttons["Staff"].tap()

        tap(coaches.firstMatch, app: app)
        let replace = app.buttons["staff-replace"]
        XCTAssertTrue(replace.waitForExistence(timeout: 10), "A coach file ends in the action that replaces him.")
        capture("Coach file", in: app)
        replace.tap()
        let candidates = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'staff-candidate-'"))
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 10), "A head coach can always be replaced from within.")
        capture("Staff candidates", in: app)
        app.segmentedControls.buttons["Pay"].tap()
        XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 10))
        tap(candidates.firstMatch, app: app)
        let appoint = app.buttons["staff-appoint"]
        XCTAssertTrue(appoint.waitForExistence(timeout: 10))
        XCTAssertTrue(app.navigationBars["Appointment"].exists)
        capture("Staff appointment", in: app)
        // The appointment either fits the owner's budget or says that it does not.
        if appoint.isEnabled {
            appoint.tap()
            XCTAssertTrue(candidates.firstMatch.waitForExistence(timeout: 30), "An appointment returns to the candidates.")
        } else {
            XCTAssertTrue(app.staticTexts["staff-hire-blocked"].exists, "A blocked appointment says why.")
        }
    }

    func testOriginalScoutingFileShowsSavedRookieWorkload() throws {
        let app = try launch(fixture: "week2-918-first", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Team", in: app)
        tap(app.buttons["Roster"], app: app)
        tap(app.buttons["roster-position"], app: app)
        tap(app.buttons["QB"], app: app)
        tap(app.buttons["roster-3026174"], app: app)
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        tap(app.buttons["player-area-Development"], app: app)
        tap(app.buttons["Original scouting file"], app: app)
        XCTAssertTrue(app.navigationBars["Original scouting file"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["draft-overview-0"].waitForExistence(timeout: 15))

        tap(app.buttons["Scouting evidence"], app: app)
        let originalPick = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "Pick #136 · ")).firstMatch
        let heading = app.staticTexts["draft-overview-0"]
        XCTAssertTrue(heading.label.hasPrefix("Pick #136 · ") || originalPick.waitForExistence(timeout: 10))
        let workload = app.staticTexts.matching(NSPredicate(
            format: "label BEGINSWITH %@ AND label CONTAINS %@", "2026 rookie workload through Week 1", "snaps"
        )).firstMatch
        for _ in 0..<5 where !workload.exists { app.swipeUp() }
        XCTAssertTrue(workload.waitForExistence(timeout: 10))
    }

    func testRosterTableListsEveryPlayerSortsAndOpensAPlayerFile() throws {
        let app = try launch(fixture: "week1-918-first", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Team", in: app)
        let roster = app.buttons["Roster"]
        assertVisibleWithoutScrolling(roster, in: app)
        roster.tap()
        let rows = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'roster-' AND NOT identifier BEGINSWITH 'roster-sort-' AND identifier != 'roster-position'"))
        XCTAssertTrue(rows.firstMatch.waitForExistence(timeout: 10))
        assertVisibleWithoutScrolling(rows.firstMatch, in: app)
        XCTAssertTrue(rows.firstMatch.label.hasPrefix("QB1 "), "The table opens in depth chart order.")
        for figure in ["Age", "Overall", "Potential", "Cap hit", "Contract years left"] {
            XCTAssertTrue((rows.firstMatch.value as? String)?.contains(figure) == true, "\(figure) is missing from the row.")
        }
        XCTAssertTrue(app.buttons["roster-sort-order"].isSelected)
        let firstInDepthOrder = rows.firstMatch.identifier
        capture("Roster table", in: app)

        // A heading tap re-ranks the whole roster by that figure.
        let cap = app.buttons["roster-sort-capHit"]
        XCTAssertTrue(cap.exists)
        cap.tap()
        XCTAssertTrue(cap.isSelected)
        XCTAssertEqual(cap.value as? String, "Sorted highest first")
        capture("Roster table by cap hit", in: app)

        let readyToReverse = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            cap.isHittable && rows.firstMatch.isHittable
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [readyToReverse], timeout: 10), .completed,
                       "Cap visible: \(cap.isHittable), frame: \(cap.frame); first row visible: \(rows.firstMatch.isHittable), frame: \(rows.firstMatch.frame)")
        XCTAssertEqual(app.buttons.matching(identifier: "roster-sort-capHit").count, 1)
        assertVisibleWithoutScrolling(rows.firstMatch, in: app)
        let highestCap = rows.firstMatch.identifier
        XCTAssertNotEqual(highestCap, firstInDepthOrder, "The fixture's highest cap hit is outside the first depth-chart row.")
        cap.tap()
        let reversed = XCTNSPredicateExpectation(predicate: NSPredicate(format: "identifier != %@", highestCap),
                                                    object: rows.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [reversed], timeout: 10), .completed)
        XCTAssertEqual(cap.value as? String, "Sorted lowest first")
        assertVisibleWithoutScrolling(rows.firstMatch, in: app)
        tap(app.buttons["roster-position"], app: app)
        tap(app.buttons["QB"], app: app)
        let quarterback = XCTNSPredicateExpectation(predicate: NSPredicate(format: "label BEGINSWITH 'QB'"),
                                                       object: rows.firstMatch)
        XCTAssertEqual(XCTWaiter.wait(for: [quarterback], timeout: 10), .completed)
        XCTAssertTrue(cap.isSelected, "Changing the position keeps the chosen sort.")

        rows.firstMatch.tap()
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        // A file opened from the table steps through the table's players in its order.
        let fileCard = app.descendants(matching: .any).matching(identifier: "player-card").firstMatch
        XCTAssertTrue(fileCard.waitForExistence(timeout: 10))
        let firstFile = fileCard.label
        XCTAssertFalse(app.buttons["player-previous"].isEnabled, "The first player has nobody before him.")
        app.buttons["player-next"].tap()
        XCTAssertTrue(app.buttons["player-previous"].isEnabled)
        XCTAssertNotEqual(fileCard.label, firstFile, "The next arrow must open the next player's file.")
        capture("Player file stepped from the roster table", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(cap.waitForExistence(timeout: 10), "The roster table stays open after a player file.")
        app.buttons["Depth chart"].tap()
        XCTAssertTrue(app.buttons["return-depth"].waitForExistence(timeout: 10))
    }

    func testPlayerFileAreasAndReleaseWithCapConsequences() throws {
        let app = try launch(fixture: "week1-918-first", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("Team", in: app)
        let backup = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'depth-' AND label BEGINSWITH 'QB2'")).firstMatch
        tap(backup, app: app)
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        func part(_ identifier: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        }
        // The card that opens the file carries the overall and the potential read, with the ratings under it.
        let card = part("player-card")
        XCTAssertTrue(card.waitForExistence(timeout: 10))
        assertVisibleWithoutScrolling(card, in: app)
        XCTAssertTrue(card.label.localizedCaseInsensitiveContains("potential"), card.label)
        let ratings = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'player-rating-'"))
        XCTAssertTrue(ratings.firstMatch.waitForExistence(timeout: 10))
        assertVisibleWithoutScrolling(ratings.firstMatch, in: app)
        // The moves for the GM's own player stay pinned under the file in every area.
        XCTAssertTrue(app.buttons["player-contract-desk"].isHittable)
        XCTAssertTrue(app.buttons["release-player"].isHittable)
        capture("Player file ratings", in: app)

        tap(app.buttons["player-area-Stats"], app: app)
        capture("Player file stats", in: app)

        tap(app.buttons["player-area-Development"], app: app)
        XCTAssertTrue(part("player-potential").waitForExistence(timeout: 10))
        XCTAssertTrue(part("player-mentoring").waitForExistence(timeout: 10))
        XCTAssertTrue(part("player-development-outlook").exists)
        XCTAssertTrue(app.buttons["release-player"].isHittable)
        capture("Player file development", in: app)

        tap(app.buttons["player-area-Contract"], app: app)
        XCTAssertTrue(part("contract-salary-remaining").waitForExistence(timeout: 10))
        XCTAssertTrue(part("contract-guaranteed-remaining").exists)
        XCTAssertTrue(part("contract-years").exists)
        capture("Player file contract", in: app)
        // A rostered player's morale sits with his contract priorities, below the terms.
        app.swipeUp()
        XCTAssertTrue(part("player-morale").waitForExistence(timeout: 10))

        // The release shows what it costs first, and can be called off.
        let release = app.buttons["release-player"]
        tap(release, app: app)
        XCTAssertTrue(part("release-cap-years").waitForExistence(timeout: 10))
        XCTAssertTrue(part("release-salary").exists)
        XCTAssertTrue(part("release-guaranteed").exists)
        XCTAssertTrue(part("release-room-after").exists)
        capture("Release cap consequences", in: app)
        app.buttons["keep-player"].tap()
        XCTAssertTrue(release.waitForExistence(timeout: 10))
        tap(release, app: app)
        tap(app.buttons["confirm-release"], app: app)
        awaitIdle(app)
        XCTAssertTrue(part("player-priorities").waitForExistence(timeout: 20))
        XCTAssertFalse(release.exists, "A released player's file must not offer the release again.")
    }

    func testWelcomeTourOnANewIPhoneThenHelpOpensTheScreenItNames() throws {
        // A new iPhone opens on the tour. Walk every step, then confirm it stays away and can be replayed.
        var app = XCUIApplication()
        app.launchArguments = ["-welcomeTourSeen", "NO"]
        app.launch()
        let title = app.staticTexts["welcome-title"]
        XCTAssertTrue(title.waitForExistence(timeout: 20))
        XCTAssertTrue(app.buttons["welcome-skip"].isHittable)
        try app.performAccessibilityAudit(for: .sufficientElementDescription)
        var titles: Set<String> = []
        for step in 1...4 {
            XCTAssertTrue(app.staticTexts["Step \(step) of 4"].waitForExistence(timeout: 5))
            titles.insert(title.label)
            capture("Welcome tour step \(step)", in: app)
            XCTAssertEqual(app.buttons["welcome-back"].exists, step > 1)
            let next = app.buttons["welcome-next"]
            XCTAssertEqual(next.label, step == 4 ? "Start" : "Next")
            next.tap()
        }
        XCTAssertEqual(titles.count, 4, "Each step has its own title.")
        let start = app.buttons["Start a career"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertFalse(title.exists)
        app.terminate()

        app = XCUIApplication()
        app.launch()
        XCTAssertTrue(app.buttons["Start a career"].waitForExistence(timeout: 20))
        XCTAssertFalse(app.staticTexts["welcome-title"].waitForExistence(timeout: 3), "The tour showed a second time.")
        tap(app.buttons["Game guide"], app: app)
        // Before a job is taken the table has no screens to open, so its rows are not buttons.
        XCTAssertTrue(app.staticTexts["Take a job to open these screens. The question mark on each tab brings this table back."].waitForExistence(timeout: 10))
        XCTAssertFalse(app.buttons["help-route-trade"].exists)
        capture("Game guide before a career", in: app)
        tap(app.buttons["replay-welcome-tour"], app: app)
        XCTAssertTrue(app.staticTexts["welcome-title"].waitForExistence(timeout: 10))
        app.buttons["welcome-skip"].tap()
        tap(app.buttons["Glossary"], app: app)
        XCTAssertTrue(app.descendants(matching: .any)["glossary-staffRead"].waitForExistence(timeout: 10))
        capture("Glossary", in: app)
        app.terminate()

        // After the first run the same table sits behind the question mark on every tab, and each row
        // opens the screen it names (#493).
        app = try launch(fixture: "week2-918-first")
        for name in ["Office", "Team", "Personnel", "Game day", "League"] {
            selectTab(name, in: app)
            XCTAssertTrue(app.buttons["help-desk"].waitForExistence(timeout: 15), "\(name) has no help button.")
        }
        tap(app.buttons["help-desk"], app: app)
        XCTAssertTrue(app.navigationBars["Help"].waitForExistence(timeout: 10))
        try app.performAccessibilityAudit(for: .sufficientElementDescription)
        capture("Where to go help", in: app)
        tap(app.buttons["help-route-trade"], app: app)
        XCTAssertTrue(app.navigationBars["Trade desk"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.tabBars.buttons["Personnel"].firstMatch.isSelected)
        capture("Trade desk from help", in: app)
        // A row for a tab's first screen switches tabs and pushes nothing.
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.buttons["help-desk"], app: app)
        tap(app.buttons["help-route-starters"], app: app)
        XCTAssertTrue(app.navigationBars["Depth chart"].waitForExistence(timeout: 20))
        XCTAssertTrue(app.tabBars.buttons["Team"].firstMatch.isSelected)
        // The glossary is the sheet's second table.
        tap(app.buttons["help-desk"], app: app)
        tap(app.buttons["Glossary"], app: app)
        XCTAssertTrue(app.descendants(matching: .any)["glossary-staffRead"].waitForExistence(timeout: 10))
        app.buttons["Done"].tap()
    }

    func testStartACareerAndHireFromTheJobBoard() throws {
        // The one test that still builds a new career from a seed, so the first appointment stays covered.
        let app = XCUIApplication()
        app.launchArguments = Self.tourSeen
        app.launchEnvironment["SUNDAY_CAREER_SEED"] = "918"
        app.launch()
        let start = app.buttons["Start a career"]
        XCTAssertTrue(start.waitForExistence(timeout: 10))
        XCTAssertGreaterThan(start.frame.width, start.frame.height * 2, "Show the button's title beside its icon.")
        capture("Start a career", in: app)
        start.tap()
        XCTAssertTrue(app.navigationBars["New career"].waitForExistence(timeout: 10))
        // Difficulty is three cards: each shows a sample staff read and the time owners give (#493).
        XCTAssertTrue(app.buttons["career-difficulty-standard"].isSelected)
        capture("New career settings", in: app)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .contrast])
        let difficulty = app.buttons["career-difficulty-challenging"]
        XCTAssertTrue(difficulty.exists, app.debugDescription)
        tap(difficulty, app: app)
        XCTAssertTrue(difficulty.isSelected)
        XCTAssertFalse(app.buttons["career-difficulty-standard"].isSelected)
        let sandbox = app.switches["career-sandbox"]
        XCTAssertTrue(sandbox.exists, app.debugDescription)
        XCTAssertEqual(sandbox.value as? String, "0")
        // SwiftUI reports the whole form row as the switch. The control is at its trailing edge.
        sandbox.coordinate(withNormalizedOffset: CGVector(dx: 0.9, dy: 0.5)).tap()
        XCTAssertEqual(sandbox.value as? String, "1")
        tap(app.buttons["Create career"], app: app)
        let accept = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accept '")).firstMatch
        XCTAssertTrue(app.navigationBars["Job offers"].waitForExistence(timeout: 45))
        tap(app.buttons["Careers"], app: app)
        let saved = app.buttons.matching(NSPredicate(format:
            "label BEGINSWITH 'Job interviews' AND label CONTAINS 'Challenging · Sandbox'")).firstMatch
        tap(saved, app: app)
        XCTAssertTrue(app.navigationBars["Job offers"].waitForExistence(timeout: 30))
        let offers = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'job-offer-'"))
        XCTAssertEqual(offers.count, 3)
        for offer in offers.allElementsBoundByIndex {
            XCTAssertTrue(offer.isHittable)
            XCTAssertLessThan(offer.frame.maxY, app.frame.maxY - 20)
        }
        capture("Compare three GM jobs", in: app)
        offers.firstMatch.tap()
        let kits = app.descendants(matching: .any).matching(identifier: "club-uniforms").firstMatch
        XCTAssertTrue(kits.waitForExistence(timeout: 15))
        XCTAssertTrue(kits.label.contains("Home and away uniforms"))
        capture("Club identity at interview", in: app)
        XCTAssertTrue(accept.isHittable)
        // The roster outlook names players by the club staff's read and says nothing is decided yet.
        tap(app.buttons["Roster"], app: app)
        let outlook = app.staticTexts["roster-outlook-intro"]
        for _ in 0..<6 where !(outlook.exists && outlook.isHittable) { app.swipeUp() }
        XCTAssertTrue(outlook.label.contains("after you accept"))
        capture("Roster outlook at interview", in: app)
        tap(accept, app: app)
        XCTAssertTrue(app.buttons["Advance week 1"].waitForExistence(timeout: 30))
        XCTAssertTrue(app.navigationBars["Office"].waitForExistence(timeout: 30))
        let officeRoom = app.descendants(matching: .any)["office-cap-room"].firstMatch
        XCTAssertTrue(officeRoom.waitForExistence(timeout: 10))
        XCTAssertEqual(officeRoom.label, "Cap room")
        let displayedRoom = try XCTUnwrap(officeRoom.value as? String)
        capture("Front office", in: app)
        selectTab("Personnel", in: app)
        XCTAssertTrue(app.navigationBars["Personnel"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.staticTexts["Carried from 2025"].exists)
        XCTAssertTrue(app.staticTexts["Adjusted cap"].exists)
        let payrollRoom = app.descendants(matching: .any)["payroll-cap-room"].firstMatch
        XCTAssertTrue(payrollRoom.waitForExistence(timeout: 10))
        XCTAssertEqual(payrollRoom.label, "Current cap room")
        XCTAssertEqual(try XCTUnwrap(payrollRoom.value as? String), displayedRoom)
        capture("Payroll with cap rollover", in: app)
        // The payroll is a table: overall, cap hit, years and cut savings, sorted by a heading tap.
        let savingsSort = app.buttons["payroll-sort-savings"]
        tap(savingsSort, app: app)
        XCTAssertTrue(savingsSort.isSelected)
        let paid = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'payroll-player-'")).firstMatch
        XCTAssertTrue(paid.waitForExistence(timeout: 10))
        XCTAssertTrue((paid.value as? String)?.contains("Guaranteed remaining") == true)
        capture("Payroll table", in: app)
        // The desk's other tables: expiring deals, fifth-year options and the last bidding round.
        for name in ["Expiring", "Options", "Results"] {
            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", name)).firstMatch, app: app)
            capture("Personnel desk \(name)", in: app)
        }
    }

    func testSavedCareerShelfShowsRecordAndReopens() throws {
        for appearance in ["light", "dark"] {
            var arguments = ["-appearance", appearance]
            if appearance == "dark" {
                arguments += ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraLarge.rawValue]
            }
            let app = try launch(fixture: "week2-918-first", arguments: arguments)
            // The Office's gear opens Settings, whose last button saves and leaves the career (#519).
            tap(app.buttons["career-settings"], app: app)
            tap(app.buttons["exit-to-careers"], app: app)
            let shelf = app.navigationBars["Careers"]
            XCTAssertTrue(shelf.waitForExistence(timeout: 10))
            let fixtureID = "5D0E0002-0000-4000-8000-000000918001"
            let career = app.buttons["saved-career-\(fixtureID)"]
            let export = app.buttons["export-career-\(fixtureID)"]

            func reveal(_ button: XCUIElement, scrollingUp: Bool = true) {
                let distance = app.frame.height * 0.24
                let start = app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.54))
                // Large text stacks these buttons. A lazy shelf can expose one while the other is off screen.
                for direction in scrollingUp ? [-distance, distance] : [distance, -distance] {
                    for _ in 0..<18 {
                        let ceiling = shelf.frame.maxY
                        // The pinned Start a career bar covers the bottom of a long shelf.
                        let bar = app.buttons["Start a career"]
                        let floor = min(app.frame.maxY - 24, bar.exists ? bar.frame.minY - 8 : .greatestFiniteMagnitude)
                        var shift = direction
                        if button.exists {
                            let frame = button.frame
                            let center = frame.midY
                            if center >= ceiling && center <= floor && button.isHittable { return }
                            if !frame.isEmpty && (center < ceiling || center > floor) {
                                shift = max(-distance, min(distance, (ceiling + floor) / 2 - center))
                            }
                        }
                        start.press(forDuration: 0.1, thenDragTo: start.withOffset(CGVector(dx: 0, dy: shift)),
                                    withVelocity: .slow, thenHoldForDuration: 0.25)
                    }
                }
                capture("Could not reveal \(appearance) shelf control", in: app)
                XCTFail("Could not reveal \(button) on the \(appearance) shelf.\n\(app.debugDescription)")
            }

            reveal(career)
            // The row is visible while the shelf reader decodes its saved record.
            // Keep it on screen so scrolling cannot cancel that load.
            let summary = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                career.exists
                    && career.label.hasPrefix("Big Bend Rooks")
                    && career.label.contains("2026 · Week 2")
                    && career.label.contains("2026 record. Wins 0, losses 1, ties 0")
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [summary], timeout: 40), .completed,
                           "The \(appearance) shelf should load the imported Week 2 record.\n\(app.debugDescription)")
            reveal(export)
            let exportTitle = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
                export.exists && export.label == "Export Big Bend Rooks · 2026 · Week 2"
            }, object: nil)
            XCTAssertEqual(XCTWaiter.wait(for: [exportTitle], timeout: 40), .completed,
                           "The \(appearance) shelf should identify the Week 2 export.\n\(app.debugDescription)")
            reveal(career, scrollingUp: false)
            capture("Saved career shelf \(appearance)", in: app)
            career.tap()
            // The reopened career lands on the Office desk (#481): its club card names the checkpoint and the record.
            XCTAssertTrue(app.segmentedControls["office-desk"].waitForExistence(timeout: 30),
                          "The career did not reopen on the Office desk.\n\(app.debugDescription)")
            XCTAssertTrue(app.staticTexts["2026  /  WEEK 2"].waitForExistence(timeout: 10))
            XCTAssertTrue(app.staticTexts["Big Bend Rooks"].exists)
            XCTAssertTrue(app.staticTexts["Record 0–1"].exists || app.staticTexts["Record 0-1"].exists)
            app.terminate()
        }
    }

    func testPromoteBackupQuarterbackAndKeepItAfterRelaunch() throws {
        let app = try launch(fixture: "week1-918-first")
        selectTab("Team", in: app)
        XCTAssertTrue(app.navigationBars["Depth chart"].exists)
        // Every row carries a grip, so the order changes without an edit mode.
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'depth-grip-'")).firstMatch.waitForExistence(timeout: 10))
        let backup = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'depth-' AND label BEGINSWITH 'QB2'")).firstMatch
        let ratedBackup = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "exists == true AND label CONTAINS ' OVR'"), object: backup
        )
        XCTAssertEqual(XCTWaiter.wait(for: [ratedBackup], timeout: 15), .completed)
        let promotedID = backup.identifier
        let originalRead = backup.label
        tap(app.buttons["position-chip-RB"], app: app)
        let runner = app.buttons.matching(NSPredicate(
            format: "identifier MATCHES 'depth-[0-9]+' AND label BEGINSWITH 'RB1' AND label CONTAINS ' OVR'"
        )).firstMatch
        XCTAssertTrue(runner.waitForExistence(timeout: 15))
        tap(app.buttons["position-chip-QB"], app: app)
        let sameRead = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "label == %@", originalRead), object: app.buttons[promotedID]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [sameRead], timeout: 15), .completed)

        let columns = app.segmentedControls["depth-columns"]
        tap(columns.buttons["Skills"], app: app)
        let withSkills = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "value CONTAINS %@", "Arm strength"), object: app.buttons[promotedID]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [withSkills], timeout: 15), .completed)
        tap(columns.buttons["Figures"], app: app)
        let withoutSkills = XCTNSPredicateExpectation(
            predicate: NSPredicate(format: "NOT (value CONTAINS %@)", "Arm strength"), object: app.buttons[promotedID]
        )
        XCTAssertEqual(XCTWaiter.wait(for: [withoutSkills], timeout: 15), .completed)
        tap(backup, app: app)
        tap(app.buttons["Move to first on the depth chart"], app: app)
        awaitIdle(app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        XCTAssertTrue(app.buttons[promotedID].label.hasPrefix("QB1"))
        // The order survives a relaunch that opens the saved career from the shelf.
        app.terminate()
        let relaunched = XCUIApplication()
        relaunched.launchArguments = Self.tourSeen
        relaunched.launch()
        // Another fixture can have the same club and week. Reopen the career that was edited.
        tap(relaunched.buttons["saved-career-5D0E0001-0000-4000-8000-000000918001"], app: relaunched)
        XCTAssertTrue(relaunched.buttons["Advance week 1"].waitForExistence(timeout: 30))
        selectTab("Team", in: relaunched)
        XCTAssertTrue(relaunched.buttons[promotedID].waitForExistence(timeout: 20))
        XCTAssertTrue(relaunched.buttons[promotedID].label.hasPrefix("QB1"))
    }

    /// Auto sort (#586): after a backup is promoted by hand, sorting the position asks first, then puts the
    /// better overall back on top.
    func testAutoSortAsksBeforeReplacingAManualDepthOrder() throws {
        let app = try launch(fixture: "week1-918-first")
        selectTab("Team", in: app)
        XCTAssertTrue(app.navigationBars["Depth chart"].exists)
        func passer(_ job: String) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'depth-' AND label BEGINSWITH %@", job)).firstMatch
        }
        // A depth row reads "QB1 · Name · 82": the last number is the overall.
        func overall(_ row: XCUIElement) -> Int {
            Int(row.label.split(separator: "·").last?.trimmingCharacters(in: .whitespaces).prefix { $0.isNumber } ?? "") ?? 0
        }
        XCTAssertTrue(passer("QB2").waitForExistence(timeout: 10))
        let manual = overall(passer("QB1")) > overall(passer("QB2"))
        if manual {
            tap(passer("QB2"), app: app)
            tap(app.buttons["Move to first on the depth chart"], app: app)
            awaitIdle(app)
            app.navigationBars.buttons.element(boundBy: 0).tap()
            XCTAssertLessThan(overall(passer("QB1")), overall(passer("QB2")))
        }
        tap(app.buttons["auto-sort"], app: app)
        tap(app.buttons["Sort quarterbacks"], app: app)
        if manual {
            // Backing out keeps the order he set.
            let promoted = passer("QB1").identifier
            tap(app.buttons["keep-move"], app: app)
            XCTAssertEqual(passer("QB1").identifier, promoted)
            tap(app.buttons["auto-sort"], app: app)
            tap(app.buttons["Sort quarterbacks"], app: app)
            XCTAssertTrue(app.staticTexts["confirm-move-summary"].waitForExistence(timeout: 10))
            capture("Auto sort confirmation", in: app)
            tap(app.buttons["confirm-move"], app: app)
            awaitIdle(app)
        }
        XCTAssertTrue(passer("QB2").waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(overall(passer("QB1")), overall(passer("QB2")))
        // The whole chart sorts from the same button.
        tap(app.buttons["auto-sort"], app: app)
        tap(app.buttons["Sort the whole depth chart"], app: app)
        if app.buttons["confirm-move"].waitForExistence(timeout: 5) {
            tap(app.buttons["confirm-move"], app: app)
            awaitIdle(app)
        }
        XCTAssertTrue(app.navigationBars["Depth chart"].exists)
        XCTAssertGreaterThanOrEqual(overall(passer("QB1")), overall(passer("QB2")))
    }

    func testScoutDraftBoardAndCompareProspects() throws {
        let app = try launch(fixture: "week1-918-first")
        selectTab("Personnel", in: app)
        tap(app.buttons["College scouting and draft"], app: app)
        XCTAssertTrue(app.navigationBars["Draft board"].exists)
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .dynamicType])
        XCTAssertTrue(app.navigationBars.buttons["search-draft-board"].isHittable)
        capture("Draft board", in: app)
        let prospect = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'")).firstMatch
        let prospectID = prospect.identifier
        tap(prospect, app: app)
        XCTAssertTrue(app.navigationBars["Scouting report"].waitForExistence(timeout: 20))
        capture("Scouting report", in: app)
        let ratings = app.buttons["individual-ratings"]
        assertVisibleWithoutScrolling(ratings, in: app)
        ratings.tap()
        let estimates = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'skill-projection-'"))
        XCTAssertTrue(estimates.firstMatch.waitForExistence(timeout: 10))
        XCTAssertGreaterThanOrEqual(estimates.count, 4)
        for row in estimates.allElementsBoundByIndex { assertVisibleWithoutScrolling(row, in: app) }
        tap(app.buttons["Sources and next visits"], app: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.buttons["compare-prospects"], app: app)
        XCTAssertTrue(app.buttons["draft-comparator"].waitForExistence(timeout: 10))
        let certainty = app.staticTexts.matching(NSPredicate(format: "identifier BEGINSWITH 'comparison-role-confidence-'"))
        XCTAssertEqual(certainty.count, 2)
        for reading in certainty.allElementsBoundByIndex {
            assertVisibleWithoutScrolling(reading, in: app)
        }
        let comparisonTopic = app.segmentedControls["comparison-topic"]
        tap(comparisonTopic.buttons["Ratings"], app: app)
        let publicRange = app.descendants(matching: .any)
            .matching(NSPredicate(format: "value CONTAINS %@", " · public tape")).firstMatch
        for _ in 0..<4 where !publicRange.exists { app.swipeUp() }
        XCTAssertTrue(publicRange.waitForExistence(timeout: 10))
        XCTAssertTrue((publicRange.value as? String)?.contains("–") == true)
        tap(comparisonTopic.buttons["By role"], app: app)
        let comparisonTape = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' on film'")).firstMatch
        for _ in 0..<4 where !comparisonTape.isHittable { app.swipeUp() }
        XCTAssertTrue(comparisonTape.isHittable)
        capture("Compare draft prospects", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        let inventory = app.staticTexts.matching(NSPredicate(format: "label CONTAINS ' on film'")).firstMatch
        for _ in 0..<4 where !inventory.exists { app.swipeUp() }
        XCTAssertTrue(inventory.exists)
        let study = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'study-film-'")).firstMatch
        for _ in 0..<4 where !study.isHittable { app.swipeUp() }
        XCTAssertTrue(study.isHittable)
        let role = String(study.identifier.dropFirst("study-film-".count))
        XCTAssertFalse(role.isEmpty)
        tap(study, app: app)
        let filed = app.staticTexts["filed-film-\(role)"]
        XCTAssertTrue(filed.waitForExistence(timeout: 30))
        let finding = filed.label
        XCTAssertTrue(finding.contains("wins") || finding.contains("made") || finding.contains("first contacts"))
        capture("Filed role study", in: app)
        tap(app.buttons["Back to board"], app: app)
        tap(app.buttons[prospectID], app: app)
        assertVisibleWithoutScrolling(ratings, in: app)
        ratings.tap()
        XCTAssertTrue(estimates.firstMatch.waitForExistence(timeout: 10))
        let readings = estimates.allElementsBoundByIndex.map { $0.label + " " + String(describing: $0.value) }
        XCTAssertTrue(readings.contains { $0.contains("–") }, "The filed role study must expose a measured range.")
        for row in estimates.allElementsBoundByIndex { assertVisibleWithoutScrolling(row, in: app) }
        capture("Individual skill projections", in: app)
        let growth = app.buttons["2-year growth"]
        assertVisibleWithoutScrolling(growth, in: app)
        growth.tap()
        let changes = estimates.allElementsBoundByIndex.map { $0.label + " " + String(describing: $0.value) }
        XCTAssertTrue(changes.contains { $0.contains(" today · ") && ($0.contains(" to ") || $0.contains("Around +") || $0.contains("Usually steady")) })
        tap(app.buttons["Today"], app: app)
        XCTAssertEqual(estimates.allElementsBoundByIndex.map { $0.label + " " + String(describing: $0.value) }, readings)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        for _ in 0..<4 where !filed.exists { app.swipeUp() }
        XCTAssertTrue(filed.waitForExistence(timeout: 10))
        XCTAssertEqual(filed.label, finding)
        tap(app.buttons["Back to board"], app: app)
        let lists = app.segmentedControls["board-list"]
        tap(lists.buttons["Scouted"], app: app)
        XCTAssertEqual(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'")).count, 1)
        assertVisibleWithoutScrolling(app.buttons[prospectID], in: app)
        tap(lists.buttons["All"], app: app)
        tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Board filters'")).firstMatch, app: app)
        tap(app.buttons["board-position"], app: app)
        tap(app.buttons["QB"], app: app)
        let quarterbacks = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'"))
        let secondQuarterback = quarterbacks.element(boundBy: 1)
        XCTAssertTrue(secondQuarterback.waitForExistence(timeout: 10))
        let secondBoardLabel = secondQuarterback.label
        tap(quarterbacks.firstMatch, app: app)
        tap(app.buttons["project-passer"], app: app)
        let comparator = app.buttons["passing-comparator"]
        let measures = app.descendants(matching: .any)
        let netYards = measures["passing-measure-0"]
        XCTAssertTrue(netYards.waitForExistence(timeout: 15))
        let openingProjection = try XCTUnwrap(netYards.value as? String)
        tap(comparator, app: app)
        let starter = app.buttons.matching(NSPredicate(format: "label CONTAINS 'QB1'")).firstMatch
        XCTAssertTrue(starter.exists)
        let starterLabel = starter.label
        XCTAssertTrue(openingProjection.contains(starterLabel.components(separatedBy: " · ").first ?? starterLabel))
        let alternative = try XCTUnwrap(app.buttons.allElementsBoundByIndex.first {
            $0.isHittable && $0.label.contains(" ") && secondBoardLabel.hasPrefix($0.label)
        }, "Choose the other quarterback previously shown on the board.")
        let otherLabel = alternative.label
        let otherName = try XCTUnwrap(otherLabel.components(separatedBy: " · ").dropFirst().first)
        tap(alternative, app: app)
        XCTAssertTrue(comparator.label.contains(otherLabel) || String(describing: comparator.value).contains(otherLabel))
        let showsOtherPasser = NSPredicate(format: "value CONTAINS %@", otherName)
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: showsOtherPasser, object: netYards)],
                                      timeout: 15), .completed)
        let alternativeProjection = try XCTUnwrap(netYards.value as? String)
        XCTAssertNotEqual(alternativeProjection, openingProjection)
        capture("Quarterback passing outlook", in: app)
        let hierarchy = XCTAttachment(string: app.debugDescription)
        hierarchy.name = "Quarterback comparison accessibility tree"
        add(hierarchy)
        for index in [0, 6] {
            let measure = measures["passing-measure-\(index)"]
            XCTAssertTrue(measure.waitForExistence(timeout: 8) && measure.isHittable,
                          "Measure \(index) should be visible without a swipe at standard text size.")
        }
        tap(comparator, app: app)
        tap(app.buttons[starterLabel], app: app)
        XCTAssertEqual(netYards.value as? String, openingProjection)
        tap(comparator, app: app)
        tap(app.buttons[otherLabel], app: app)
        XCTAssertEqual(netYards.value as? String, alternativeProjection)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.buttons["Back to board"], app: app)
    }

    func testWeekOneGameFilmAndBoxScore() throws {
        // Week 1 was played after promoting the backup quarterback.
        let app = try launch(fixture: "week2-918-first")
        XCTAssertTrue(app.buttons["Advance week 2"].waitForExistence(timeout: 30))
        selectTab("Game day", in: app)
        XCTAssertTrue(app.navigationBars["Game day"].exists)
        XCTAssertTrue(app.descendants(matching: .any)["game-day-home-score"].waitForExistence(timeout: 20))
        let reports = app.segmentedControls["game-day-report"]
        XCTAssertTrue(reports.waitForExistence(timeout: 10))
        capture("Game day", in: app)
        reports.buttons["Film"].tap()
        tap(app.buttons["All plays"], app: app)
        XCTAssertTrue(app.descendants(matching: .any).matching(NSPredicate(format: "label CONTAINS 'Q1'")).firstMatch.exists)
        for _ in 0..<4 where !reports.isHittable { app.swipeDown() }
        reports.buttons["Box score"].tap()
        let passer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'box-player-'")).firstMatch
        XCTAssertTrue(passer.waitForExistence(timeout: 20))
        capture("Box score", in: app)
        assertVisibleWithoutScrolling(passer, in: app)
        XCTAssertTrue(passer.label.contains("QB") && passer.label.contains("TD") && passer.label.contains("INT"))
        tapPastName(passer)
        assertVisibleWithoutScrolling(app.staticTexts["individual-game-line"], in: app)
        capture("Player game", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        // The linemen's table sits below the passing, rushing and receiving tables.
        let tackle = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'box-player-' AND label CONTAINS 'allowed'")).firstMatch
        for _ in 0..<8 where !tackle.exists || !tackle.isHittable { app.swipeUp(velocity: .slow) }
        XCTAssertTrue(tackle.waitForExistence(timeout: 10))
        XCTAssertTrue(tackle.label.contains("charted pass block"))
        capture("Tackle game lines", in: app)
        for _ in 0..<8 where !reports.isHittable { app.swipeDown() }
        reports.buttons["Team"].tap()
        // A film row's chart opens on a tap, so open the first play when the note is not already on screen.
        func assertFilmNote(_ format: String) {
            let note = app.descendants(matching: .any).matching(NSPredicate(format: format)).firstMatch
            if !note.waitForExistence(timeout: 5) {
                let snap = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'snap-'")).firstMatch
                XCTAssertTrue(snap.waitForExistence(timeout: 10))
                snap.tap()
            }
            XCTAssertTrue(note.waitForExistence(timeout: 10))
        }
        tap(app.buttons["box-stat-Extra blocker pickups"], app: app)
        XCTAssertTrue(app.staticTexts["Extra blocker pickups"].waitForExistence(timeout: 15))
        assertFilmNote("label CONTAINS 'Pickup:'")
        capture("Protection pickup film", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        // The row is a link when either club recorded a deep safety assignment, and the film opens on that club.
        tap(app.buttons["box-stat-Deep safety assignments"], app: app)
        XCTAssertTrue(app.staticTexts["Deep safety assignments"].waitForExistence(timeout: 15))
        assertFilmNote("label CONTAINS 'In coverage:' OR label CONTAINS 'Breakup:'")
        capture("Safety coverage film", in: app)
    }

    func testLinemanCareerProtectionAndReceiverFile() throws {
        let app = try launch(fixture: "week2-918-first")
        selectTab("Team", in: app)
        // A rookie has no earlier season, and a lineman can have played only special teams last year. Use the
        // first listed tackle, guard or center who blocked in both. A lineman who has not played this season
        // shows last season's line, so require the current year.
        let currentYear = "2026 regular season"
        let season = app.buttons["player-season-headline"]
        let total = app.staticTexts["career-protection-total"]
        let previous = app.staticTexts.matching(NSPredicate(format:
            "label CONTAINS 'charted pass block' AND NOT label BEGINSWITH 'Career regular season'")).firstMatch
        var firstWeek = ""
        search: for position in ["OT", "OG", "C"] {
          tap(app.buttons[position], app: app)
          for slot in 1...3 {
            let lineman = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'depth-' AND label BEGINSWITH %@", "\(position)\(slot) ")).firstMatch
            guard lineman.waitForExistence(timeout: 5) else { break }
            tap(lineman, app: app)
            tap(app.buttons["player-area-Stats"], app: app)
            if season.waitForExistence(timeout: 10), season.label.hasPrefix(currentYear),
               season.label.contains("charted pass block") {
                let played = season.label
                tap(app.buttons["Career history"], app: app)
                XCTAssertTrue(total.waitForExistence(timeout: 10))
                // Honors can push the season rows below the screen, where the list has not created them yet.
                for _ in 0..<4 where !previous.waitForExistence(timeout: 2) { app.swipeUp() }
                if previous.exists {
                    firstWeek = played
                    for _ in 0..<4 where !total.isHittable { app.swipeDown() }
                    break search
                }
                app.navigationBars.buttons.element(boundBy: 0).tap()
            }
            app.navigationBars.buttons.element(boundBy: 0).tap()
          }
        }
        XCTAssertFalse(firstWeek.isEmpty, "No listed lineman blocked both this week and last season.")
        assertVisibleWithoutScrolling(total, in: app)
        let counts = total.label.replacingOccurrences(of: "Career regular season · ", with: "")
        XCTAssertTrue(counts.contains("sack") && counts.contains("charted pass block"), counts)
        func chartedBlocks(_ text: String) throws -> Int {
            let match = try XCTUnwrap(text.range(of: "[0-9,]+ charted pass block", options: .regularExpression), text)
            return try XCTUnwrap(Int(text[match].prefix { $0 != " " }.replacingOccurrences(of: ",", with: "")), text)
        }
        // The league plays a full season before the GM is hired, and that work counts toward the career total.
        XCTAssertEqual(try chartedBlocks(counts), try chartedBlocks(firstWeek) + chartedBlocks(previous.label),
                       "\(counts) | \(firstWeek) | \(previous.label)")
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(season, app: app)
        tap(app.buttons["player-game-log-2026"], app: app)
        let game = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'player-game-log-entry-'")).firstMatch
        XCTAssertTrue(game.waitForExistence(timeout: 15))
        XCTAssertTrue(game.isHittable)
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        app.navigationBars.buttons.element(boundBy: 0).tap()
        tap(app.buttons["WR"], app: app)
        let receiver = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'depth-' AND label BEGINSWITH 'WR1'")).firstMatch
        tap(receiver, app: app)
        let receiverFile = app.descendants(matching: .any)
        // His role sits under his ratings, which can fill the first screen.
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        for _ in 0..<4 where !receiverFile["receiver-target-depth"].exists { app.swipeUp() }
        XCTAssertTrue(receiverFile["receiver-preference"].waitForExistence(timeout: 10))
        XCTAssertTrue(receiverFile["receiver-assignment"].exists)
        XCTAssertTrue(receiverFile["receiver-target-depth"].exists)
        capture("Receiver role and target depth", in: app)

        let weekOneBar = app.buttons["player-game-bar-1"]
        XCTAssertFalse(weekOneBar.exists)
        tap(app.buttons["player-area-Stats"], app: app)
        XCTAssertTrue(season.waitForExistence(timeout: 10))
        tap(weekOneBar, app: app)
        XCTAssertTrue(weekOneBar.isEnabled)
        let chosenGame = receiverFile["player-game-chosen"]
        XCTAssertTrue(chosenGame.waitForExistence(timeout: 10))
        XCTAssertTrue(chosenGame.label.contains("Week 1"), chosenGame.label)
        tap(app.buttons["player-area-Ratings"], app: app)
        XCTAssertFalse(weekOneBar.exists)
    }

    /// Brightness from 0 to 1 of the grouped background at the left edge of the screen, below the form's rows.
    private func backgroundBrightness(_ app: XCUIApplication) -> CGFloat {
        guard let image = app.screenshot().image.cgImage else { return -1 }
        let x = image.width / 50, y = image.height * 17 / 20
        var pixel = [UInt8](repeating: 0, count: 4)
        guard let context = CGContext(data: &pixel, width: 1, height: 1, bitsPerComponent: 8, bytesPerRow: 4,
                                      space: CGColorSpaceCreateDeviceRGB(),
                                      bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) else { return -1 }
        context.draw(image, in: CGRect(x: -x, y: -(image.height - 1 - y), width: image.width, height: image.height))
        return CGFloat(Int(pixel[0]) + Int(pixel[1]) + Int(pixel[2])) / (3 * 255)
    }

    private func waitForBrightness(_ app: XCUIApplication, dark: Bool, _ message: String,
                                   file: StaticString = #filePath, line: UInt = #line) {
        let shown = XCTNSPredicateExpectation(predicate: NSPredicate { _, _ in
            let level = self.backgroundBrightness(app)
            return dark ? (0...0.2).contains(level) : level > 0.8
        }, object: nil)
        XCTAssertEqual(XCTWaiter.wait(for: [shown], timeout: 10), .completed,
                       "\(message) (brightness \(backgroundBrightness(app)))", file: file, line: line)
    }

    func testSwitchToDarkAppearanceAndKeepItAfterRelaunch() throws {
        // The choice belongs to the iPhone, so the career shelf offers it before any career opens.
        func openAppearance() -> XCUIApplication {
            let app = XCUIApplication()
            app.launchArguments = Self.tourSeen
            app.launch()
            let link = app.buttons["Appearance"]
            XCTAssertTrue(link.waitForExistence(timeout: 20))
            link.tap()
            XCTAssertTrue(app.navigationBars["Appearance"].waitForExistence(timeout: 10))
            return app
        }
        var app = openAppearance()
        tap(app.buttons["Light"], app: app)
        XCTAssertTrue(app.buttons["Light"].isSelected)
        waitForBrightness(app, dark: false, "Light did not draw a light background.")
        tap(app.buttons["Dark"], app: app)
        XCTAssertTrue(app.buttons["Dark"].isSelected)
        XCTAssertFalse(app.buttons["Light"].isSelected)
        waitForBrightness(app, dark: true, "Dark did not draw a dark background.")
        capture("Appearance set to Dark", in: app)
        app.terminate()

        app = openAppearance()
        XCTAssertTrue(app.buttons["Dark"].isSelected, "Dark did not survive a relaunch.")
        waitForBrightness(app, dark: true, "The relaunched app did not open in Dark.")
        try app.performAccessibilityAudit(for: [.sufficientElementDescription, .contrast])
        tap(app.buttons["Light"], app: app)
        waitForBrightness(app, dark: false, "Switching back to Light kept the dark background.")
        tap(app.buttons["System"], app: app)
        XCTAssertTrue(app.buttons["System"].isSelected)
        app.terminate()

        app = openAppearance()
        XCTAssertTrue(app.buttons["System"].isSelected, "System did not survive a relaunch.")
        app.terminate()
    }

    func testDarkScreensAndEmptyStates() throws {
        // Week 1 has film to review. This club has no active injuries or outstanding offers.
        let app = try launch(fixture: "week2-918-first", arguments: ["-appearance", "dark"])
        func darkScreenshot(_ screen: String, named name: String? = nil) {
            XCTAssertTrue(app.navigationBars[screen].waitForExistence(timeout: 10))
            waitForBrightness(app, dark: true, "\(screen) should use Dark appearance.")
            capture("Dark \(name ?? screen)", in: app)
        }
        func revealEmptyState(_ label: String) {
            let message = app.staticTexts[label]
            for _ in 0..<6 where !message.exists || !message.isHittable { app.swipeUp(velocity: .slow) }
            XCTAssertTrue(message.exists && message.isHittable)
        }
        func goBack() {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }

        darkScreenshot("Office")
        tap(app.segmentedControls["office-desk"].buttons["Club"], app: app)
        revealEmptyState("No injuries on your active roster.")
        darkScreenshot("Office", named: "medical report")
        selectTab("Team", in: app)
        darkScreenshot("Depth chart")
        selectTab("Personnel", in: app)
        darkScreenshot("Personnel")
        tap(app.buttons["Free agents"], app: app)
        darkScreenshot("Free agents")
        let agent = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "free-agent-[0-9]+")).firstMatch
        tap(agent, app: app)
        darkScreenshot("Player file", named: "free agent")
        tap(app.buttons["make-offer"], app: app)
        darkScreenshot("Contract offer")
        goBack()
        goBack()
        goBack()
        tap(app.buttons["Trade desk"], app: app)
        tap(app.buttons["trade-tab-offers"], app: app)
        revealEmptyState("No clubs have sent a trade offer.")
        darkScreenshot("Trade desk")
        goBack()
        tap(app.buttons["College scouting and draft"], app: app)
        darkScreenshot("Draft board")
        goBack()
        selectTab("Game day", in: app)
        darkScreenshot("Game day")
        app.segmentedControls["game-day-report"].buttons["Box score"].tap()
        XCTAssertTrue(app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'box-player-'")).firstMatch.waitForExistence(timeout: 20))
        darkScreenshot("Game day", named: "Box score")
        selectTab("League", in: app)
        darkScreenshot("League")
    }

    func testCompareRivalQuarterbacksUsesOurScouting() throws {
        let app = try launch(fixture: "week1-650")
        selectTab("League", in: app)
        // The fixture's GM is in Federation, while Lake City plays in Continental.
        let continental = app.segmentedControls["league-conference"].buttons["Continental"]
        tap(continental, app: app)
        XCTAssertTrue(continental.isSelected)
        tap(app.buttons["standings-club-0"], app: app)
        XCTAssertTrue(app.navigationBars["Lake City Herons"].waitForExistence(timeout: 10))
        tap(app.buttons["Full depth chart"], app: app)
        let starter = app.buttons.matching(NSPredicate(
            format: "identifier MATCHES 'depth-[0-9]+' AND label BEGINSWITH 'QB1'")).firstMatch
        XCTAssertTrue(starter.waitForExistence(timeout: 15))
        // The depth row uses the viewing club's scouting range.
        let hasRead = XCTNSPredicateExpectation(predicate: NSPredicate(
            format: "label MATCHES %@", ".*[0-9]+–[0-9]+ OVR.*"), object: starter)
        XCTAssertEqual(XCTWaiter.wait(for: [hasRead], timeout: 15), .completed)
        let depthLabel = starter.label
        let grade = try XCTUnwrap(depthLabel.range(of: #"[0-9]+–[0-9]+ OVR"#, options: .regularExpression))
        let scoutRange = String(depthLabel[grade])
        tapTrailingPartOfRow(app.buttons["Compare players"], in: app)
        XCTAssertTrue(app.navigationBars["Compare QBs"].waitForExistence(timeout: 15))
        let first = app.buttons["First player"]
        XCTAssertTrue(first.waitForExistence(timeout: 15))
        let firstTitle = try XCTUnwrap(first.value as? String)
        XCTAssertTrue(firstTitle.hasSuffix(scoutRange), firstTitle)
        XCTAssertTrue(app.staticTexts[firstTitle].waitForExistence(timeout: 15))

        let role = app.buttons["depth-role-picker"]
        XCTAssertTrue(role.waitForExistence(timeout: 10))
        XCTAssertEqual(role.value as? String, "Vertical passer")
        tap(role, app: app)
        tap(app.buttons["Timing passer"], app: app)
        XCTAssertEqual(role.value as? String, "Timing passer")
        XCTAssertTrue(app.staticTexts["Identify the rush and deliver to the first open window."].waitForExistence(timeout: 10))
        let timing = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'comparison-role-'")).firstMatch
        XCTAssertTrue(timing.waitForExistence(timeout: 15))
        XCTAssertEqual(timing.label, "Timing passer")
        XCTAssertNotNil((timing.value as? String).flatMap { Int($0) })
        XCTAssertEqual(first.value as? String, firstTitle)
    }

    func testMatchupPlanKeepsTheSameScoutedTendenciesWhenTabsChange() throws {
        let app = try launch(fixture: "week1-650")
        selectTab("Office", in: app)
        tap(app.buttons["office-matchup"], app: app)
        XCTAssertTrue(app.navigationBars["Matchup brief"].waitForExistence(timeout: 15))
        let tabs = app.segmentedControls["matchup-tabs"]
        tap(tabs.buttons["Plan"], app: app)
        let pressure = app.descendants(matching: .any)["matchup-opponent-pressure"]
        XCTAssertTrue(pressure.waitForExistence(timeout: 15))
        let observed = try XCTUnwrap(pressure.value as? String)
        XCTAssertTrue(observed.contains("%, league "), observed)

        tap(tabs.buttons["Players"], app: app)
        let scoutedPlayer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'matchup-best-'")).firstMatch
        XCTAssertTrue(scoutedPlayer.waitForExistence(timeout: 15))
        tap(tabs.buttons["Plan"], app: app)
        XCTAssertTrue(pressure.waitForExistence(timeout: 10))
        XCTAssertEqual(pressure.value as? String, observed)
    }

    func testCompareQuarterbacksAtAccessibilityTextSize() throws {
        let largeTextArguments = ["-UIPreferredContentSizeCategoryName", UIContentSizeCategory.accessibilityExtraLarge.rawValue]
        // The career shelf opens before any career, so check it without a fixture.
        func inspectShelf(_ arguments: [String]) throws {
            let shelf = XCUIApplication()
            shelf.launchArguments = arguments + Self.tourSeen
            shelf.launch()
            let start = shelf.buttons["Start a career"]
            XCTAssertTrue(start.waitForExistence(timeout: 20))
            XCTAssertTrue(start.isHittable)
            // Earlier tests leave their careers on the shared simulator's shelf, so the link can sit below them,
            // many screens down at accessibility sizes.
            let importCareer = shelf.buttons["Import career"]
            for _ in 0..<25 where !importCareer.exists || !importCareer.isHittable { shelf.swipeUp() }
            XCTAssertTrue(importCareer.isHittable)
            if arguments.isEmpty { try shelf.performAccessibilityAudit(for: [.sufficientElementDescription, .dynamicType]) }
            shelf.terminate()
        }
        func inspectScoutingBoard(largeText: Bool) throws -> (cap: CGFloat, assignments: CGFloat, order: CGFloat) {
            let app = try launch(fixture: "week1-650", arguments: largeText ? largeTextArguments : [])
            selectTab("Team", in: app)
            tapTrailingPartOfRow(app.buttons["Compare players"], in: app)
            XCTAssertTrue(app.navigationBars["Compare QBs"].waitForExistence(timeout: 20))
            let firstPlayer = app.buttons["First player"]
            XCTAssertTrue(firstPlayer.waitForExistence(timeout: 15))
            let starter = try XCTUnwrap(firstPlayer.value as? String)
            let backup = try XCTUnwrap(app.buttons["Second player"].value as? String)
            XCTAssertNotEqual(starter, backup)
            tap(firstPlayer, app: app)
            tap(app.buttons[backup], app: app)
            XCTAssertEqual(firstPlayer.value as? String, backup)
            tap(firstPlayer, app: app)
            tap(app.buttons[starter], app: app)
            XCTAssertEqual(firstPlayer.value as? String, starter)
            if largeText { capture("Depth comparison at accessibility text size", in: app) }
            let cap = app.descendants(matching: .any).matching(NSPredicate(format: "identifier BEGINSWITH 'comparison-cap-'")).firstMatch
            for _ in 0..<8 where !cap.isHittable { app.swipeUp() }
            XCTAssertTrue(cap.isHittable)
            XCTAssertEqual(cap.label, "Age / cap charge")
            XCTAssertTrue((cap.value as? String)?.contains(" / ") == true)
            let capHeight = cap.frame.height
            try app.performAccessibilityAudit(for: .sufficientElementDescription)
            selectTab("Personnel", in: app)
            tapTrailingPartOfRow(app.buttons["open-draft-board"], in: app)
            XCTAssertTrue(app.navigationBars["Draft board"].waitForExistence(timeout: 20),
                          "The College scouting row should open the draft board.")
            tap(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Board filters'")).firstMatch, app: app)
            let order = app.buttons["board-order"]
            tap(order, app: app)
            tap(app.buttons["Staff projection"], app: app)
            XCTAssertEqual(order.value as? String, "Staff projection")
            let orderHeight = order.frame.height
            // At accessibility sizes the order menu sits below the fold, and the list lets the card above go.
            let assignments = app.staticTexts["3 scouting assignments left"]
            scrollBackTo(assignments, in: app)
            XCTAssertTrue(assignments.waitForExistence(timeout: 15))
            XCTAssertTrue(app.descendants(matching: .any)["board-list"].exists)
            let sizes = (capHeight, assignments.frame.height, orderHeight)
            if largeText { capture("Draft board at accessibility text size", in: app) }
            try app.performAccessibilityAudit(for: .sufficientElementDescription)
            app.terminate()
            return sizes
        }
        try inspectShelf([])
        let normal = try inspectScoutingBoard(largeText: false)
        try inspectShelf(largeTextArguments)
        let large = try inspectScoutingBoard(largeText: true)
        XCTAssertGreaterThan(large.cap, normal.cap * 1.2)
        XCTAssertGreaterThan(large.assignments, normal.assignments * 1.2)
        XCTAssertGreaterThan(large.order, normal.order * 1.2)
    }

    func testRivalPlayerFileSharesTheTradeAskingPrice() throws {
        let app = try launch(fixture: "week2-918-first", arguments: ["-welcomeTourSeen", "YES"])
        selectTab("League", in: app)
        tap(app.segmentedControls.buttons["Continental"], app: app)
        tap(app.buttons["standings-club-1"], app: app)
        let rival = app.buttons.matching(NSPredicate(format: "label CONTAINS %@", "Mateo Dawson")).firstMatch
        tap(rival, app: app)
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 10))
        let pinned = app.staticTexts["player-trade-bar-price"]
        XCTAssertTrue(pinned.waitForExistence(timeout: 15))
        let prefix = "Iron Harbor Riveters asks "
        XCTAssertTrue(pinned.label.hasPrefix(prefix))
        let equivalent = String(pinned.label.dropFirst(prefix.count))
        XCTAssertFalse(equivalent.isEmpty)

        tap(app.buttons["player-area-Contract"], app: app)
        let suffix = " · " + equivalent
        let contractPrice = app.descendants(matching: .any)
            .matching(NSPredicate(format: "label ENDSWITH %@ OR value ENDSWITH %@", suffix, suffix)).firstMatch
        for _ in 0..<5 where !contractPrice.exists { app.swipeUp() }
        XCTAssertTrue(contractPrice.waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["player-trade-for"].isHittable)
        tap(app.buttons["player-trade-for"], app: app)
        XCTAssertTrue(app.descendants(matching: .any)["trade-meter"].waitForExistence(timeout: 20))
    }

    func testTradeFindersPriceARivalPlayerAndShopOneOfOurs() throws {
        // Week 2 of the season: the trade window is open and the roster is at its limit.
        let app = try launch(fixture: "week2-918-first", arguments: ["-welcomeTourSeen", "YES"])
        func element(_ identifier: String) -> XCUIElement {
            app.descendants(matching: .any).matching(identifier: identifier).firstMatch
        }
        selectTab("Personnel", in: app)
        tap(app.buttons["Trade desk"], app: app)
        XCTAssertTrue(app.navigationBars["Trade desk"].waitForExistence(timeout: 10))
        // The club's own figures and the desk's tables are on screen when the desk opens.
        XCTAssertTrue(element("trade-desk-figures").waitForExistence(timeout: 10))
        assertVisibleWithoutScrolling(app.buttons["trade-tab-market"], in: app)

        // Market: every rival player with a price in the row, then what his club would take for him.
        tap(app.buttons["trade-tab-market"], app: app)
        let target = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-target-'")).firstMatch
        XCTAssertTrue(target.waitForExistence(timeout: 30))
        XCTAssertTrue((target.value as? String ?? "").contains("Asking price"))
        capture("Trade desk", in: app)
        app.buttons["trade-sort-value"].tap()
        XCTAssertTrue(app.buttons["trade-sort-value"].isSelected)
        XCTAssertTrue(target.waitForExistence(timeout: 10))
        target.tap()
        // The verdict is pinned above the deal. One tap asks the club what it would take and puts its
        // package on the table.
        let meter = element("trade-meter")
        XCTAssertTrue(meter.waitForExistence(timeout: 20))
        capture("Rival player on the trade table", in: app)
        tap(app.buttons["trade-what-would-it-take"], app: app)
        XCTAssertTrue(app.staticTexts["trade-answer"].waitForExistence(timeout: 20))
        capture("What would it take", in: app)
        XCTAssertTrue(meter.waitForExistence(timeout: 10))
        XCTAssertTrue(meter.label.contains("accepts") || meter.label.contains("agrees on price"), meter.label)
        for _ in 0..<4 where !element("trade-price").exists { app.swipeUp() }
        XCTAssertTrue(element("trade-price").exists)
        capture("Proposal with a rival's price", in: app)
        // Their roster opens in place. Editing the package refreshes the pinned verdict.
        let quoted = meter.label
        tap(app.buttons["trade-receiving"], app: app)
        let theirs = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'trade-player-'")).firstMatch
        XCTAssertTrue(theirs.waitForExistence(timeout: 10))
        XCTAssertTrue(meter.exists)
        let row = app.buttons[theirs.identifier]
        tap(row, app: app)
        let repriced = NSPredicate { _, _ in meter.exists && meter.label != quoted }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: repriced, object: nil)], timeout: 15),
                       .completed)
        tap(row, app: app)
        let restored = NSPredicate { _, _ in meter.exists && meter.label == quoted }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: restored, object: nil)], timeout: 15),
                       .completed)
        capture("Their roster on the trade table", in: app)
        app.navigationBars.buttons.element(boundBy: 0).tap()

        // My assets: choose one of ours, every club answers, and the best offer can be completed as shown.
        tap(app.buttons["trade-tab-mine"], app: app)
        let ours = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shop-player-'")).firstMatch
        XCTAssertTrue(ours.waitForExistence(timeout: 30))
        capture("My assets", in: app)
        ours.tap()
        let offer = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'shop-offer-'")).firstMatch
        XCTAssertTrue(offer.waitForExistence(timeout: 30))
        capture("Offers for a shopped player", in: app)
        offer.tap()
        XCTAssertTrue(meter.waitForExistence(timeout: 10))
        XCTAssertTrue(meter.label.contains("accepts"), meter.label)
        capture("Offer opened as a proposal", in: app)
        tap(app.buttons["trade-complete"], app: app)
        capture("Trade confirmation", in: app)
        tap(app.buttons["confirm-move"], app: app)
        awaitIdle(app)
        XCTAssertTrue(meter.waitForExistence(timeout: 20))
        XCTAssertTrue(meter.label.contains("No proposal yet"), meter.label)
    }

    func testOpenLeagueFeedAndFollowSeasonHonors() throws {
        let app = try launch(fixture: "week1-918-first")
        tap(app.segmentedControls["office-desk"].buttons["News"], app: app)
        let feed = app.buttons["League wire"]
        for _ in 0..<6 where !feed.isHittable { app.swipeUp(velocity: .slow) }
        tap(feed, app: app)
        XCTAssertTrue(app.navigationBars["League wire"].waitForExistence(timeout: 15))
        let honors = app.buttons["league-feed-honors-2025"]
        tap(honors, app: app)
        XCTAssertTrue(app.navigationBars["2025 honors"].waitForExistence(timeout: 15))
        // This fixture predates stored ballots. Its first-team quarterback is still on a roster.
        let quarterback = app.buttons["season-honoree-QB-2303"]
        tap(quarterback, app: app)
        XCTAssertTrue(app.navigationBars["Player file"].waitForExistence(timeout: 20))
        let card = app.descendants(matching: .any).matching(
            NSPredicate(format: "label CONTAINS[c] %@ AND label CONTAINS[c] %@", "Brian", "Holt")).firstMatch
        XCTAssertTrue(card.waitForExistence(timeout: 10))
    }

    // MARK: Season tap-through (#479-#496)

    // Each stop of the season is its own test, so each fits one iPhone CI job. The later stops start from the
    // frozen fixtures in UITests/Fixtures (Tools/CareerFixtures describes them).

    func testTapThroughANewCareerAndWeekOne() throws {
        let t = SeasonTapThrough(test: self)
        t.app.launchArguments = SeasonTapThrough.launchArguments
        t.app.launchEnvironment["SUNDAY_CAREER_SEED"] = "918"
        t.app.launch()
        t.stop = "New career"
        t.press(t.app.buttons["Start a career"])
        XCTAssertTrue(t.app.navigationBars["New career"].waitForExistence(timeout: 15))
        t.crawl(depth: 1, path: "New career")
        t.press(t.app.buttons["Create career"])
        XCTAssertTrue(t.app.navigationBars["Job offers"].waitForExistence(timeout: 60))
        t.crawl(depth: 1, path: "Job offers")
        t.takeAJob()
        t.stop = "Week 1"
        t.crawlTabs(["Office", "Team", "Personnel", "Game day", "League"], depth: 2)
        t.press(t.barButton("Advance week 1"))
        t.awaitIdle()
        t.stop = "Week 2"
        t.crawlTabs(["Office", "Game day"], depth: 2)
        t.report()
    }

    func testTapThroughTheSeasonToTheReview() throws {
        let t = SeasonTapThrough(test: self)
        try t.launch(fixture: "week2-918")
        t.advance(pick: "Trade deadline")
        t.stop = "Trade deadline"
        t.crawlTabs(["Office", "Personnel", "League"], depth: 1)
        t.advance(pick: "To the playoffs")
        t.stop = "Playoffs"
        t.crawlTabs(["Office", "Game day", "League"], depth: 1)
        t.advance(pick: "To season review")
        t.stop = "Season review"
        t.crawlTabs(["Office", "Game day"], depth: 1)
        t.report()
    }

    func testTapThroughTheSeasonReviewAndRetention() throws {
        let t = SeasonTapThrough(test: self)
        try t.launch(fixture: "review-731")
        t.stop = "Season review"
        t.crawlTabs(["Office", "Team", "Personnel", "Game day", "League"], depth: 2)
        t.press(t.barButton("Open retention period"))
        t.awaitIdle()
        if t.firstJob.waitForExistence(timeout: 10) {
            t.crawl(depth: 1, path: "Job offers after dismissal")
            t.takeAJob()
        }
        t.stop = "Retention"
        t.crawlTabs(["Office", "Personnel"], depth: 2)
        t.report()
    }

    func testASpringOfferIsConfirmedAndTheRoundShowsHowItEnded() throws {
        let app = try launch(fixture: "retention-731")
        tap(app.buttons["Open free agency"], app: app)
        tap(app.buttons["End retention and open free agency"], app: app)
        awaitIdle(app)
        selectTab("Personnel", in: app)
        tap(app.buttons["Free agents"], app: app)
        tap(app.buttons["position-chip-WR"], app: app)
        let agents = app.buttons.matching(NSPredicate(format: "identifier MATCHES %@", "free-agent-[0-9]+"))
        XCTAssertTrue(agents.firstMatch.waitForExistence(timeout: 15))
        tap(agents.firstMatch, app: app)
        tap(app.buttons["make-offer"], app: app)
        XCTAssertTrue(app.textFields["annual-offer"].waitForExistence(timeout: 10))
        // How many other clubs are bidding, never who or how much (#499).
        let rivals = app.descendants(matching: .any).matching(identifier: "rival-offers").firstMatch
        // It sits with his priorities, above the terms, so it is on screen when the offer opens.
        for _ in 0..<4 where !rivals.waitForExistence(timeout: 5) { app.swipeUp() }
        XCTAssertTrue(rivals.exists)
        let counted = NSPredicate { _, _ in !rivals.label.contains("Checking") }
        XCTAssertEqual(XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: counted, object: nil)], timeout: 60), .completed)
        XCTAssertTrue(app.buttons["Submit offer"].waitForExistence(timeout: 10))
        XCTAssertTrue(app.buttons["Submit offer"].isEnabled, "Choose a player whose offer fits the club's cap room.")
        app.buttons["Submit offer"].tap()
        let submitted = app.descendants(matching: .any).matching(identifier: "offer-submitted").firstMatch
        XCTAssertTrue(submitted.waitForExistence(timeout: 15), "A spring offer says it went in.")
        XCTAssertTrue(submitted.label.hasPrefix("Offer submitted"), submitted.label)
        assertVisibleWithoutScrolling(app.buttons["Update offer"], in: app)
        capture("Spring offer submitted", in: app)

        // Resolving the round opens the results, with the GM's own offer and how it ended first.
        selectTab("Office", in: app)
        tap(app.buttons["Resolve bidding round 1"], app: app)
        awaitIdle(app)
        XCTAssertTrue(app.navigationBars["Bidding results"].waitForExistence(timeout: 20),
                      "The round's results open on their own when the GM had an offer in.")
        let results = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'market-result-'"))
        XCTAssertTrue(results.firstMatch.waitForExistence(timeout: 10))
        XCTAssertTrue(results.firstMatch.label.contains("Our bid"), "His own offer leads the list: \(results.firstMatch.label)")
        capture("Bidding round results after resolving", in: app)
    }

    func testTapThroughFreeAgency() throws {
        let t = SeasonTapThrough(test: self)
        try t.launch(fixture: "retention-731")
        t.press(t.barButton("Open free agency"))
        t.press(t.app.buttons["End retention and open free agency"])
        t.awaitIdle()
        t.stop = "Free agency"
        t.crawlTabs(["Office", "Personnel"], depth: 2)
        t.selectTab("Office")
        t.press(t.app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Resolve bidding round'")).firstMatch)
        t.awaitIdle()
        t.stop = "Free agency round 2"
        t.crawlTabs(["Office", "Personnel"], depth: 1)
        t.report()
    }

    func testTapThroughTheDraftAndCamp() throws {
        let t = SeasonTapThrough(test: self)
        try t.launch(fixture: "draft-731")
        t.stop = "Before the draft"
        t.crawlTabs(["Office", "Personnel"], depth: 1)
        t.press(t.barButton("Start the draft"))
        t.press(t.app.buttons["Begin the draft"])
        t.awaitIdle()
        t.stop = "Draft"
        t.press(t.barButton("Make your draft pick"))
        t.runTheDraft()
        t.stop = "Camp"
        t.crawlTabs(["Office", "Team", "Personnel"], depth: 1)
        t.report()
    }

    func testPlayerGameLogKeepsItsSeasonAcrossPlayoffs() throws {
        let app = try launch(fixture: "week2-918-first")
        selectTab("Team", in: app)
        tap(app.buttons["WR"], app: app)
        let receiver = app.buttons.matching(NSPredicate(format:
            "identifier BEGINSWITH 'depth-' AND label BEGINSWITH 'WR1 '")).firstMatch
        tap(receiver, app: app)
        tap(app.buttons["player-area-Stats"], app: app)
        tap(app.buttons["player-season-headline"], app: app)
        tap(app.buttons["player-game-log-2026"], app: app)

        func games(in year: Int) -> XCUIElement {
            app.buttons.matching(NSPredicate(format: "identifier MATCHES %@",
                                             "player-game-log-entry-\(year)[0-9]{3}")).firstMatch
        }

        let season = app.buttons["game-log-season"]
        XCTAssertTrue(games(in: 2026).waitForExistence(timeout: 15))
        let header = app.descendants(matching: .any)["player-game-log-identity"].firstMatch
        XCTAssertTrue(header.waitForExistence(timeout: 15))
        let playerLabel = header.label
        XCTAssertTrue(playerLabel.contains("WR") && playerLabel.contains("overall"), playerLabel)
        XCTAssertTrue(app.staticTexts["Total"].waitForExistence(timeout: 10))
        let ready = XCTNSPredicateExpectation(predicate: NSPredicate(format: "exists == YES AND enabled == YES"),
                                              object: season)
        XCTAssertEqual(XCTWaiter.wait(for: [ready], timeout: 15), .completed)
        tap(season, app: app)
        tap(app.buttons["2025"], app: app)
        XCTAssertTrue(games(in: 2025).waitForExistence(timeout: 15))

        let period = app.segmentedControls["game-log-period"]
        tap(period.buttons["Playoffs"], app: app)
        XCTAssertTrue(app.navigationBars["Playoff statistics"].waitForExistence(timeout: 10))
        XCTAssertFalse(season.exists)
        XCTAssertEqual(header.label, playerLabel)
        tap(period.buttons["Regular season"], app: app)
        XCTAssertTrue(games(in: 2025).waitForExistence(timeout: 15))
        tap(season, app: app)
        tap(app.buttons["2026"], app: app)
        XCTAssertTrue(games(in: 2026).waitForExistence(timeout: 15))
        XCTAssertTrue(app.staticTexts["Total"].waitForExistence(timeout: 10))
        XCTAssertEqual(header.label, playerLabel)
    }
}
