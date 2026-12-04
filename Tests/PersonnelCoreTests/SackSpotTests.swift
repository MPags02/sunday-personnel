import XCTest
@testable import PersonnelCore

final class SackSpotTests: XCTestCase {
    private func setDepth(_ play: PassEvidence, quarterback: Athlete, seed: UInt64) -> Double {
        let release = Passing.releaseTime(quarterback, window: play.routeTime)
        return ThrowGeometry.pocket(airYards: 0, alignment: .slot, releaseTime: release, seed: seed).depthBehindLine
    }

    func testSackLossIsWhereTheMovingPasserWentDown() throws {
        let skills = Skills(power: 70, speed: 66, technique: 70, awareness: 64, hands: 70, stamina: 75)
        let style = Tendencies(vertical: 0.8, risk: 0.4, patience: 0.7)
        let qb = Athlete(id: 1, name: "Passer", position: .qb, age: 25, skills: skills, style: style)
        let wr = Athlete(id: 2, name: "Receiver", position: .wr, age: 25, skills: skills, style: style)
        let back = Athlete(id: 3, name: "Back", position: .rb, age: 25, skills: skills, style: style)
        // A clear rush win that still leaves the passer time to move before contact (#321 steepened the duel).
        let matchup = PassMatchup(quarterback: qb, receiver: wr, outlet: back, protection: 75, rush: 85,
                                  coverage: 75, attack: .spread, shell: .disguise)
        var climbed = 0, gaveGround = 0, sacks = 0
        for seed in UInt64(0)..<4_096 {
            let play = Passing.resolve(matchup, seed: seed)
            guard play.result == .sacked else {
                XCTAssertNil(play.sackDepth, "seed \(seed)")
                continue
            }
            sacks += 1
            let depth = try XCTUnwrap(play.sackDepth, "seed \(seed)")
            XCTAssertGreaterThanOrEqual(depth, 0)
            XCTAssertEqual(play.yards, -Int(depth.rounded()), "seed \(seed)")
            let set = setDepth(play, quarterback: qb, seed: seed)
            if depth <= set - 1 { climbed += 1 }
            if depth >= set + 1 { gaveGround += 1 }
        }
        // He does not stand on his landmark until the rush arrives. Some sacks end after a climb, others after a retreat.
        XCTAssertGreaterThan(sacks, 200)
        XCTAssertGreaterThan(climbed, sacks / 50)
        XCTAssertGreaterThan(gaveGround, sacks / 50)
    }

