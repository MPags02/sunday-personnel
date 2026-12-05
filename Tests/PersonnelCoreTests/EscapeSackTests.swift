import XCTest
@testable import PersonnelCore

final class EscapeSackTests: XCTestCase {
    private func athlete(_ id: Int, _ position: Position, speed: Double) -> Athlete {
        let skills = Skills(power: 70, speed: speed, technique: 70, awareness: 65, hands: 60, stamina: 75)
        return Athlete(id: id, name: "Player \(id)", position: position, age: 26, skills: skills,
                       style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    func testTheEscapeLaneRusherCanRunHimDownBehindTheLine() throws {
        let qb = athlete(1, .qb, speed: 66), end = athlete(2, .edge, speed: 80)
        // The rusher turns off his block from a standing start (#399), so he catches a passer who escaped from deep.
        let chase = try XCTUnwrap(EscapePursuit.chase(lane: .edge, quarterback: qb, start: 2.4, depth: 9.5, pursuer: end, freeAt: 2.4))
        XCTAssertEqual(chase.pursuer.id, end.id)
        XCTAssertGreaterThan(chase.contact, 2.4)
        // Speeding up takes time: he arrives later than a rusher already running at 90% of his top speed would.
        let forward = RushApproach.topSpeed(qb) * 0.60
        XCTAssertGreaterThan(chase.contact, 2.4 + 1.5 / (RushApproach.topSpeed(end) * 0.90 - forward) + 0.1)
        // He gained ground before he was caught, and the tackle did not push the spot past the line.
        XCTAssertLessThan(chase.depth, 9.5)
        XCTAssertGreaterThanOrEqual(chase.spot(secured: chase.contact + 0.3), 0)
        XCTAssertLessThan(chase.spot(secured: chase.contact + 0.3), chase.depth)
    }

    func testHeReachesTheLineWhenTheBlockHoldsLongEnoughOrThePursuerIsSlower() {
        let qb = athlete(1, .qb, speed: 66)
        XCTAssertNil(EscapePursuit.chase(lane: .interior, quarterback: qb, start: 2.4, depth: 6, pursuer: athlete(2, .dt, speed: 90), freeAt: 4.5))
        XCTAssertNil(EscapePursuit.chase(lane: .interior, quarterback: athlete(1, .qb, speed: 90), start: 2.4, depth: 6,
                                         pursuer: athlete(2, .dt, speed: 40), freeAt: 2.4))
        XCTAssertNil(EscapePursuit.chase(lane: .edge, quarterback: qb, start: 2.4, depth: 0, pursuer: athlete(2, .edge, speed: 90), freeAt: 2.4))
    }

    func testAFasterPasserIsCaughtLessOftenAndCloserToTheLine() {
        let end = athlete(2, .edge, speed: 90)
        func caught(_ speed: Double) -> (count: Int, depth: Double) {
            let qb = athlete(1, .qb, speed: speed)
            let chases = stride(from: 2.0, through: 3.6, by: 0.05).compactMap {
                EscapePursuit.chase(lane: .edge, quarterback: qb, start: 2.0, depth: 10, pursuer: end, freeAt: $0)
            }
            return (chases.count, chases.map(\.depth).reduce(0, +) / Double(max(1, chases.count)))
        }
        let slow = caught(55), fast = caught(70)
        XCTAssertGreaterThan(slow.count, fast.count)
        XCTAssertGreaterThan(fast.count, 0)
        XCTAssertLessThan(fast.depth, slow.depth + 0.01)
    }

    func testAnEscapeRunDownBehindTheLineIsASackForThePursuer() throws {
        let league = Career(seed: 81802)
        var escapes = 0, short = 0
        // Short escape sacks are a minority, so keep playing until twelve escapes include one.
        for seed in UInt64(1)...480 where escapes < 12 || short == 0 {
            var game = try FootballGame(home: league.clubs[Int(seed % 8)], away: league.clubs[8 + Int(seed % 8)], seed: seed)
            let result = game.finish()
            for play in result.events where play.kind == .sack && play.contactFumble == nil {
                let pass = try XCTUnwrap(play.pass)
                guard let first = play.rusherID, let finisher = play.defenderID, first != finisher,
                      pass.sackFinish?.sharedID == nil, pass.sackFinish?.tackleAssistID == nil else { continue }
                escapes += 1
                let depth = try XCTUnwrap(pass.sackDepth)
                XCTAssertEqual(play.yards, max(-play.spot, SackFinish.yards(depth: depth, field: play.spot)))
                // The pursuer threatened the passer before reaching him, so he is charted with a pressure:
                // the first one when he was the first within reach, or one that joined it.
                XCTAssertTrue(play.chartedPressureRusherID == finisher
                              || pass.additionalPressures?.contains { $0.rusherID == finisher } == true, "game \(seed)")
                if -play.yards <= 2 { short += 1 }
            }
        }
        XCTAssertGreaterThanOrEqual(escapes, 12)
        XCTAssertGreaterThan(short, 0)
    }
}
