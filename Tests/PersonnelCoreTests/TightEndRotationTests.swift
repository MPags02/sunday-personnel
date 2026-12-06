import XCTest
@testable import PersonnelCore

final class TightEndRotationTests: XCTestCase {
    /// #419: a rested reserve relieves a worn tight end, as a receiver is relieved; a fresh or much better starter stays.
    func testRestedReserveRelievesOnlyTheWornTightEnd() throws {
        var team = try XCTUnwrap(Career(seed: 64516).clubs.first { $0.depth(at: .te).count >= 3 })
        let ends = team.depth(at: .te)
        let ids = Array(ends.prefix(3).map(\.id))
        for i in team.players.indices where team.players[i].position == .te {
            team.players[i].skills = ends[0].skills
            team.players[i].weeksOut = ids.contains(team.players[i].id) ? 0 : 2
        }
        let roster = try AvailableRoster(team)
        XCTAssertEqual(roster.tightEnds(for: 1, wear: [:]).map(\.id), [ids[0]])
        XCTAssertEqual(roster.tightEnds(for: 1, wear: [ids[0]: 0.72]).map(\.id), [ids[1]])
        XCTAssertEqual(roster.tightEnds(for: 2, wear: [ids[0]: 0.72]).map(\.id), [ids[2], ids[1]])
        XCTAssertEqual(roster.tightEnds(for: 1, wear: [ids[0]: 0.72, ids[1]: 0.67, ids[2]: 0.67]).map(\.id), [ids[0]],
                       "A reserve nearly as worn does not relieve him.")
        XCTAssertEqual(roster.club.players, team.players, "Rotation never reorders the depth chart.")
        var gm = team
        gm.plan.gmLineup = true
        XCTAssertEqual(try AvailableRoster(gm).tightEnds(for: 1, wear: [ids[0]: 1.2]).map(\.id), [ids[0]],
                       "The human GM's starting tight end is never sat.")
        XCTAssertEqual(try AvailableRoster(gm).tightEnds(for: 2, wear: [ids[0]: 1.2, ids[1]: 1.2]).map(\.id), [ids[0], ids[1]])

        // A starter far better than his reserve plays on until he is much more worn.
        for i in team.players.indices where ids.dropFirst().contains(team.players[i].id) {
            team.players[i].skills = Skills(power: 35, speed: 35, technique: 35, awareness: 35, hands: 35, stamina: 35)
        }
        let thin = try AvailableRoster(team)
        XCTAssertEqual(thin.tightEnds(for: 1, wear: [ids[0]: 0.72]).map(\.id), [ids[0]])
        XCTAssertEqual(thin.tightEnds(for: 1, wear: [ids[0]: 1.05]).first?.id, ids[1])
    }

    func testTheLeadTightEndSitsSomeSingleTightEndSnaps() throws {
        let league = Career(seed: 64516)
        let home = try XCTUnwrap(league.clubs.first { $0.depth(at: .te).count >= 2 }), away = league.clubs[home.id == 8 ? 9 : 8]
        let lead = home.depth(at: .te)[0].id, others = Set(home.depth(at: .te).dropFirst().map(\.id))
        var single = 0, leadOn = 0, reliefOn = 0
        for seed in UInt64(1)...12 {
            var game = try FootballGame(home: home, away: away, seed: seed)
            for play in game.finish().events where play.offenseID == home.id && play.personnel?.twoTightEnds == false {
                if let injury = play.injuredID, injury == lead { break }
                single += 1
                if play.offensiveUnit.contains(lead) { leadOn += 1 }
                if play.offensiveUnit.contains(where: others.contains) { reliefOn += 1 }
            }
        }
        XCTAssertGreaterThan(single, 200)
        XCTAssertGreaterThan(reliefOn, 0, "A reserve tight end plays some single-tight-end snaps.")
        XCTAssertGreaterThan(leadOn, reliefOn, "The lead tight end still plays most of them.")
    }
}
