import XCTest
import UIKit

/// A tap-through of the redesigned screens over a whole season (#479-#496): a new career from the job board,
/// the regular season, the trade deadline, the playoffs, the season review, retention, free agency and the draft.
/// At each stop the test opens the tabs and taps every button and row it finds, one row of each kind, then checks
/// what opened: a screen with content, no placeholder text, no endless loading. A button that does nothing is
/// reported. Buttons that change the career (sign, release, trade, advance and the like) are left alone here;
/// CareerFlowTests covers those one by one. Every finding is collected and the test fails once at the end with
/// the whole list, so one run shows every dead end.
final class SeasonTapThroughTests: XCTestCase {
    private struct Finding: CustomStringConvertible {
        let stop, path, kind, detail: String
        var description: String { "[\(stop)] \(path): \(kind). \(detail)" }
    }

    private var app = XCUIApplication()
    private var findings: [Finding] = []
    private var visited = Set<String>()
    private var opened = 0
    private var stop = "Start"

    /// Labels and identifiers of buttons that change the career. The tap-through never presses them.
    private static let actionWords = [
        "accept", "activate", "advance", "apply", "appoint", "approve", "begin", "bid", "careers", "claim",
        "confirm", "convert", "counter", "cut", "decline", "delete", "draft player", "end retention", "exercise",
        "extend now", "finalize", "fire", "franchise tag", "hire", "interview", "keep our pick", "make offer",
        "make your draft pick", "move to", "negotiate", "offer", "open free agency", "open retention", "place",
        "play a preseason", "promote", "propose", "release", "replace", "request", "resolve", "restore", "restructure",
        "retire", "send", "sign", "sim", "skip", "start the draft", "start a career", "study", "submit", "swap",
        "tag", "trade for", "trade-live-pick", "use counteroffer", "waive", "watch", "withdraw", "closer-look",
        "draft-my-pick", "draft-next-pick", "draft-player", "advance-go", "confirm-", "release-", "job-offer",
        "delete", "erase", "reset", "import", "export", "share",
    ]

    private static let placeholderPatterns = [
        "TODO", "TBD", "Lorem", "lorem", "placeholder", "Placeholder", "XXX", "NaN", "Optional(", "\\(", "%@", "%d",
        "nil", "undefined", "\u{2014}", "-0.0", "$-", "inf ",
    ]

    override func setUp() {
        super.setUp()
        continueAfterFailure = false
        XCUIDevice.shared.orientation = .portrait
    }

    // Each stop of the season is its own test, so each fits one iPhone CI job. The later stops start from the
    // frozen fixtures in UITests/Fixtures (Tools/CareerFixtures describes them).

    func testTapThroughANewCareerAndWeekOne() throws {
        app.launchArguments = ["-welcomeTourSeen", "YES"]
        app.launchEnvironment["SUNDAY_CAREER_SEED"] = "918"
        app.launch()
        stop = "New career"
        press(app.buttons["Start a career"])
        XCTAssertTrue(app.navigationBars["New career"].waitForExistence(timeout: 15))
        crawl(depth: 1, path: "New career")
        press(app.buttons["Create career"])
        XCTAssertTrue(app.navigationBars["Job offers"].waitForExistence(timeout: 60))
        crawl(depth: 1, path: "Job offers")
        takeAJob()
        stop = "Week 1"
        crawlTabs(["Office", "Team", "Personnel", "Game day", "League"], depth: 2)
        press(barButton("Advance week 1"))
        awaitIdle()
        stop = "Week 2"
        crawlTabs(["Office", "Game day"], depth: 2)
        report()
    }

    func testTapThroughTheSeasonToTheReview() throws {
        try launch(fixture: "week2-918")
        advance(pick: "Trade deadline")
        stop = "Trade deadline"
        crawlTabs(["Office", "Personnel", "League"], depth: 1)
        advance(pick: "To the playoffs")
        stop = "Playoffs"
        crawlTabs(["Office", "Game day", "League"], depth: 1)
        advance(pick: "To season review")
        stop = "Season review"
        crawlTabs(["Office", "Game day"], depth: 1)
        report()
    }

