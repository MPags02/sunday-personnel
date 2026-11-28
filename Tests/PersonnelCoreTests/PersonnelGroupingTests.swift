import XCTest
@testable import PersonnelCore

final class PersonnelGroupingTests: XCTestCase {
    func testSecondTightEndsTradeRoleMedicalCoverAndKickingDutyFollowTheStaff() throws {
        var career = Career(seed: 918)
        let club = career.openings[0], buyer = (club + 1) % 32
        try career.acceptJob(club)
        let depth = career.clubs[club].depth(at: .te)
        let starter = depth[0], second = depth[1], third = depth[2]
        let proposal = TradeProposal(id: 1, buyer: buyer, seller: club, offered: TradeAssets(),
                                     wanted: TradeAssets(players: [third.id]), year: career.year, week: 1)
        var injury = PlayEvent(id: 3, quarter: 2, seconds: 80, offenseID: club, down: 1, toGo: 10, spot: 35, kind: .run, yards: 1)
        injury.injuredID = second.id
        injury.recoveryWeeks = 3
        for attack in [Attack.protected, .spread] {
            var sample = career
            sample.clubs[club].plan.offense = attack
            let heavy = attack == .protected
            let room = try XCTUnwrap(sample.tradeImpact(proposal, for: club).first { $0.hasPrefix("TE after trade") })
            XCTAssertTrue(room.contains(heavy ? "\(starter.name), \(second.name)." : "Next up · \(second.name)"))
            let available = try AvailableRoster(sample.clubs[club])
            let kicker = available.specialist(.k)
            XCTAssertEqual(available.kickingUnit(with: kicker).first { $0.position == .te }?.id, heavy ? third.id : second.id)
            sample.recordInjury(injury, home: club, away: buyer, preseason: false)
            XCTAssertEqual(sample.injuriesByPlayer?[second.id]?.last?.followUp?.otherStarters, heavy ? [starter.id] : nil)
            XCTAssertEqual(sample.clubs[club].players, career.clubs[club].players)
        }
    }

    func testRivalSeeksCoverForASecondStartingTightEndAndKeepsTheGMChartIntact() throws {
        var game = Career(seed: 684)
        let gm = game.openings[0], club = (gm + 1) % 32
        try game.acceptJob(gm)
        let original = game.clubs[gm].players
        let group = game.clubs[club].depth(at: .te)
        for p in group.dropFirst() {
            let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == p.id })
            game.clubs[club].players[index].weeksOut = 4
        }
        for attack in [Attack.spread, .protected] {
            var sample = game
            sample.clubs[club].plan.offense = attack
            _ = try sample.prepareRivalRosters()
            let moved = sample.market?.reserves?.injured[club]?.filter { $0.position == .te } ?? []
            XCTAssertEqual(moved.count, attack == .protected ? 1 : 0)
            XCTAssertEqual(sample.clubs[gm].players, original)
        }
    }

    func testLegacySecondaryUsesItsOnFieldNickelRate() {
        for coverage in Coverage.allCases {
            var plan = StaffPlan(offense: .zone, defense: coverage)
            XCTAssertEqual(Position.cb.startingJobs(in: plan), coverage == .quarters ? 3 : 2)
            plan.nickelRate = 0.8
            XCTAssertEqual(Position.cb.startingJobs(in: plan), 3)
            plan.nickelRate = 0.4
            XCTAssertEqual(Position.cb.startingJobs(in: plan), 2)
        }
    }
}
