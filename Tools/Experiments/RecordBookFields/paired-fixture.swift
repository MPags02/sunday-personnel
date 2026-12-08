extension CareerFixtureTests {
    func testProjectedRecordBookMatchesReleasedReaders() throws {
        var camp = try open("camp-731")
        camp.fileRetiredPlayerHistories()
        let club = try XCTUnwrap(camp.userClub)
        let filed = camp.historyArchive.filed
        XCTAssertGreaterThan(filed.count, 0)

        var repeated = camp
        // Use the same real saved stats and splits under distinct historical IDs for a larger reader sample.
        for copy in 1..<8 {
            for (id, file) in filed {
                let archiveID = copy * 1_000_000 + id
                XCTAssertNil(repeated.historyArchive.filed[archiveID])
                repeated.historyArchive.filed[archiveID] = file
            }
        }
        XCTAssertEqual(repeated.historyArchive.filed.count, 8 * filed.count)

        typealias Contents = [RecordSpan: CategorizedRecords]
        for (label, career) in [("saved-camp", camp), ("repeated-camp", repeated)] {
            for (scopeName, scope) in [("league", nil), ("club", Optional(club))] {
                let full = { career.baselineSeasonAndCareerRecords(club: scope, checkingCancellation: {}) }
                let narrow = { career.seasonAndCareerRecords(club: scope, checkingCancellation: {}) }
                func timed(_ read: () -> Contents) -> (Contents, Double) {
                    let started = ProcessInfo.processInfo.systemUptime
                    let rows = read()
                    return (rows, ProcessInfo.processInfo.systemUptime - started)
                }
                for pair in 1...4 {
                    let (first, second) = pair.isMultiple(of: 2) ? (narrow, full) : (full, narrow)
                    let measuredFirst = timed(first)
                    let measuredSecond = timed(second)
                    let (fullResult, narrowResult) = pair.isMultiple(of: 2)
                        ? (measuredSecond, measuredFirst) : (measuredFirst, measuredSecond)
                    XCTAssertEqual(fullResult.0[.season]?.count, RecordCategory.allCases.count)
                    XCTAssertEqual(fullResult.0[.career]?.count, RecordCategory.allCases.count)
                    XCTAssertEqual(fullResult.0, narrowResult.0, "\(label), \(scopeName)")
                    print("Book pair \(label) \(scopeName) \(pair) \(career.historyArchive.filed.count) files full \(fullResult.1) s projected \(narrowResult.1) s")
                }
            }
        }
    }
}
