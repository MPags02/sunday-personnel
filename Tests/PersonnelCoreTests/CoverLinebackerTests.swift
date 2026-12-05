import XCTest
@testable import PersonnelCore

/// On a passing down a rival coach brings in his best cover linebacker; the GM's depth chart stands (#422).
final class CoverLinebackerTests: XCTestCase {
    private func linebackers(reserve: Skills) throws -> (AvailableRoster, [Int]) {
        var team = Career(seed: 64516).clubs[4]
        let depth = team.depth(at: .lb)
        let ids = Array(depth.prefix(3).map(\.id))
        let even = Skills(power: 70, speed: 70, technique: 70, awareness: 70, hands: 50, stamina: 70)
        for i in team.players.indices where team.players[i].position == .lb {
            team.players[i].skills = team.players[i].id == ids[2] ? reserve : even
            team.players[i].weeksOut = ids.contains(team.players[i].id) ? 0 : 2
        }
        return (try AvailableRoster(team), ids)
    }

    func testAClearlyBetterFreshCoverLinebackerReplacesTheWeakestCoverStarter() throws {
        let cover = Skills(power: 55, speed: 84, technique: 78, awareness: 80, hands: 55, stamina: 70)
        let (roster, ids) = try linebackers(reserve: cover)
        let seats = roster.passingDownLinebackers(seats: [4, 5], wear: [:])
        XCTAssertTrue(seats.values.contains { $0.id == ids[2] })
        XCTAssertEqual(seats.count, 2)
        // A worn reserve stays on the bench.
        XCTAssertTrue(roster.passingDownLinebackers(seats: [4, 5], wear: [ids[2]: 0.95]).isEmpty)
    }

    func testAnEqualReserveDoesNotDisplaceAStarter() throws {
        let even = Skills(power: 70, speed: 71, technique: 70, awareness: 70, hands: 50, stamina: 70)
        let (roster, _) = try linebackers(reserve: even)
        XCTAssertTrue(roster.passingDownLinebackers(seats: [4, 5], wear: [:]).isEmpty)
    }

    func testOnlyRivalsBringInCoverLinebackers() throws {
        var career = Career(seed: 64511)
        try career.acceptJob(career.openings[0])
        let user = try XCTUnwrap(career.userClub)
        var rivalSwaps = 0, userSwaps = 0
        for fixture in career.schedule.filter({ $0.week <= 2 }) {
            let home = career.weeklyPlan(for: fixture.home, against: fixture.away)
            let away = career.weeklyPlan(for: fixture.away, against: fixture.home)
            XCTAssertEqual(home.team.plan.bindingLinebackerDepth == true, fixture.home == user)
            var match = try FootballGame(home: home.team, away: away.team, seed: UInt64(fixture.home * 97 + fixture.away))
            let game = match.finish()
            for event in game.events where event.defensiveUnit.count == 11 && event.personnel?.nickel == true {
                let club = event.offenseID == game.homeID ? away.team : home.team
                let starters = club.players.filter { $0.position == .lb && $0.weeksOut == 0 }.prefix(2).map(\.id)
                let seats = event.defensiveUnit[4...5].filter { id in club.players.first { $0.id == id }?.position == .lb }
                let reserveIn = seats.contains { !starters.contains($0) }
                guard reserveIn else { continue }
                if club.id == user { userSwaps += 1 } else { rivalSwaps += 1 }
            }
        }
        XCTAssertGreaterThan(rivalSwaps, 0)
        // The GM's linebackers change only through his depth chart's own injury and fatigue cover.
        XCTAssertLessThan(userSwaps * 10, rivalSwaps)
    }
}
