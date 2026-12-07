import XCTest
@testable import PersonnelCore

final class ThrowTimingTests: XCTestCase {
    func testAnUnderneathRouteBreaksLaterTheDeeperItIsRun() {
        let clubs = Career(seed: 72251).clubs
        let qb = clubs[3].depth(at: .qb)[0], receiver = clubs[3].depth(at: .wr)[0]
        func mean(_ depth: Int, receiver: Athlete = receiver, qb: Athlete = qb) -> Double {
            (0..<400).map { Passing.underneathBreak(receiver: receiver, quarterback: qb, depth: depth, seed: UInt64($0)) }
                .reduce(0, +) / 400
        }
        XCTAssertLessThan(mean(3), mean(8))
        XCTAssertLessThan(mean(8), mean(13))
        var fast = receiver
        fast.skills.speed = 95
        var slow = receiver
        slow.skills.speed = 50
        XCTAssertLessThan(mean(10, receiver: fast), mean(10, receiver: slow))
        var anticipates = qb
        anticipates.skills.awareness = 95
        var late = qb
        late.skills.awareness = 50
        XCTAssertLessThan(mean(10, qb: anticipates), mean(10, qb: late))
    }

    func testCleanIntermediateThrowsLeaveLaterThanShortOnes() throws {
        let league = Career(seed: 316_316)
        var short: [Double] = [], intermediate: [Double] = []
        for fixture in league.schedule.prefix(64) {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: UInt64(316_316_000 + fixture.id))
            for play in game.finish().events {
                guard let pass = play.pass, !pass.pressured, pass.screen == nil, pass.target == .underneath,
                      pass.secondRead?.targeted != true, let air = pass.targetAirYards else { continue }
                if (1...4).contains(air) { short.append(pass.actionTime) }
                if (10...14).contains(air) { intermediate.append(pass.actionTime) }
            }
        }
        XCTAssertGreaterThan(short.count, 100)
        XCTAssertGreaterThan(intermediate.count, 100)
        let gap = intermediate.reduce(0, +) / Double(intermediate.count) - short.reduce(0, +) / Double(short.count)
        XCTAssertGreaterThan(gap, 0.3)
    }
}
