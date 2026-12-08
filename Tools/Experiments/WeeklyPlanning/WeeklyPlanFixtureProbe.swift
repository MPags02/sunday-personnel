
extension CareerFixtureTests {
    func testWeeklyTeamOnlyPreparationMatchesTheBriefing() throws {
        for name in ["week2-918", "injury-26901", "review-731"] {
            let career = try open(name)
            let date = min(career.week, 22)
            let fixtures = career.schedule.filter { $0.week == date }
            let fixture = try XCTUnwrap(fixtures.first, name)
            let pairings = fixtures.flatMap { [($0.home, $0.away), ($0.away, $0.home)] }
            let report: (Int, Int) -> GameClub = { career.weeklyPlan(for: $0, against: $1).team }
            let teamOnly: (Int, Int) -> GameClub = { career.weeklyGameTeam(for: $0, against: $1) }

            var reportedGame = try FootballGame(home: report(fixture.home, fixture.away),
                                                away: report(fixture.away, fixture.home),
                                                seed: 64511, playoff: date > 18)
            var plannedGame = try FootballGame(home: teamOnly(fixture.home, fixture.away),
                                               away: teamOnly(fixture.away, fixture.home),
                                               seed: 64511, playoff: date > 18)
            let baseline = reportedGame.finish()
            XCTAssertTrue(plannedGame.finish() == baseline, "\(name) game records differ")

            func sample(_ planning: (Int, Int) -> GameClub) -> (teams: [GameClub], time: Double) {
                let start = DispatchTime.now().uptimeNanoseconds
                let teams = pairings.map { planning($0.0, $0.1) }
                let elapsed = DispatchTime.now().uptimeNanoseconds - start
                return (teams, Double(elapsed) / 1_000_000)
            }
            XCTAssertEqual(sample(report).teams, sample(teamOnly).teams, name)
            for trial in 0..<10 {
                let old, new: (teams: [GameClub], time: Double)
                if trial.isMultiple(of: 2) {
                    old = sample(report)
                    new = sample(teamOnly)
                } else {
                    new = sample(teamOnly)
                    old = sample(report)
                }
                XCTAssertEqual(old.teams, new.teams, name)
                print("WEEKLY_PLAN fixture=\(name) week=\(date) plans=\(pairings.count) pair=\(trial) full_ms=\(old.time) team_ms=\(new.time)")
            }
        }
    }
}
