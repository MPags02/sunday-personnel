import XCTest

/// Audit crawler (scratch, not for main): opens each frozen career, walks every tab and the screens one or two
/// taps below it, and keeps a screenshot of each scrolled page plus the accessibility tree as text.
final class ZZScreenAuditTests: XCTestCase {
    private var started = Date()
    private var budget: TimeInterval = 18 * 60
    private var seen = Set<String>()
    private var shot = 0
    private var prefix = ""

    override func setUp() {
        super.setUp()
        continueAfterFailure = true
        XCUIDevice.shared.orientation = .portrait
    }

    private var appearance: String { ProcessInfo.processInfo.environment["AUDIT_APPEARANCE"] ?? "light" }

    private func launch(fixture name: String) throws -> XCUIApplication {
        let bundle = Bundle(for: ZZScreenAuditTests.self)
        let file = try XCTUnwrap(bundle.url(forResource: "\(name).career", withExtension: "lzma")
            ?? bundle.url(forResource: "\(name).career", withExtension: "lzma", subdirectory: "Fixtures"))
        let app = XCUIApplication()
        app.launchEnvironment["SUNDAY_CAREER_FIXTURE"] = file.path
        app.launchArguments = ["-appearance", appearance]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 90))
        return app
    }

    private func attach(_ app: XCUIApplication, _ title: String, page: Int) {
        shot += 1
        let name = "\(appearance)-\(prefix)-\(String(1000 + shot).dropFirst())-\(title)-p\(page)"
            .replacingOccurrences(of: "/", with: "_")
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = name
        image.lifetime = .keepAlways
        add(image)
        let tree = XCTAttachment(string: app.debugDescription)
        tree.name = name + ".tree"
        tree.lifetime = .keepAlways
        add(tree)
    }

    private func title(_ app: XCUIApplication) -> String {
        let bar = app.navigationBars.firstMatch
        if bar.exists {
            let id = bar.identifier
            if !id.isEmpty { return id }
            let t = bar.staticTexts.firstMatch
            if t.exists { return t.label }
        }
        return "untitled"
    }

    private func lastText(_ app: XCUIApplication) -> String {
        let texts = app.staticTexts.allElementsBoundByIndex
        return texts.suffix(3).map { $0.exists ? $0.label : "" }.joined(separator: "|")
    }

    private func captureScreen(_ app: XCUIApplication, _ name: String) {
        sleep(1)
        attach(app, name, page: 0)
        for page in 1...5 {
            let before = lastText(app)
            app.swipeUp(velocity: .slow)
            sleep(1)
            if lastText(app) == before { break }
            attach(app, name, page: page)
        }
        for _ in 0..<8 { app.swipeDown(velocity: .fast) }
    }

    private let skip = try! NSRegularExpression(pattern:
        "^(Advance|Sim|Play |Delete|Release|Cut |Retire|Quit|Import|Export|Share|New career|Close|Sign |Submit|Withdraw|Accept|Decline|Reject|Waive|Claim|Confirm|Reset|Fire|Hire|Exercise|Franchise|Tag |Restructure|Extend|Draft |Trade away|Send|Propose|Make offer|Counter|Finish|Lock|Auto|Undo|Leave|End )|Increment$|Decrement$|^Back$",
        options: [.caseInsensitive])

    private func candidates(_ app: XCUIApplication) -> [(id: String, label: String)] {
        var out: [(id: String, label: String)] = []
        var groups = Set<String>()
        let buttons = app.buttons.allElementsBoundByIndex
        let navBottom = app.navigationBars.firstMatch.exists ? app.navigationBars.firstMatch.frame.maxY : 0
        for b in buttons.prefix(120) {
            guard b.exists else { continue }
            let label = b.label, id = b.identifier
            if label.isEmpty { continue }
            if b.frame.minY < navBottom - 1 { continue } // navigation bar buttons
            if app.tabBars.firstMatch.exists && b.frame.minY >= app.tabBars.firstMatch.frame.minY - 1 && b.frame.height < 100 { continue }
            if skip.firstMatch(in: label, range: NSRange(label.startIndex..., in: label)) != nil { continue }
            let group = id.isEmpty ? label : id.replacingOccurrences(of: "[0-9]+", with: "#", options: .regularExpression)
            if groups.contains(group) { continue }
            groups.insert(group)
            out.append((id: id, label: label))
        }
        return out
    }

    private func find(_ app: XCUIApplication, id: String, label: String) -> XCUIElement? {
        let el = id.isEmpty ? app.buttons[label] : app.buttons.matching(identifier: id).firstMatch
        if el.exists && el.isHittable { return el }
        for _ in 0..<6 {
            app.swipeUp(velocity: .slow)
            if el.exists && el.isHittable { return el }
        }
        return nil
    }

    private func dismissPopups(_ app: XCUIApplication) {
        for alert in [app.alerts.firstMatch, app.sheets.firstMatch] where alert.exists {
            let cancel = alert.buttons["Cancel"]
            if cancel.exists { cancel.tap() } else { alert.buttons.element(boundBy: alert.buttons.count - 1).tap() }
        }
    }

    private func goBack(_ app: XCUIApplication, to expected: String) {
        for _ in 0..<3 where title(app) != expected {
            dismissPopups(app)
            let back = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
            if back.exists && back.isHittable { back.tap() } else {
                let done = app.buttons["Done"]
                if done.exists { done.tap() } else { app.swipeDown(velocity: .fast) }
            }
            sleep(1)
        }
    }

    private func crawl(_ app: XCUIApplication, depth: Int, path: String) {
        let here = title(app)
        let key = path + ">" + here
        guard !seen.contains(here + "@\(depth)") || depth == 0 else { return }
        seen.insert(here + "@\(depth)")
        captureScreen(app, key.components(separatedBy: ">").suffix(3).joined(separator: "_"))
        guard depth < 2 else { return }
        let links = candidates(app).prefix(depth == 0 ? 22 : 10)
        for link in links {
            if Date().timeIntervalSince(started) > budget { return }
            for _ in 0..<8 { app.swipeDown(velocity: .fast) }
            guard let el = find(app, id: link.id, label: link.label) else { continue }
            el.tap()
            sleep(2)
            dismissPopups(app)
            let next = title(app)
            if next != here {
                if !seen.contains(next + "@\(depth + 1)") { crawl(app, depth: depth + 1, path: key) }
                goBack(app, to: here)
            } else if app.otherElements["PopoverDismissRegion"].exists {
                attach(app, here + "_popover_" + String(link.label.prefix(20)), page: 0)
                app.otherElements["PopoverDismissRegion"].tap()
            }
            if title(app) != here { return }
        }
    }

    private func audit(_ fixture: String) throws {
        prefix = fixture
        started = Date()
        let app = try launch(fixture: fixture)
        sleep(2)
        for tab in ["Office", "Team", "Personnel", "Game day", "League"] {
            let button = app.tabBars.buttons[tab]
            guard button.waitForExistence(timeout: 30) else { continue }
            button.tap(); sleep(1); button.tap(); sleep(1)
            seen.removeAll()
            let tabStart = Date()
            budget = Date().timeIntervalSince(started) + 5 * 60
            _ = tabStart
            crawl(app, depth: 0, path: tab)
        }
    }

    func testAuditWeek2() throws { try audit("week2-918-first") }
    func testAuditCamp() throws { try audit("camp-731") }
    func testAuditDraft() throws { try audit("draft-731") }
    func testAuditRetention() throws { try audit("retention-731") }
    func testAuditReview() throws { try audit("review-731") }
    func testAuditInjury() throws { try audit("injury-26901") }
}
