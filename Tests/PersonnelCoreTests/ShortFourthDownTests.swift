import XCTest
@testable import PersonnelCore

final class ShortFourthDownTests: XCTestCase {
    func testDistancePuntCreditAndReachableKickChangeTheSameStaffDecision() throws {
        let career = Career(seed: 78450)
        let offense = try AvailableRoster(career.clubs[7]), defense = try AvailableRoster(career.clubs[19])
        var staff = offense.club.plan
        staff.fourthDownWillingness = nil
        staff.aggression = 0.60
        let kicker = offense.placekicker
        func choices(spot: Int, distance: Int, margin: Int = 0, time: Int = 600, timeouts: Int = 2, opponentTimeouts: Int = 2,
                     kicker: Athlete, staff: StaffPlan) -> Int {
            (0..<1000).reduce(0) { count, index in
                let keep = staff.keepShortDrive(spot: spot, distance: distance, margin: margin, quarter: 4, seconds: time,
                                                timeouts: timeouts, opponentTimeouts: opponentTimeouts,
                                                kicker: Placekicking(kicker), offense: offense, defense: defense,
                                                draw: (Double(index) + 0.5) / 1000)
                return count + (keep ? 1 : 0)
            }
        }
        let ownOne = choices(spot: 33, distance: 1, kicker: kicker, staff: staff)
        let middleOne = choices(spot: 47, distance: 1, kicker: kicker, staff: staff)
        let ownTwo = choices(spot: 33, distance: 2, kicker: kicker, staff: staff)
        XCTAssertGreaterThan(ownOne, ownTwo)
        XCTAssertGreaterThan(middleOne, ownOne)
        XCTAssertLessThan(ownOne, 1000)
        XCTAssertGreaterThan(ownTwo, 0)
        XCTAssertEqual(choices(spot: 52, distance: 3, kicker: kicker, staff: staff), 0)
        var cautious = staff, aggressive = staff
        cautious.aggression = 0.2
        aggressive.aggression = 0.82
        XCTAssertGreaterThan(choices(spot: 40, distance: 1, kicker: kicker, staff: aggressive),
                             choices(spot: 40, distance: 1, kicker: kicker, staff: cautious))
        let coveredKick = choices(spot: 76, distance: 2, margin: -3, time: 55, kicker: kicker, staff: staff)
        let needSix = choices(spot: 76, distance: 2, margin: -6, time: 55, kicker: kicker, staff: staff)
        XCTAssertLessThan(coveredKick, needSix)
        let twoScores = choices(spot: 35, distance: 2, margin: -13, time: 500, kicker: kicker, staff: staff)
        let oneScore = choices(spot: 35, distance: 2, margin: -6, time: 500, kicker: kicker, staff: staff)
        XCTAssertGreaterThan(twoScores, oneScore)
        XCTAssertGreaterThan(oneScore, choices(spot: 35, distance: 2, margin: -2, time: 500, kicker: kicker, staff: staff))
        XCTAssertGreaterThan(choices(spot: 35, distance: 2, margin: -6, time: 210, timeouts: 0, kicker: kicker, staff: staff),
                             choices(spot: 35, distance: 2, margin: -6, time: 210, timeouts: 3, kicker: kicker, staff: staff))
        XCTAssertGreaterThan(choices(spot: 44, distance: 1, margin: 2, time: 60, opponentTimeouts: 0, kicker: kicker, staff: staff),
                             choices(spot: 44, distance: 1, margin: 2, time: 60, opponentTimeouts: 3, kicker: kicker, staff: staff))
        var accurate = kicker, erratic = kicker
        accurate.skills.power = 93; accurate.skills.technique = 94
        erratic.skills.power = 44; erratic.skills.technique = 36
        XCTAssertGreaterThan(choices(spot: 63, distance: 2, kicker: erratic, staff: staff),
                             choices(spot: 63, distance: 2, kicker: accurate, staff: staff))
    }

    func testTheHeadCoachOwnsFourthDownsAcrossAPromotionAndAnOlderSave() throws {
        var career = Career(seed: 78450)
        let team = career.openings[0], rival = (team + 1) % 32
        try career.acceptJob(team)
        let oldHead = try XCTUnwrap(career.staffMember(.head, club: team))
        let nextHead = try XCTUnwrap(career.staffMember(.offense, club: team))
        career.clubs[team].plan.fourthDownWillingness = nil
        XCTAssertEqual(career.weeklyPlan(for: team, against: rival).team.plan.fourthDownWillingness,
                       oldHead.fourthDownWillingness)
        let genericRisk = career.clubs[team].plan.aggression
        try career.promoteCoordinator(.offense)
        XCTAssertEqual(career.clubs[team].plan.aggression, genericRisk)
        XCTAssertEqual(career.clubs[team].plan.fourthDownWillingness, nextHead.fourthDownWillingness)
        XCTAssertNotEqual(oldHead.fourthDownWillingness, nextHead.fourthDownWillingness)
        let saved = try PropertyListEncoder().encode(career.clubs[team].plan)
        XCTAssertEqual(try PropertyListDecoder().decode(StaffPlan.self, from: saved).fourthDownWillingness,
                       nextHead.fourthDownWillingness)
    }

    func testAStaffCanKeepPossessionOrPuntBeforeItsOwnForty() throws {
        let career = Career(seed: 78450)
        var home = career.clubs[7], away = career.clubs[19]
        home.plan.fourthDownWillingness = 0.79
        away.plan.fourthDownWillingness = 0.46
        var results = Set<String>()
        for seed in 20...220 {
            var game = try FootballGame(home: home, away: away, seed: UInt64(seed))
            for p in game.finish().events where p.quarter <= 3 && p.down == 4 && p.toGo == 1 && (25..<40).contains(p.spot) {
                if p.kind == .punt { results.insert("punt") }
                else if p.kind == .run || p.pass != nil {
                    results.insert("offense")
                    XCTAssertEqual(p.offensiveUnit.count, 11)
                    XCTAssertEqual(p.defensiveUnit.count, 11)
                }
            }
            if results.count == 2 { break }
        }
        XCTAssertEqual(results, ["punt", "offense"])
    }
}
