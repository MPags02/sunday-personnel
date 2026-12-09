import XCTest
@testable import PersonnelCore

final class PuntFirstTackleTests: XCTestCase {
    private func player(_ id: Int, _ position: Position, _ grade: Double) -> Athlete {
        let skills = Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
        return Athlete(id: id, name: "Player \(id)", position: position, age: 25, skills: skills,
                       style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    func testAMadeTackleStopsTheRunWhereTheGunnerMetItAndAMissLetsItGoOn() {
        let runner = player(1, .wr, 72), gunner = player(2, .cb, 72)
        var held = 0, slipped = 0, lostGround = 0
        for seed in UInt64(1)...2_000 {
            let open = PuntFirstTackle.resolve(runner: runner, gunner: gunner, space: 8, openingGain: 8, seed: seed)
            if open.slipped {
                slipped += 1
                XCTAssertGreaterThan(open.yards, 8)
            } else {
                held += 1
                XCTAssertEqual(open.yards, 8)
            }
            // The same gunner arriving as the returner turns stops him at the catch or behind it.
            let early = PuntFirstTackle.resolve(runner: runner, gunner: gunner, space: -3, openingGain: 2, seed: seed)
            if early.slipped {
                XCTAssertGreaterThan(early.yards, 2)
            } else {
                XCTAssertLessThanOrEqual(early.yards, 0)
                if early.yards < 0 { lostGround += 1 }
            }
        }
        XCTAssertGreaterThan(held, slipped)
        XCTAssertGreaterThan(slipped, 0)
        XCTAssertGreaterThan(lostGround, 0)
    }

    func testASureTacklerAndATightSpaceBothFinishMoreReturns() {
        let runner = player(1, .wr, 75)
        func misses(_ gunner: Athlete, space: Double) -> Int {
            (UInt64(1)...4_000).filter {
                PuntFirstTackle.resolve(runner: runner, gunner: gunner, space: space, openingGain: 7, seed: $0).slipped
            }.count
        }
        XCTAssertLessThan(misses(player(2, .cb, 88), space: 6), misses(player(3, .cb, 58), space: 6))
        XCTAssertLessThan(misses(player(2, .cb, 72), space: 0), misses(player(2, .cb, 72), space: 25))
    }

    func testPlayedReturnsShowBothStopsAtTheCatchAndMissedFirstTackles() throws {
        let teams = Career(seed: 591_591).clubs
        var stopped = 0, missed = 0, returns = 0
        for seed in UInt64(1)...40 {
            var game = try FootballGame(home: teams[Int(seed) % 16], away: teams[16 + Int(seed) % 16], seed: seed)
            while !game.record.final {
                guard let play = game.advance(), play.kind == .punt, play.returnerID != nil, let yards = play.returnYards,
                      play.puntChart?.muff == nil, play.kickReturnFoul == nil, play.contactFumble == nil else { continue }
                returns += 1
                if yards <= 0 { stopped += 1 }
                guard let chase = play.puntChart?.pursuit else { continue }
                missed += 1
                // A gunner who missed is the tackler only when he ran the play down from behind.
                if chase.tacklerID == chase.beatenGunnerID { XCTAssertEqual(chase.recoveredToTackle, true) }
                XCTAssertGreaterThan(yards, 0)
            }
        }
        XCTAssertGreaterThan(returns, 40)
        XCTAssertGreaterThan(stopped, 0)
        XCTAssertGreaterThan(missed, 0)
    }
}
