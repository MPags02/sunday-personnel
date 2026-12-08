extension CareerFixtureTests {
    func testCombinedWeeklyReviewsKeepTheReleasedCareer() throws {
        let regular = ProcessInfo.processInfo.environment
        let directory = URL(fileURLWithPath: try XCTUnwrap(regular["WEEKLY_REFERENCE_DIR"]), isDirectory: true)
        let control = regular["WEEKLY_PROBE_ARM"] == "control"
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.sortedKeys]
        let decoder = JSONDecoder()
        for name in ["week1-918-first", "week1-650", "week1-72431"] {
            var career = try open(name)
            XCTAssertEqual(career.week, 1)
            if career.draftArchive == nil { career.draftArchive = [:] }
            XCTAssertTrue(career.openingPracticeRecruitment)
            career.staffOffice?.secureJob = true
            for week in 1...10 {
                try career.advanceWeek()
                XCTAssertEqual(career.week, week + 1)
                let output = directory.appendingPathComponent("\(name)-week-\(career.week).json")
                if control {
                    try encoder.encode(career).write(to: output)
                } else {
                    let reference = try Data(contentsOf: output)
                    let released = try decoder.decode(Career.self, from: reference)
                    XCTAssertTrue(career == released, "The complete career changed after week \(week) in \(name)")
                    XCTAssertTrue(try encoder.encode(career) == reference, "Encoded career changed after week \(week) in \(name)")
                }
            }
        }
    }
}
