import XCTest
@testable import PersonnelCore

final class ReceiverRotationTests: XCTestCase {
    func testHealthyReliefReplacesOnlyTheTiredReceiversAssignment() throws {
        var team = Career(seed: 64516).clubs[4]
        let receivers = team.depth(at: .wr)
        let ids = Array(receivers.prefix(4).map(\.id))
        for i in team.players.indices where team.players[i].position == .wr {
            team.players[i].skills = receivers[0].skills
            team.players[i].weeksOut = ids.contains(team.players[i].id) ? 0 : 2
        }
        let regular = try AvailableRoster(team)
        let tired = [ids[0]: 0.72]
        XCTAssertEqual(regular.receivers(for: 3, wear: [:]).map(\.id), Array(ids.prefix(3)))
        XCTAssertEqual(regular.receivers(for: 3, wear: tired).map(\.id), [ids[3], ids[1], ids[2]])
        XCTAssertEqual(regular.receivers(for: 2, wear: tired).map(\.id), [ids[2], ids[1]])
        XCTAssertEqual(regular.receivers(for: 3, wear: [ids[0]: 0.72, ids[3]: 0.67]).map(\.id), Array(ids.prefix(3)))
        XCTAssertEqual(regular.club.players, team.players)

        let backup = try XCTUnwrap(team.players.firstIndex { $0.id == ids[3] })
        team.players[backup].skills = Skills(power: 35, speed: 35, technique: 35, awareness: 35, hands: 35, stamina: 35)
        let thin = try AvailableRoster(team)
        XCTAssertEqual(thin.receivers(for: 3, wear: tired).map(\.id), Array(ids.prefix(3)))
        XCTAssertEqual(thin.receivers(for: 3, wear: [ids[0]: 1.05]).map(\.id), [ids[3], ids[1], ids[2]])
        team.players[backup].weeksOut = 2
        XCTAssertEqual(try AvailableRoster(team).receivers(for: 3, wear: [ids[0]: 1.15]).map(\.id), Array(ids.prefix(3)))
    }

    func testCompletedVerticalRouteCostsMoreThanAnUntargetedReleaseOnTheSamePlay() throws {
        let league = Career(seed: 64516)
        let home = league.clubs[4], away = league.clubs[8]
        var deepRoutes = 0, reliefReceptions = 0
        let backups = Set(home.depth(at: .wr).dropFirst(3).map(\.id))
        let receivers = Set(home.depth(at: .wr).map(\.id))
        for seed in UInt64(1)...24 {
            var game = try FootballGame(home: home, away: away, seed: seed)
            for play in game.finish().events where play.offenseID == home.id {
                if let injury = play.injuredID, receivers.contains(injury) { break }
                if play.kind == .completion, let target = play.targetID, backups.contains(target) {
                    XCTAssertTrue(play.offensiveUnit.contains(target))
                    reliefReceptions += 1
                }
                guard let pass = play.pass, pass.lookedDeep, pass.actionTime >= pass.routeTime,
                      let first = play.firstReadID, receivers.contains(first),
                      let other = play.offensiveUnit.first(where: {
                          receivers.contains($0) && $0 != first && $0 != pass.secondRead?.receiverID && $0 != play.targetID
                      }) else { continue }
                XCTAssertGreaterThan(play.receiverExertion(first), play.receiverExertion(other))
                deepRoutes += 1
            }
        }
        XCTAssertGreaterThan(deepRoutes, 0)
        XCTAssertGreaterThan(reliefReceptions, 0)
    }
}
