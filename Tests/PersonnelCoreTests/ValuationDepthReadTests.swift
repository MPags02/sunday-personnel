import XCTest
@testable import PersonnelCore

/// A valuation's expected role compares the player with the club's depth through the observer's read of each player
/// already there: the club's staff read for a club, the public read for the player's agent.
final class ValuationDepthReadTests: XCTestCase {
    private func role(observed: Int, peers: [Int], seats: Int) -> Double {
        let observed = Double(observed)
        let available = peers.prefix(seats)
        guard available.count == seats else { return min(1, max(0.15, 0.83 + (observed - 45) * 0.032)) }
        let replacement = available.min()!
        let ahead = available.filter { $0 > Int(observed) }.count
        return min(1, max(0.15, 0.83 + (observed - Double(replacement)) * 0.032 - Double(ahead) / Double(seats) * 0.25))
    }

    func testExpectedRoleReadsTheDepthThroughTheObserver() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        let target = game.market?.phase == .season ? game.year - 1 : game.year
        var members: [Int: Set<Int>] = [:]
        for club in game.clubs.indices where club != user { members[club] = Set(game.clubs[club].players.map(\.id)) }
        game.market?.lastRosterSeason = FiledRosterSeason(year: target, complete: false, playersByClub: members)
        game.market?.reserves?.injured = [:]
        for club in game.clubs.indices {
            for i in game.clubs[club].players.indices { game.clubs[club].players[i].weeksOut = 0 }
        }
        // A season of public film on every rostered player sharpens the agent's read of him.
        var film = PlayerLine()
        film.snaps = 600
        for club in game.clubs { for player in club.players { game.market?.lastSeason[player.id] = film } }
        let pool = try XCTUnwrap(game.market?.freeAgents.filter { $0.weeksOut == 0 })
        var checked = 0, clubBlind = 0, agentBlind = 0
        for club in game.clubs.filter({ $0.id != user }).prefix(5) {
            for position in [Position.qb, .wr, .cb, .ot, .lb, .s] {
                let seats = position.startingJobs(in: club.plan)
                let depth = club.depth(at: position)
                for player in pool.filter({ $0.position == position }).prefix(3) {
                    let staff = depth.map { game.staffGrade(of: $0, for: club.id) }
                    let observed = game.staffGrade(of: player, for: club.id)
                    let value = game.evaluation(of: player, for: club.id)
                    XCTAssertEqual(value.expectedRole, role(observed: observed, peers: staff, seats: seats), accuracy: 1e-9,
                                   "club \(club.id) \(position) \(player.id)")
                    let blind = depth.map { Evaluation.grade($0, observer: club.id) }
                    if abs(role(observed: observed, peers: blind, seats: seats) - value.expectedRole) > 1e-9 { clubBlind += 1 }
                    let public_ = depth.map { game.overallRead(of: $0, by: nil) }
                    let agentObserved = game.overallRead(of: player, by: nil)
                    let agent = game.agentEvaluation(of: player, for: club.id)
                    XCTAssertEqual(agent.expectedRole, role(observed: agentObserved, peers: public_, seats: seats), accuracy: 1e-9,
                                   "agent \(club.id) \(position) \(player.id)")
                    let agentNoFilm = depth.map { Evaluation.grade($0, observer: Evaluation.independentObserver) }
                    if abs(role(observed: agentObserved, peers: agentNoFilm, seats: seats) - agent.expectedRole) > 1e-9 { agentBlind += 1 }
                    checked += 1
                }
            }
        }
        XCTAssertEqual(checked, 90)
        XCTAssertGreaterThan(clubBlind, 10, "A read without film would misjudge the club's depth for many of these players.")
        XCTAssertGreaterThan(agentBlind, 10, "The agent's public read uses the film on each player.")
    }
}