    private func passer(awareness: Double = 65, speed: Double = 66) -> Athlete {
        let skills = Skills(power: 70, speed: speed, technique: 70, awareness: awareness, hands: 70, stamina: 75)
        return Athlete(id: 1, name: "Passer", position: .qb, age: 25, skills: skills,
                       style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    func testAnInsidePushDrivesThePasserBackAndAnEdgeRushLetsHimClimb() {
        let qb = passer()
        var climbs = 0
        for seed in UInt64(0)..<512 {
            let inside = PocketMovement(setDepth: 7, release: 2.4, pressure: 2.4, interiorFirst: true, sawPressure: false,
                                        quarterback: qb, seed: seed)
            XCTAssertGreaterThan(inside.depth(contact: 2.7, secured: 3.0), 7.5, "seed \(seed)")
            let edge = PocketMovement(setDepth: 7, release: 2.4, pressure: 2.4, interiorFirst: false, sawPressure: false,
                                      quarterback: qb, seed: seed)
            let spot = edge.depth(contact: 2.7, secured: 3.0)
            // A climb stays inside the pocket, a few yards at most in front of his landmark.
            XCTAssertGreaterThanOrEqual(spot, 7 - 3.4 - 1e-9, "seed \(seed)")
            if spot < 6 { climbs += 1 }
        }
        XCTAssertGreaterThan(climbs, 128)
        XCTAssertLessThan(climbs, 512)
    }

    func testPocketFeelDecidesHowOftenHeClimbsAwayFromTheEdge() {
        func climbs(_ qb: Athlete) -> Int {
            (UInt64(0)..<1_024).filter { seed in
                PocketMovement(setDepth: 7, release: 2.4, pressure: 2.4, interiorFirst: false, sawPressure: false,
                               quarterback: qb, seed: seed).holdRate < 0
            }.count
        }
        XCTAssertGreaterThan(climbs(passer(awareness: 85)), climbs(passer(awareness: 50)) + 100)
    }

    func testSeeingTheRushSendsHimThroughTheLaneAwayFromIt() {
        let qb = passer()
        for seed in UInt64(0)..<256 {
            func spot(inside: Bool, saw: Bool) -> Double {
                PocketMovement(setDepth: 7, release: 2.0, pressure: 1.8, interiorFirst: inside, sawPressure: saw,
                               quarterback: qb, seed: seed).depth(contact: 2.3, secured: 2.6)
            }
            // Away from the edge he steps up through the interior. Away from an inside push he gives ground to circle it.
            XCTAssertLessThan(spot(inside: false, saw: true), spot(inside: false, saw: false), "seed \(seed)")
            XCTAssertGreaterThanOrEqual(spot(inside: true, saw: true), spot(inside: true, saw: false) - 1e-9, "seed \(seed)")
        }
    }

    func testForwardProgressCountsOnlyWhileHeIsMovingForward() {
        let qb = passer()
        for seed in UInt64(0)..<256 {
            let climbing = PocketMovement(setDepth: 7, release: 2.0, pressure: 1.8, interiorFirst: false, sawPressure: true,
                                          quarterback: qb, seed: seed)
            // A passer stepping up falls forward through part of the wrap.
            XCTAssertLessThan(climbing.depth(contact: 2.3, secured: 2.7), climbing.depth(at: 2.3), "seed \(seed)")
            let retreating = PocketMovement(setDepth: 7, release: 2.0, pressure: 1.8, interiorFirst: true, sawPressure: true,
                                            quarterback: qb, seed: seed)
            // Being driven back after contact does not move the spot.
            XCTAssertEqual(retreating.depth(contact: 2.3, secured: 2.7), retreating.depth(at: 2.3), accuracy: 1e-9)
        }
    }

    func testTheRusherReachesThePasserWhereHeIsNotWhereHeSet() {
        let qb = passer(awareness: 85)
        var climbs = 0
        for seed in UInt64(0)..<512 {
            let threat = 2.5, step = 0.33
            let edge = PocketMovement(setDepth: 7.5, release: 2.0, pressure: threat, interiorFirst: false, sawPressure: false,
                                      quarterback: qb, seed: seed)
            let reached = edge.contact(lane: .edge, threat: threat, lastStep: step)
            // From outside, the rusher covers the angle to wherever the passer has moved.
            let moved = edge.setDepth - edge.depth(at: reached)
            XCTAssertEqual((reached - threat) * 2.5 / step, hypot(2.5, moved), accuracy: 1e-6, "seed \(seed)")
            XCTAssertGreaterThan(reached, threat + step, "seed \(seed)")
            guard edge.holdRate < 0 else { continue }
            climbs += 1
            // A passer stepping up meets an inside rusher sooner than the rusher's full step to the set point.
            let inside = edge.contact(lane: .interior, threat: threat, lastStep: 0.20)
            XCTAssertLessThan(inside, threat + 0.20, "seed \(seed)")
            XCTAssertGreaterThan(inside, threat, "seed \(seed)")
            // The longer chase leaves him farther up the pocket when the edge rusher gets there.
            XCTAssertLessThan(edge.depth(at: reached), edge.depth(at: threat + step), "seed \(seed)")
        }
        XCTAssertGreaterThan(climbs, 128)
        for seed in UInt64(0)..<256 {
            // Driven back by an inside push, he is farther from the inside rusher than the set point.
            let pushed = PocketMovement(setDepth: 7, release: 2.0, pressure: 2.4, interiorFirst: true, sawPressure: false,
                                        quarterback: qb, seed: seed)
            let reached = pushed.contact(lane: .interior, threat: 2.4, lastStep: 0.20)
            XCTAssertGreaterThan(reached, 2.6, "seed \(seed)")
            XCTAssertEqual((reached - 2.4) * 2.5 / 0.20, 2.5 + pushed.depth(at: reached) - 7, accuracy: 1e-6, "seed \(seed)")
        }
    }

    func testInGamesTheFirstRusherChasesAPasserWhoMovedOffHisSpot() throws {
        let league = Career(seed: 81802)
        var sacks = 0, chased = 0
        for seed in UInt64(1)...60 {
            var game = try FootballGame(home: league.clubs[Int(seed % 8)], away: league.clubs[8 + Int(seed % 8)], seed: seed)
            for play in game.finish().events where play.kind == .sack {
                // The rusher who threatened first also made first contact, so the sack ended in the pocket.
                guard let pass = play.pass, let finish = pass.sackFinish, finish.firstID == play.rusherID else { continue }
                sacks += 1
                let step = finish.firstContact - max(0.65, pass.pressureTime)
                XCTAssertGreaterThan(step, 0, "game \(seed)")
                // No rusher's last step to a passer standing on his set point takes this long.
                if step > 0.45 { chased += 1 }
            }
        }
        XCTAssertGreaterThan(sacks, 100)
        XCTAssertGreaterThan(chased, sacks / 20)
    }

    func testAnEarlyRushCatchesHimBeforeHeFinishesHisDrop() {
        let qb = passer()
        for seed in UInt64(0)..<64 {
            let early = PocketMovement(setDepth: 8, release: 2.6, pressure: 0.7, interiorFirst: true, sawPressure: false,
                                       quarterback: qb, seed: seed)
            XCTAssertLessThan(early.depth(contact: 0.9, secured: 1.2), 8, "seed \(seed)")
            XCTAssertGreaterThanOrEqual(early.depth(contact: 0.0, secured: 0.0), 0)
        }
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
            let play = try XCTUnwrap(game.advance())
            guard play.kind == .sack, let pass = play.pass, play.offensiveHolding == nil, play.contactFumble == nil else { continue }
            let depth = try XCTUnwrap(pass.sackDepth)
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

    func testBackedUpPasserKeepsHisSetPointInFrontOfHisGoalLine() {
        for ownGoal in 1...20 {
            for release in [1.6, 2.4, 3.2] {
                for seed in UInt64(0)..<512 {
                    let open = ThrowGeometry.pocket(airYards: 8, alignment: .outside, releaseTime: release, seed: seed)
                    let backed = ThrowGeometry.pocket(airYards: 8, alignment: .outside, releaseTime: release, seed: seed,
                                                      ownGoal: ownGoal)
                    let label = "own \(ownGoal) release \(release) seed \(seed)"
                    XCTAssertLessThanOrEqual(backed.depthBehindLine, open.depthBehindLine, label)
                    XCTAssertEqual(backed.lateralDistance, open.lateralDistance, label)
                    // With room he sets two yards in front of the goal line or shallower. Without it, a three-step set.
                    XCTAssertLessThanOrEqual(backed.depthBehindLine, max(5, Double(ownGoal) - 2) + 1e-9, label)
                    if open.depthBehindLine <= Double(ownGoal) - 2 {
                        XCTAssertEqual(backed.depthBehindLine, open.depthBehindLine, label)
                    }
                }
            }
        }
    }

    func testRoomInFrontOfTheGoalLineKeepsMostSacksOutOfTheEndZone() throws {
        let skills = Skills(power: 70, speed: 66, technique: 70, awareness: 64, hands: 70, stamina: 75)
        let style = Tendencies(vertical: 0.8, risk: 0.4, patience: 0.7)
        let qb = Athlete(id: 1, name: "Passer", position: .qb, age: 25, skills: skills, style: style)
        let wr = Athlete(id: 2, name: "Receiver", position: .wr, age: 25, skills: skills, style: style)
        let back = Athlete(id: 3, name: "Back", position: .rb, age: 25, skills: skills, style: style)
        var sacks = 0, safeties = 0
        for ownGoal in 7...10 {
            let matchup = PassMatchup(quarterback: qb, receiver: wr, outlet: back, protection: 55, rush: 85,
                                      coverage: 75, attack: .spread, shell: .disguise, yardsToGoal: 100 - ownGoal)
            for seed in UInt64(0)..<4_096 {
                let play = Passing.resolve(matchup, seed: seed)
                guard play.result == .sacked else { continue }
                sacks += 1
                if try XCTUnwrap(play.sackDepth) >= Double(ownGoal) { safeties += 1 }
            }
        }
        // Only a passer driven back from his landmark or caught retreating reaches the end zone.
        XCTAssertGreaterThan(sacks, 800)
        XCTAssertLessThan(safeties * 20, sacks)
    }
}
