extension CareerFixtureTests {
    func testNewsMatchesReleasedRowsOnFiledCareers() throws {
        for fixture in ["camp-731", "draft-731"] {
            var game = try open(fixture)
            game.fileRetiredPlayerHistories()
            let files = game.historyArchive.filed.count
            XCTAssertGreaterThan(files, 0)

            for pair in 1...6 {
                let before: [LeagueHeadline], after: [LeagueHeadline]
                let fullSeconds: TimeInterval, projectedSeconds: TimeInterval
                if pair.isMultiple(of: 2) {
                    var start = ProcessInfo.processInfo.systemUptime
                    after = game.leagueFeed
                    projectedSeconds = ProcessInfo.processInfo.systemUptime - start
                    start = ProcessInfo.processInfo.systemUptime
                    before = game.baselineLeagueFeed(checkingCancellation: {})
                    fullSeconds = ProcessInfo.processInfo.systemUptime - start
                } else {
                    var start = ProcessInfo.processInfo.systemUptime
                    before = game.baselineLeagueFeed(checkingCancellation: {})
                    fullSeconds = ProcessInfo.processInfo.systemUptime - start
                    start = ProcessInfo.processInfo.systemUptime
                    after = game.leagueFeed
                    projectedSeconds = ProcessInfo.processInfo.systemUptime - start
                }
                XCTAssertFalse(before.isEmpty)
                XCTAssertEqual(after, before, fixture)
                print("News pair \(fixture) \(pair) \(files) files \(before.count) rows full \(fullSeconds) s projected \(projectedSeconds) s")
            }
        }
    }
}
