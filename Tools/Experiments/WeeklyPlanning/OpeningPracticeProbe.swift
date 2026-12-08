
extension CareerFixtureTests {
    func testOpeningPracticeAndFullWeekMatch() throws {
        defer { OpeningPracticeAudit.useReleased = false }
        for name in ["week1-918-first", "week1-650", "week1-72431"] {
            var career = try open(name)
            XCTAssertEqual(career.week, 1)
            if career.draftArchive == nil { career.draftArchive = [:] }
            XCTAssertTrue(career.openingPracticeRecruitment)

            func invite(_ released: Bool) throws -> (career: Career, keys: [String], milliseconds: Double) {
                var copy = career
                copy.settleWaivers()
                let start = DispatchTime.now().uptimeNanoseconds
                let pending = try released ? copy.fillRivalPracticeSquadsBaseline() : copy.fillRivalPracticeSquads()
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                let keys = pending.map { "\($0.club)/\($0.player.id)" }
                return (copy, keys, Double(elapsed) / 1_000_000)
            }

            for pair in 0..<6 {
                let old, new: (career: Career, keys: [String], milliseconds: Double)
                if pair.isMultiple(of: 2) {
                    old = try invite(true)
                    new = try invite(false)
                } else {
                    new = try invite(false)
                    old = try invite(true)
                }
                XCTAssertEqual(old.keys, new.keys, name)
                XCTAssertTrue(old.career == new.career, "Practice invitation changes differ in \(name)")
                print("OPENING_PRACTICE fixture=\(name) pair=\(pair) deferred=\(new.keys.count) "
                    + "old_ms=\(old.milliseconds) candidate_ms=\(new.milliseconds)")
            }

            var originalWeek = career
            OpeningPracticeAudit.useReleased = true
            try originalWeek.advanceWeek()
            OpeningPracticeAudit.useReleased = false
            try career.advanceWeek()
            XCTAssertEqual(career.week, 2)
            XCTAssertTrue(career == originalWeek, "Week 1 career changed in \(name)")
        }
    }
}
