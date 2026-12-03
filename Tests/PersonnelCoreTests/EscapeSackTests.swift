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
        let chase = try XCTUnwrap(EscapePursuit.chase(lane: .edge, quarterback: qb, start: 2.4, depth: 7.5, pursuer: end, freeAt: 2.5))
        XCTAssertEqual(chase.pursuer.id, end.id)
        XCTAssertGreaterThan(chase.contact, 2.5)
        // He gained ground before he was caught, and the tackle did not push the spot past the line.
        XCTAssertLessThan(chase.depth, 7.5)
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
        let end = athlete(2, .edge, speed: 78)
        func caught(_ speed: Double) -> (count: Int, depth: Double) {
            let qb = athlete(1, .qb, speed: speed)
            let chases = stride(from: 2.0, through: 3.6, by: 0.05).compactMap {
                EscapePursuit.chase(lane: .edge, quarterback: qb, start: 2.0, depth: 7, pursuer: end, freeAt: $0)
            }
            return (chases.count, chases.map(\.depth).reduce(0, +) / Double(max(1, chases.count)))
        }
        let slow = caught(55), fast = caught(85)
        XCTAssertGreaterThan(slow.count, fast.count)
        XCTAssertGreaterThan(fast.count, 0)
        XCTAssertLessThan(fast.depth, slow.depth + 0.01)
    }

    func testAnEscapeRunDownBehindTheLineIsASackForThePursuer() throws {
        let league = Career(seed: 81802)
        var escapes = 0, short = 0
        for seed in UInt64(1)...240 where escapes < 12 {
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
