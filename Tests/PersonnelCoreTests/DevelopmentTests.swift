import XCTest
@testable import PersonnelCore

final class DevelopmentTests: XCTestCase {
    func testFieldPositionMattersToThePunterMarket() throws {
        let club = Career(seed: 8102).clubs[0]
        let player = try XCTUnwrap(club.depth(at: .p).first)
        func estimate(net: Int, expectation: Int) -> Int {
            var line = PlayerLine()
            line.snaps = 64
            line.punting = PuntingLine(punts: 64, yards: 2900, net: net, insideTwenty: 16, expectedNet: expectation)
            return Evaluation.value(player, to: club, line: line, cap: LeagueMarket.standardCap).estimate
        }
        XCTAssertGreaterThan(estimate(net: 2500, expectation: 2300), estimate(net: 2000, expectation: 2300))
        XCTAssertEqual(estimate(net: 1800, expectation: 1700), estimate(net: 2500, expectation: 2400))
    }

    func testDifferentAssignmentsTeachDifferentThingsWithoutChangingDraftFile() throws {
        var game = Career(seed: 8102)
        let club = game.openings[0]
        try game.acceptJob(club)
        let prospect = try XCTUnwrap(game.draft?.board.first { $0.athlete.position == .qb })
        var original = prospect.athlete
        original.skills = Skills(power: 65, speed: 65, technique: 65, awareness: 65, hands: 65, stamina: 65)
        let coach = game.staffMember(.development, club: club)
        var line = PlayerLine()
        line.snaps = 840
        line.attempts = 512
        line.sacksTaken = 35
        var plan = game.clubs[club].plan
        plan.offense = .protected
        func review(_ plan: StaffPlan, local: PlayerLine) -> (Athlete, DevelopmentReview) {
            var p = original, rng = RandomSource(seed: 230)
            let report = DevelopmentWork.progress(&p, season: line, local: local, club: club, plan: plan, coach: coach,
                                                  onPracticeSquad: false, recovering: false, random: &rng)
            return (p, report)
        }
        let vertical = review(plan, local: line)
        plan.offense = .zone
        let timing = review(plan, local: line), traded = review(plan, local: PlayerLine())
        XCTAssertGreaterThan(vertical.0.skills.power, timing.0.skills.power)
        XCTAssertGreaterThan(timing.0.skills.awareness, vertical.0.skills.awareness)
        XCTAssertGreaterThan(timing.0.skills.awareness, traded.0.skills.awareness)
        XCTAssertEqual(traded.0.style.vertical, original.style.vertical)
        let season = PlayerSeason(year: game.year, club: club, line: line, development: timing.1)
        XCTAssertTrue(season.developmentNotes(at: .qb, observer: club).contains { $0.contains("timing passer") })
        let rivalNotes = season.developmentNotes(at: .qb, observer: (club + 1) % 32)
        XCTAssertEqual(rivalNotes, ["547 pass attempts and sacks on season film."])
        XCTAssertEqual(game.draft?.board.first { $0.id == prospect.id }, prospect)
    }

    func testPracticeAndSpecialTeamsDoNotCountAsStartingOffensiveSnaps() throws {
        var game = Career(seed: 8180)
        let club = game.openings[0]
        try game.acceptJob(club)
        var p = try XCTUnwrap(game.clubs[club].depth(at: .wr).last)
        var special = PlayerLine()
        special.snaps = 220
        special.specialSnaps = 220
        var normal = special
        normal.specialSnaps = 0
        normal.targets = 58
        p.age = 23
        func train(_ line: PlayerLine, recovering: Bool) -> (Athlete, DevelopmentReview) {
            var copy = p, rng = RandomSource(seed: 419)
            let report = DevelopmentWork.progress(&copy, season: line, local: line, club: club, plan: game.clubs[club].plan,
                                                  coach: nil, onPracticeSquad: false, recovering: recovering, random: &rng)
            return (copy, report)
        }
        let gunner = train(special, recovering: false), starter = train(normal, recovering: false)
        XCTAssertGreaterThan(starter.0.skills.hands, gunner.0.skills.hands)
        XCTAssertGreaterThan(starter.0.skills.awareness, gunner.0.skills.awareness)
        XCTAssertGreaterThan(starter.0.skills.technique, train(normal, recovering: true).0.skills.technique)
        let archived = PlayerSeason(year: game.year, club: club, line: special, development: gunner.1)
        XCTAssertTrue(archived.developmentNotes(at: .wr, observer: club).contains { $0.contains("220 of 220") })
    }
}