    func testTapThroughTheSeasonReviewAndRetention() throws {
        try launch(fixture: "review-731")
        stop = "Season review"
        crawlTabs(["Office", "Team", "Personnel", "Game day", "League"], depth: 2)
        press(barButton("Open retention period"))
        awaitIdle()
        if firstJob.waitForExistence(timeout: 10) {
            crawl(depth: 1, path: "Job offers after dismissal")
            takeAJob()
        }
        stop = "Retention"
        crawlTabs(["Office", "Personnel"], depth: 2)
        report()
    }

    func testTapThroughFreeAgency() throws {
        try launch(fixture: "retention-731")
        press(barButton("Open free agency"))
        press(app.buttons["End retention and open free agency"])
        awaitIdle()
        stop = "Free agency"
        crawlTabs(["Office", "Personnel"], depth: 2)
        selectTab("Office")
        press(app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Resolve bidding round'")).firstMatch)
        awaitIdle()
        stop = "Free agency round 2"
        crawlTabs(["Office", "Personnel"], depth: 1)
        report()
    }

    func testTapThroughTheDraftAndCamp() throws {
        try launch(fixture: "draft-731")
        stop = "Before the draft"
        crawlTabs(["Office", "Personnel"], depth: 1)
        press(barButton("Start the draft"))
        press(app.buttons["Begin the draft"])
        awaitIdle()
        stop = "Draft"
        press(barButton("Make your draft pick"))
        runTheDraft()
        stop = "Camp"
        crawlTabs(["Office", "Team", "Personnel"], depth: 1)
        report()
    }

    private func launch(fixture name: String) throws {
        let bundle = Bundle(for: SeasonTapThroughTests.self)
        let file = try XCTUnwrap(bundle.url(forResource: "\(name).career", withExtension: "lzma")
            ?? bundle.url(forResource: "\(name).career", withExtension: "lzma", subdirectory: "Fixtures"),
            "The UI test bundle is missing the \(name) fixture.")
        app.launchEnvironment["SUNDAY_CAREER_FIXTURE"] = file.path
        app.launchArguments = ["-welcomeTourSeen", "YES"]
        app.launch()
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60), "The \(name) fixture did not open.")
    }

    private func report() {
        let list = findings.map(\.description).joined(separator: "\n")
        let summary = XCTAttachment(string: "Opened \(opened) screens and buttons. \(findings.count) findings.\n\n" + list)
        summary.name = "Tap-through findings"
        summary.lifetime = .keepAlways
        add(summary)
        XCTAssertTrue(findings.isEmpty, "\(findings.count) dead ends in the tap-through:\n" + list)
    }

    // MARK: The season

    private var firstJob: XCUIElement {
        app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'job-offer-'")).firstMatch
    }

    private func takeAJob() {
        press(firstJob)
        let accept = app.buttons.matching(NSPredicate(format: "label BEGINSWITH 'Accept '")).firstMatch
        crawl(depth: 1, path: "Interview")
        press(accept)
        XCTAssertTrue(app.tabBars.firstMatch.waitForExistence(timeout: 60))
        awaitIdle()
    }

    private func barButton(_ label: String) -> XCUIElement {
        selectTab("Office")
        return app.buttons[label]
    }

    /// Opens the advance sheet and runs the calendar to a quick pick until the pick no longer applies.
    private func advance(pick: String) {
        for _ in 0..<12 {
            press(barButton("Advance several weeks"))
            XCTAssertTrue(app.buttons["advance-go"].waitForExistence(timeout: 15))
            let choice = app.buttons[pick]
            guard choice.waitForExistence(timeout: 3) else {
                app.buttons["Cancel"].tap()
                return
            }
            choice.tap()
            app.buttons["advance-go"].tap()
            awaitIdle()
            dismissAlerts()
            if app.buttons["Open retention period"].exists { return }
        }
        note(pick, kind: "Calendar", detail: "The calendar did not reach \(pick) in twelve advances.")
    }

    private func runTheDraft() {
        let camp = app.buttons["Review proposed 53"]
        for _ in 0..<12 {
            let skip = app.buttons["draft-my-pick"]
            if skip.waitForExistence(timeout: 5) {
                if !visited.contains("draft-live") {
                    visited.insert("draft-live")
                    crawl(depth: 1, path: "Draft day")
                }
                if skip.exists { skip.tap(); awaitIdle() }
            }
            if camp.exists || app.staticTexts["draft-complete"].exists { break }
            guard app.navigationBars["Draft board"].waitForExistence(timeout: 30) else {
                note("Draft", kind: "Stuck", detail: "Neither the draft board nor the end of the draft appeared.")
                capture("Draft stuck")
                return
            }
            if !visited.contains("draft-board") {
                visited.insert("draft-board")
                crawl(depth: 2, path: "Draft board")
            }
            let candidate = app.buttons.matching(NSPredicate(format: "identifier BEGINSWITH 'prospect-'")).firstMatch
            press(candidate)
            let pick = app.buttons["draft-player"]
            XCTAssertTrue(pick.waitForExistence(timeout: 20))
            if !visited.contains("draft-report") {
                visited.insert("draft-report")
                crawl(depth: 1, path: "Scouting report on the clock")
            }
            pick.tap()
            awaitIdle()
        }
        if app.staticTexts["draft-complete"].exists, app.navigationBars.buttons.count > 0 {
            app.navigationBars.buttons.element(boundBy: 0).tap()
        }
    }

    // MARK: The crawler

    private func crawlTabs(_ tabs: [String], depth: Int) {
        for tab in tabs {
            selectTab(tab)
            scrollToTop()
            crawl(depth: depth, path: tab)
        }
    }

    /// Taps one button or row of each kind on the current screen, at the top and two scrolls down, and checks
    /// what each opens. Screens it opens are crawled `depth - 1` more levels.
    private func crawl(depth: Int, path: String) {
        guard depth > 0, let start = snapshot() else { return }
        let home = screenKey(start)
        checkScreen(start, path: path)
        for page in 0..<3 {
            if page > 0 {
                let before = digest(snapshot())
                app.swipeUp(velocity: .slow)
                if digest(snapshot()) == before { break }
            }
            guard let shot = snapshot() else { return }
            for target in candidates(in: shot) {
                let key = "\(stop)|\(home)|\(family(of: target))"
                guard !visited.contains(key) else { continue }
                visited.insert(key)
                probe(target, from: shot, home: home, path: path, depth: depth)
                if !returnTo(home, page: page) {
                    note(path, kind: "Lost", detail: "Could not come back after \(name(of: target)).")
                    return
                }
            }
        }
    }

    private func probe(_ target: XCUIElementSnapshot, from before: XCUIElementSnapshot, home: String, path: String, depth: Int) {
        let label = name(of: target)
        let here = "\(path) > \(label)"
        app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: target.frame.midX, dy: target.frame.midY)).tap()
        opened += 1
        Thread.sleep(forTimeInterval: 1.2)
        if dismissAlerts() { return }
        guard var after = snapshot() else { return }
        if screenKey(after) != home {
            after = waitForContent(after, path: here)
            checkScreen(after, path: here)
            crawl(depth: depth - 1, path: here)
        } else if digest(after) == digest(before) {
            // A menu or popover shows outside the screen's own tree on some runs: look once more.
            Thread.sleep(forTimeInterval: 0.8)
            if let again = snapshot(), digest(again) == digest(before), !menuIsOpen {
                note(here, kind: "Dead button", detail: "Tapping it changed nothing on the screen.")
                capture("Dead button \(here)")
            }
        }
        closeMenus()
    }

    /// The buttons and rows on screen between the bars, without the back button, the tab bar or career actions.
    private func candidates(in root: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
        let window = root.frame
        let navBottom = all(in: root).filter { $0.elementType == .navigationBar }.map(\.frame.maxY).max() ?? window.minY
        let tabTop = all(in: root).filter { $0.elementType == .tabBar }.map(\.frame.minY).min() ?? window.maxY
        var seen = Set<String>()
        return all(in: root).filter { element in
            guard [.button, .cell, .link, .segmentedControl].contains(element.elementType) || isRowLink(element),
                  element.isEnabled, !element.frame.isEmpty else { return false }
            let inNavBar = element.frame.maxY <= navBottom + 1
            if inNavBar {
                // Toolbar buttons count; the back button and the career list button do not.
                guard element.frame.minX > window.width * 0.3, element.elementType == .button else { return false }
            } else {
                guard element.frame.midY > navBottom, element.frame.midY < tabTop - 4 else { return false }
            }
            guard element.frame.minY >= window.minY, element.frame.maxY <= window.maxY else { return false }
            let words = (element.identifier + " " + element.label).lowercased()
            if Self.actionWords.contains(where: { words.contains($0) }) { return false }
            if element.elementType == .segmentedControl { return false }
            let key = family(of: element)
            if seen.contains(key) { return false }
            seen.insert(key)
            return true
        }
    }

    private func isRowLink(_ element: XCUIElementSnapshot) -> Bool {
        element.elementType == .other && element.identifier.hasSuffix("-row")
    }

    /// One tap per kind of row: "payroll-player-1832" and "payroll-player-77" are one family.
    private func family(of element: XCUIElementSnapshot) -> String {
        let base = element.identifier.isEmpty ? element.label : element.identifier
        return base.replacingOccurrences(of: "[0-9]+", with: "#", options: .regularExpression)
    }

    private func name(of element: XCUIElementSnapshot) -> String {
        let label = element.label.isEmpty ? element.identifier : element.label
        return String(label.prefix(60))
    }

    // MARK: Checks

    private func checkScreen(_ root: XCUIElementSnapshot, path: String) {
        let texts = all(in: root).filter { [.staticText, .button, .cell, .textField].contains($0.elementType) }
        let words = texts.flatMap { [$0.label, ($0.value as? String) ?? ""] }.filter { !$0.isEmpty }
        if words.count < 3 && all(in: root).filter({ $0.elementType == .image }).isEmpty {
            note(path, kind: "Empty screen", detail: "The screen shows \(words.count) words of content.")
            capture("Empty \(path)")
        }
        for text in Set(words) {
            if let hit = Self.placeholderPatterns.first(where: { pattern in
                pattern == "nil" ? text.range(of: "\\bnil\\b", options: .regularExpression) != nil : text.contains(pattern)
            }) {
                note(path, kind: "Placeholder text", detail: "\"\(text.prefix(120))\" contains \(hit == "\u{2014}" ? "an em dash" : hit).")
            }
        }
    }

    /// Gives a screen 25 seconds to finish loading, and reports one that never does.
    private func waitForContent(_ shot: XCUIElementSnapshot, path: String) -> XCUIElementSnapshot {
        var current = shot
        for _ in 0..<25 where all(in: current).contains(where: { $0.elementType == .activityIndicator }) {
            Thread.sleep(forTimeInterval: 1)
            guard let next = snapshot() else { break }
            current = next
        }
        if all(in: current).contains(where: { $0.elementType == .activityIndicator }) {
            note(path, kind: "Endless loading", detail: "Still loading after 25 seconds.")
            capture("Loading \(path)")
        }
        return current
    }

    // MARK: Moving around

    /// Comes back to the screen the crawl started from: back buttons, then sheet buttons, then a swipe down.
    private func returnTo(_ home: String, page: Int) -> Bool {
        for _ in 0..<6 {
            guard let shot = snapshot() else { return false }
            if screenKey(shot) == home { return true }
            dismissAlerts()
            closeMenus()
            let close = ["Done", "Close", "Cancel", "Not yet", "Continue career", "Back to board", "Keep browsing"]
                .map { app.buttons[$0] }.first { $0.exists && $0.isHittable }
            let back = app.navigationBars.firstMatch.buttons.element(boundBy: 0)
            if let close, screenKey(shot).hasPrefix("sheet") || !back.exists {
                close.tap()
            } else if back.exists && back.isHittable && back.frame.minX < app.frame.width * 0.3 {
                back.tap()
            } else if let close {
                close.tap()
            } else {
                app.swipeDown(velocity: .fast)
            }
            Thread.sleep(forTimeInterval: 0.8)
        }
        guard let shot = snapshot() else { return false }
        if screenKey(shot) == home { return true }
        // Last resort: reselecting the tab returns its stack to the first screen.
        if let tab = app.tabBars.buttons.allElementsBoundByIndex.first(where: { $0.isSelected }) {
            tab.tap()
            Thread.sleep(forTimeInterval: 1)
        }
        for _ in 0..<page { app.swipeUp(velocity: .slow) }
        return snapshot().map(screenKey) == home
    }

    /// The navigation titles on screen, plus whether a sheet covers the tabs.
    private func screenKey(_ root: XCUIElementSnapshot) -> String {
        let bars = all(in: root).filter { $0.elementType == .navigationBar }.map { $0.identifier }.joined(separator: "/")
        let tabs = all(in: root).contains { $0.elementType == .tabBar && $0.frame.minY < root.frame.maxY - 10 }
        let backs = all(in: root).filter { $0.elementType == .navigationBar }
            .flatMap(\.children).filter { $0.elementType == .button && $0.frame.minX < root.frame.width * 0.3 }.count
        return (tabs ? "" : "sheet:") + bars + "#\(backs)"
    }

    private func digest(_ root: XCUIElementSnapshot?) -> String {
        guard let root else { return "" }
        return all(in: root).map { element in
            "\(element.elementType.rawValue)|\(element.identifier)|\(element.label)|\(element.value ?? "")|\(element.isSelected)|\(Int(element.frame.minY))"
        }.joined(separator: "\n")
    }

    private var menuIsOpen: Bool {
        app.otherElements["PopoverDismissRegion"].exists || app.collectionViews["ContextMenu"].exists || app.menus.count > 0
    }

    private func closeMenus() {
        let region = app.otherElements["PopoverDismissRegion"]
        if region.exists { region.tap(); Thread.sleep(forTimeInterval: 0.5) }
        if app.menus.count > 0 {
            app.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.06)).tap()
            Thread.sleep(forTimeInterval: 0.5)
        }
    }

    @discardableResult private func dismissAlerts() -> Bool {
        let alert = app.alerts.firstMatch
        guard alert.exists else { return false }
        let safe = ["Cancel", "Not now", "Keep", "OK", "Close"].map { alert.buttons[$0] }.first { $0.exists }
        (safe ?? alert.buttons.element(boundBy: alert.buttons.count - 1)).tap()
        Thread.sleep(forTimeInterval: 0.5)
        return true
    }

    private func scrollToTop() {
        let status = app.statusBars.firstMatch
        if status.exists { status.tap() }
        for _ in 0..<3 { app.swipeDown(velocity: .fast) }
    }

    private func selectTab(_ label: String) {
        dismissAlerts()
        let button = app.tabBars.buttons[label].firstMatch
        XCTAssertTrue(button.waitForExistence(timeout: 60), "Missing the \(label) tab")
        button.tap()
        if !button.isSelected { button.tap() }
        // A second tap on the selected tab returns its stack to the first screen.
        button.tap()
        Thread.sleep(forTimeInterval: 0.6)
    }

    private func press(_ element: XCUIElement, timeout: TimeInterval = 40) {
        _ = element.waitForExistence(timeout: 5)
        for _ in 0..<6 where !element.exists || !element.isHittable { app.swipeUp() }
        if !element.exists || !element.isHittable {
            for _ in 0..<8 where !element.exists || !element.isHittable { app.swipeDown() }
        }
        XCTAssertTrue(element.waitForExistence(timeout: timeout), "Missing \(element.description) at \(stop)")
        element.tap()
    }

    private func awaitIdle() {
        for _ in 0..<4 {
            let idle = NSPredicate { _, _ in !self.app.activityIndicators.firstMatch.exists }
            if XCTWaiter.wait(for: [XCTNSPredicateExpectation(predicate: idle, object: nil)], timeout: 90) == .completed { return }
        }
    }

    // MARK: Snapshots

    private func snapshot() -> XCUIElementSnapshot? { try? app.snapshot() }

    private func all(in root: XCUIElementSnapshot) -> [XCUIElementSnapshot] {
        var out: [XCUIElementSnapshot] = []
        var stack = [root]
        while let next = stack.popLast() {
            out.append(next)
            stack.append(contentsOf: next.children.reversed())
        }
        return out
    }

    private func note(_ path: String, kind: String, detail: String) {
        findings.append(Finding(stop: stop, path: path, kind: kind, detail: detail))
    }

    private func capture(_ name: String) {
        let image = XCTAttachment(screenshot: app.screenshot())
        image.name = "\(stop) · \(name)"
        image.lifetime = .keepAlways
        add(image)
    }
}
