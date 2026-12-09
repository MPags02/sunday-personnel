
extension CareerFixtureTests {
    func testSavedQuarterbackWorkRounds() throws {
        var career = try open("injury-26901")
        XCTAssertEqual(career.week, 8)
        let games = try XCTUnwrap(career.leagueGameStats)
        XCTAssertGreaterThan(games.count, 60)

        func timed<T>(_ run: () -> T) -> (value: T, milliseconds: Double) {
            let start = DispatchTime.now().uptimeNanoseconds
            let value = run()
            let elapsed = DispatchTime.now().uptimeNanoseconds - start
            return (value, Double(elapsed) / 1_000_000)
        }

        let expected = games.flatMap { $0.quarterbackWork() }
        XCTAssertGreaterThan(expected.count, 100)
        var warmed = games
        for index in warmed.indices { _ = warmed[index].memoizedQuarterbackWork() }
        for pair in 0..<10 {
            let old, new: (value: [QuarterbackOpponentWork], milliseconds: Double)
            if pair.isMultiple(of: 2) {
                old = timed { games.flatMap { $0.quarterbackWork() } }
                new = timed { warmed.indices.flatMap { warmed[$0].memoizedQuarterbackWork() } }
            } else {
                new = timed { warmed.indices.flatMap { warmed[$0].memoizedQuarterbackWork() } }
                old = timed { games.flatMap { $0.quarterbackWork() } }
            }
            XCTAssertEqual(old.value, expected)
            XCTAssertEqual(new.value, expected)
            print("QB_WORK pair=\(pair) games=\(games.count) old_ms=\(old.milliseconds) warm_ms=\(new.milliseconds)")
        }

        for _ in 0..<4 {
            let control = timed {
                var copy = career
                copy.reviewRivalQuarterbackRoomsBaseline()
                return copy
            }
            let trial = timed {
                var copy = career
                copy.reviewRivalQuarterbackRooms()
                return copy
            }
            XCTAssertTrue(control.value == trial.value, "Quarterback review changed the saved career in week \(career.week)")
            print("QB_REVIEW week=\(career.week) old_ms=\(control.milliseconds) new_ms=\(trial.milliseconds)")
            try career.advanceWeek()
        }
    }
}

extension CareerFixtureTests {
    func testRetirementArchiveOrderMatchesBaseline() throws {
        var season = Career(seed: 471)
        try season.acceptJob(season.openings[0])
        let originalPool = try XCTUnwrap(season.market?.freeAgents)
        let club = try XCTUnwrap(season.userClub)
        let oldFreeAgent = try XCTUnwrap(originalPool.first)
        season.clubs[club].players[0].age = 80
        season.market?.freeAgents[0].age = 80
        season.week = 23
        season.market?.phase = .review
        season.market?.trainingThisSeason = TrainingAttendance(year: season.year, observedWeeks: 18,
            unsignedWeeks: Dictionary(uniqueKeysWithValues: originalPool.map { ($0.id, 18) }))

        for prefix in [nil, [RetiredPlayer(athlete: oldFreeAgent, clubID: -1, year: season.year - 1)]] {
            var baseline = season
            baseline.retirees = prefix
            if prefix != nil {
                baseline.market?.freeAgents.removeFirst()
            }
            var review = baseline
            try baseline.openRetentionBaseline()
            try review.openRetention()
            let expected = try XCTUnwrap(baseline.retirees)
            XCTAssertGreaterThan(expected.count, prefix?.count ?? 0)
            XCTAssertEqual(review.retirees, expected)
            XCTAssertTrue(review == baseline)
        }
    }
}
