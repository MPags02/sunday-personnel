import XCTest
@testable import PersonnelCore

/// #399: a free rusher closes on the passer at his own speed and acceleration.
final class RushLastStepTests: XCTestCase {
    private func rusher(speed: Double, power: Double) -> Athlete {
        var player = Career(seed: 64531).clubs[0].depth(at: .edge)[0]
        player.skills.speed = speed
        player.skills.power = power
        return player
    }

    func testCoveringGroundFollowsHisSpeedAndAcceleration() {
        for player in [rusher(speed: 60, power: 60), rusher(speed: 85, power: 80)] {
            let top = RushApproach.topSpeed(player)
            // From a standing start it is the same run as any other.
            XCTAssertEqual(RushApproach.time(toCover: 2.5, from: 0, player), RushApproach.runTime(2.5, player), accuracy: 1e-9)
            for entry in [0.0, 1.2, 3.0, top] {
                for yards in [0.5, 2.5, 6.0] {
                    let time = RushApproach.time(toCover: yards, from: entry, player)
                    XCTAssertEqual(RushApproach.covered(time, from: entry, player), yards, accuracy: 1e-9)
                    // Never faster on average than his top speed, nor faster than his acceleration allows.
                    XCTAssertGreaterThanOrEqual(time, yards / top - 1e-9)
                    let rate = RushApproach.acceleration(player)
                    XCTAssertLessThanOrEqual(yards, entry * time + 0.5 * rate * time * time + 1e-9)
                }
            }
            // A rusher still running from a clean win reaches the passer before one who just shed a block.
            XCTAssertLessThan(RushApproach.time(toCover: 2.5, from: top, player), RushApproach.time(toCover: 2.5, from: 1.2, player))
        }
    }

    func testAPasserWhoStandsStillIsReachedAtTheRushersOwnPace() {
        let qb = Career(seed: 64531).clubs[0].depth(at: .qb)[0]
        let end = rusher(speed: 75, power: 70)
        // A passer who neither saw the rush nor drifted: an edge rusher threatening after the drop.
        let pocket = PocketMovement(setDepth: 7, release: 1.5, pressure: 1.6, interiorFirst: false, sawPressure: false,
                                    quarterback: qb, seed: 7)
        for entry in [0.0, 1.2, RushApproach.topSpeed(end)] {
            let reached = pocket.contact(lane: .edge, threat: 1.6) { RushApproach.covered($0, from: entry, end) }
            let moved = 7 - pocket.depth(at: reached)
            let distance = hypot(2.5, moved)
            // He covered exactly the ground between them at his own speed and acceleration.
            XCTAssertEqual(RushApproach.covered(reached - 1.6, from: entry, end), distance, accuracy: 1e-3)
            XCTAssertGreaterThanOrEqual(reached - 1.6, distance / RushApproach.topSpeed(end) - 1e-6)
        }
    }

    func testAnEdgeRusherNeedsMoreThanAThirdOfASecondFromHisThreat() throws {
        // An edge rusher threatens from outside the passer, so the ground to cover is never under 2.5 yards. One
        // who shed a block starts from its pace; one who won cleanly is still running. The old even pace reached
        // every one of them in about 0.33 s.
        let league = Career(seed: 64531)
        var players: [Int: Athlete] = [:]
        for club in league.clubs { for player in club.players { players[player.id] = player } }
        var shed: [Double] = [], all = 0
        for fixture in league.schedule where fixture.week <= 8 {
            var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                        seed: 64531 &* 1000 &+ UInt64(fixture.id))
            var calls: [Int: (PassMatchup, UInt64)] = [:]
            game.observePass = { _, id, look, seed in calls[id] = (look, seed) }
            for event in game.finish().events {
                guard let pass = event.pass, pass.result == .sacked, pass.rushLane == .edge, pass.blitz == nil,
                      pass.scrambleLane == nil, let finish = pass.sackFinish, finish.firstID == event.rusherID,
                      let end = players[finish.firstID], let (look, seed) = calls[event.id] else { continue }
                let gap = finish.firstContact - max(0.65, pass.pressureTime)
                // Every one of them: never faster than he can run.
                XCTAssertGreaterThanOrEqual(gap, RushApproach.time(toCover: 2.5, from: RushApproach.topSpeed(end), end) - 1e-6)
                all += 1
                var facts = PassContactFacts()
                _ = Passing.resolve(look, seed: seed, onContact: { facts = $0 }, onTackle: { _ in })
                let entry = try XCTUnwrap(facts.rushes.first { $0.rusher.id == end.id }?.entry)
                if entry < RushApproach.topSpeed(end) / 2 { shed.append(gap) }
            }
        }
        XCTAssertGreaterThan(all, 50)
        XCTAssertGreaterThan(shed.count, 20)
        // A rusher who shed a block needs more than half a second on the median.
        XCTAssertGreaterThan(shed.sorted()[shed.count / 2], 0.5)
    }
}
