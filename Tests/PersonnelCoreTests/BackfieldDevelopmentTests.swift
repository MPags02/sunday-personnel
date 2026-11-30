import XCTest
@testable import PersonnelCore

final class BackfieldDevelopmentTests: XCTestCase {
    private func runner(_ id: Int, age: Int = 25) -> Athlete {
        var random = RandomSource(seed: UInt64(id))
        var player = RosterFactory.athlete(id: id, position: .rb, age: age, level: 80, random: &random)
        player.skills = Skills(power: 80, speed: 80, technique: 80, awareness: 80, hands: 80, stamina: 80)
        return player
    }

    private func trained(_ original: Athlete, rushes: Int = 200, limitedPractice: Bool = false) -> Athlete {
        var player = original, draw = RandomSource(seed: 7_011)
        var reps = PlayerLine()
        reps.snaps = 690
        reps.rushes = rushes
        reps.targets = 54
        DevelopmentWork.train(&player, season: reps, local: reps, plan: nil, coach: nil,
                              shareAway: 0, recovering: limitedPractice, random: &draw)
        return player
    }

    func testIndividualPeaksAndLearnedSkillsSurviveReload() throws {
        var speed: [Double] = []
        for id in 1...64 {
            var player = runner(id)
            for age in 26...34 {
                player.age = age
                player = trained(player)
            }
            speed.append(player.skills.speed)
            XCTAssertGreaterThan(player.skills.awareness, 80)
            XCTAssertGreaterThan(player.skills.hands, 80)
            XCTAssertGreaterThan(player.skills.power, player.skills.speed)
            let restored = try JSONDecoder().decode(Athlete.self, from: JSONEncoder().encode(player))
            XCTAssertEqual(trained(restored), trained(player))
        }
        XCTAssertGreaterThan(try XCTUnwrap(speed.max()) - XCTUnwrap(speed.min()), 15)
    }

    func testLimitedRehabAndHealthyWorkDoNotApplyAUniversalCarryCutoff() {
        var player = runner(38, age: 34)
        XCTAssertEqual(trained(player, rushes: 200), trained(player, rushes: 320))
        let recovering = trained(player, limitedPractice: true)
        player.weeksOut = 7
        let stillInRehab = trained(player, limitedPractice: true)
        XCTAssertLessThan(stillInRehab.skills.stamina, recovering.skills.stamina)
        XCTAssertEqual(stillInRehab.skills.awareness, recovering.skills.awareness)
        XCTAssertEqual(stillInRehab.skills.hands, recovering.skills.hands)
    }

    func testADepletedBackNeedsMoreSnapsToRecoverAfterRepeatedWork() {
        let fresh = BackfieldWorkload(touches: 2, stamina: 48)
        let worked = BackfieldWorkload(touches: 17, stamina: 48)
        let conditioned = BackfieldWorkload(touches: 17, stamina: 85)
        XCTAssertEqual(fresh.recovery, 0.13)
        XCTAssertEqual(conditioned.recovery, fresh.recovery)
        XCTAssertLessThan(worked.recovery, fresh.recovery)
        XCTAssertGreaterThan(worked.recovery, 0)
        XCTAssertGreaterThan(worked.floor, conditioned.floor)
    }
}
