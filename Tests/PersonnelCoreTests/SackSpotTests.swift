import XCTest
@testable import PersonnelCore

final class SackSpotTests: XCTestCase {
    private func setDepth(_ play: PassEvidence, quarterback: Athlete, seed: UInt64) -> Double {
        let release = Passing.releaseTime(quarterback, window: play.routeTime)
        return ThrowGeometry.pocket(airYards: 0, alignment: .slot, releaseTime: release, seed: seed).depthBehindLine
    }

    func testSackLossIsTheDepthWhereThePasserWentDown() throws {
        let skills = Skills(power: 70, speed: 66, technique: 70, awareness: 64, hands: 70, stamina: 75)
        let style = Tendencies(vertical: 0.8, risk: 0.4, patience: 0.7)
        let qb = Athlete(id: 1, name: "Passer", position: .qb, age: 25, skills: skills, style: style)
        let wr = Athlete(id: 2, name: "Receiver", position: .wr, age: 25, skills: skills, style: style)
        let back = Athlete(id: 3, name: "Back", position: .rb, age: 25, skills: skills, style: style)
        let matchup = PassMatchup(quarterback: qb, receiver: wr, outlet: back, protection: 55, rush: 85,
                                  coverage: 75, attack: .spread, shell: .disguise)
        var deep = 0, shallow = 0, sacks = 0
        for seed in UInt64(0)..<4_096 {
            let play = Passing.resolve(matchup, seed: seed)
            guard play.result == .sacked else { continue }
            sacks += 1
            let depth = setDepth(play, quarterback: qb, seed: seed)
            XCTAssertEqual(play.yards, -Int(depth.rounded()), "seed \(seed)")
            if depth >= 9.5 { deep += 1 }
            if depth < 6.5 { shallow += 1 }
        }
        // The pocket varies, so both deep and shallow set points must appear among the sacks.
        XCTAssertGreaterThan(sacks, 200)
        XCTAssertGreaterThan(deep, 0)
        XCTAssertGreaterThan(shallow, 0)
    }

    func testGoalLineIsJudgedBeforeTheLossIsRounded() {
        XCTAssertEqual(SackFinish.yards(depth: 2.62, field: 3), -2)
        XCTAssertEqual(SackFinish.yards(depth: 5.745, field: 6), -5)
        XCTAssertEqual(SackFinish.yards(depth: 0.9, field: 1), 0)
        XCTAssertEqual(SackFinish.yards(depth: 6.0, field: 6), -6)
        XCTAssertEqual(SackFinish.yards(depth: 6.73, field: 6), -7)
        XCTAssertEqual(SackFinish.yards(depth: 7.64, field: 60), -8)
        XCTAssertEqual(SackFinish.yards(depth: 7.49, field: 60), -7)
    }

    func testSafetyOnlyWhenThePasserWentDownInHisEndZone() throws {
        let league = Career(seed: 81802)
        var safeties = 0, pinned = 0
        for seed in UInt64(1)...4_000 where safeties == 0 || pinned == 0 {
            let start = 4 + Int(seed % 5)
            var game = try FootballGame(home: league.clubs[0], away: league.clubs[1], seed: seed,
                                        fourthQuarterSeconds: 600, homeDriveAt: start, homeTimeouts: 3)
            var call: (PassMatchup, UInt64)?
            game.observePass = { _, _, matchup, draw in call = (matchup, draw) }
            let play = try XCTUnwrap(game.advance())
            guard play.kind == .sack, let pass = play.pass, let (matchup, draw) = call,
                  play.offensiveHolding == nil, play.contactFumble == nil else { continue }
            let depth = setDepth(pass, quarterback: matchup.quarterback, seed: draw)
            let inEndZone = depth >= Double(play.spot)
            XCTAssertEqual(play.points == 2, inEndZone, "start \(start) depth \(depth)")
            let next = try XCTUnwrap(game.advance())
            if inEndZone {
                safeties += 1
                XCTAssertEqual(play.yards, -play.spot)
                XCTAssertNotNil(next.safetyKick)
            } else {
                pinned += 1
                XCTAssertEqual(play.yards, SackFinish.yards(depth: depth, field: play.spot))
                XCTAssertGreaterThanOrEqual(play.spot + play.yards, 1)
                XCTAssertEqual(next.offenseID, league.clubs[0].id)
                XCTAssertEqual(next.spot, play.spot + play.yards)
                XCTAssertEqual(next.down, 2)
            }
        }
        XCTAssertGreaterThan(safeties, 0)
        XCTAssertGreaterThan(pinned, 0)
    }
}
