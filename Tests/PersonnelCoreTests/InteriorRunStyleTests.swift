import XCTest
@testable import PersonnelCore

final class InteriorRunStyleTests: XCTestCase {
    func testTheTwoWaysToPlayTheCutbackRespondToAGuardAndRespectAssignedCalls() throws {
        let clubs = Career(seed: 98242).clubs
        let offense = try AvailableRoster(clubs[18])
        func group(_ team: GameClub) throws -> Formation {
            Formation(attackers: offense, defenders: try AvailableRoster(team), nickel: false, heavy: false,
                      targetDraw: 0.3, leftEdge: false, offensiveWear: [:], defensiveWear: [:])
        }
        let standard = try group(clubs[19])
        let playerID = standard.defense[2].id
        let slot = try XCTUnwrap(clubs[19].players.firstIndex { $0.id == playerID })
        var attacking = clubs[19], anchoring = clubs[19]
        attacking.players[slot].style.gapAttack = 1
        anchoring.players[slot].style.gapAttack = 0
        let shoot = try group(attacking), square = try group(anchoring)
        let pressed = RunRead(space: 0.4, zone: true, back: shoot.back, draw: 0)
        XCTAssertTrue(pressed.pressed)
        XCTAssertNil(BacksideRunBlock.read(in: shoot, zone: false, runner: pressed, assigned: false, seed: 4))
        XCTAssertNil(BacksideRunBlock.read(in: shoot, zone: true, runner: pressed, assigned: true, seed: 4))
        let open = RunRead(space: 1, zone: true, back: shoot.back, draw: 0)
        XCTAssertNil(BacksideRunBlock.read(in: shoot, zone: true, runner: open, assigned: false, seed: 4))
        var attackBrokeCut = false, attackOpenedCut = false, same = 0, arms = [0, 0]
        for seed in 0..<600 {
            var draw = RandomSource(seed: UInt64(seed))
            let trackDraw = draw.unit()
            func record(_ formation: Formation) throws -> (BacksideRunBlock, RunFitArrival.Track) {
                let result = try XCTUnwrap(BacksideRunBlock.read(in: formation, zone: true, runner: pressed,
                                                                 assigned: false, seed: UInt64(seed)))
                XCTAssertEqual(result.block.tackleID, playerID)
                XCTAssertEqual(result.block.guardID, standard.offense[3].id)
                let track = RunFitArrival.runnerTrack(in: formation, zone: true, read: pressed, front: nil,
                                                       optionGive: false, draw: trackDraw, backside: result)
                return (result.block, track)
            }
            let a = try record(shoot), b = try record(square)
            if a.0.approach == .shoot { arms[0] += 1 }
            if b.0.approach == .shoot { arms[1] += 1 }
            if a.0.approach == b.0.approach {
                XCTAssertEqual(a.0, b.0)
                XCTAssertEqual(a.1, b.1)
                same += 1
            } else if a.1 == .cutback && b.1 != .cutback {
                attackOpenedCut = true
            } else if a.1 != .cutback && b.1 == .cutback {
                attackBrokeCut = true
            }
        }
        XCTAssertGreaterThan(arms[0], arms[1] * 3)
        XCTAssertGreaterThan(same, 0)
        XCTAssertTrue(attackOpenedCut)
        XCTAssertTrue(attackBrokeCut)
    }

    func testTrackedChoicesSurviveTotalsAndUnchartedFilesStayUnlabelled() throws {
        let prior = try JSONDecoder().decode(Tendencies.self, from: Data(#"{"vertical":0.1,"risk":0.2,"patience":0.9}"#.utf8))
        XCTAssertNil(prior.gapAttack)
        var player = try XCTUnwrap(Career(seed: 98242).clubs[19].depth(at: .dt).first)
        player.style = prior
        let original = player.gapAttackPreference
        player.age += 1
        player.skills.awareness = 99
        XCTAssertEqual(player.gapAttackPreference, original)
        var work = InteriorRunWork()
        work.shot = 6
        XCTAssertNil(work.styleNote)
        var old = PlayerLine()
        XCTAssertNil(old.interiorRunWork)
        var new = PlayerLine()
        new.snaps = 14
        new.interiorRunWork = work
        old.add(new)
        work.shot = 2
        work.square = 1
        new.interiorRunWork = work
        old.add(new)
        let reopened = try JSONDecoder().decode(PlayerLine.self, from: JSONEncoder().encode(old))
        XCTAssertEqual(reopened.interiorRunWork?.styleNote, "Shoots gaps · shot the gap on 8/9 backside blocks")
        let note = try XCTUnwrap(reopened.interiorRunWork?.styleNote)
        XCTAssertEqual(reopened.supportingFacts(at: .dt).first, note)
        XCTAssertFalse(reopened.supportingFacts(at: .edge).contains(note))
    }
}
