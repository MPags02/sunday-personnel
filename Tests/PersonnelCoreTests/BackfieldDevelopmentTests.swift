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

    func testBackCanFinishHisSeriesAndGetReliefWhenExhaustedOrHurt() throws {
        var club = Career(seed: 84217).clubs[5]
        let backs = club.depth(at: .rb)
        let lead = backs[0].id, relief = backs[1].id
        for i in club.players.indices where club.players[i].position == .rb {
            club.players[i].skills = backs[0].skills
            club.players[i].skills.stamina = 85
            club.players[i].weeksOut = 0
        }
        let roster = try AvailableRoster(club)
        XCTAssertEqual(roster.backToStartSeries(wear: [:], work: [:], draw: 0), lead)
        let work = [lead: BackfieldWorkload(touches: 20, stamina: 85)]
        XCTAssertEqual(roster.backToStartSeries(wear: [:], work: work, draw: 0.01), relief)
        XCTAssertEqual(roster.backToStartSeries(wear: [:], work: work, draw: 0.95), lead)
        XCTAssertEqual(roster.offensiveUnit(twoEnds: true, wear: [lead: 1.25], continuingBack: lead, sustainedWork: 0.65)[1].id, lead)
        XCTAssertEqual(roster.offensiveUnit(twoEnds: true, wear: [lead: 1.25])[1].id, relief)
        XCTAssertEqual(roster.offensiveUnit(twoEnds: false, wear: [lead: 2.0], continuingBack: lead)[1].id, relief)
        let index = try XCTUnwrap(club.players.firstIndex { $0.id == lead })
        club.players[index].weeksOut = 2
        let available = try AvailableRoster(club)
        XCTAssertEqual(available.offensiveUnit(twoEnds: false, wear: [:], continuingBack: lead)[1].id, relief)
    }
}
