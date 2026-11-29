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

    func testMissingCentersAndCornersUseHealthyNeighborsAndPreserveTheChart() throws {
        var team = Career(seed: 11).clubs[1]
        let guards = team.depth(at: .og), safeties = team.depth(at: .s)
        team.move(guards[3].id, to: 2)
        for index in team.players.indices where [.c, .cb].contains(team.players[index].position) {
            team.players[index].weeksOut = 2
        }
        let chart = team.players
        var roster = try AvailableRoster(team)
        let offense: [Position] = [.qb,.rb,.ot,.og,.c,.og,.ot,.wr,.wr,.te,.te]
        let defense: [Position] = [.edge,.dt,.dt,.edge,.lb,.lb,.cb,.cb,.cb,.s,.s]
        let starters = roster.unit(offense, wear: [:])
        XCTAssertEqual(starters[0].id, team.depth(at: .qb)[0].id)
        XCTAssertEqual(starters[3].id, guards[0].id)
        XCTAssertEqual(starters[5].id, guards[1].id)
        XCTAssertEqual(starters[4].id, guards[3].id)
        let tired = roster.unit(offense, wear: [guards[3].id: 1])
        XCTAssertEqual(tired[4].id, guards[2].id)
        XCTAssertTrue(roster.withdraw(guards[3]))
        XCTAssertEqual(roster.unit(offense, wear: [:])[4].id, guards[2].id)

        let secondary = roster.unit(defense, wear: [:])
        XCTAssertEqual(secondary[9].id, safeties[0].id)
        XCTAssertEqual(secondary[10].id, safeties[1].id)
        XCTAssertEqual(secondary[6].id, safeties[2].id)
        XCTAssertEqual(secondary[7].id, safeties[3].id)
        XCTAssertEqual(secondary[8].position, .wr)
        for unit in [starters, tired, secondary] {
            XCTAssertEqual(Set(unit.map(\.id)).count, 11)
            XCTAssertTrue(unit.allSatisfy { $0.weeksOut == 0 })
        }
        XCTAssertEqual(roster.club.players, chart)
    }

    func testKickingDutiesAndExtremeShortagesKeepElevenDistinctHealthyPlayers() throws {
        var team = Career(seed: 30).clubs[0]
        let kicker = team.depth(at: .k)[0], punter = team.depth(at: .p)[0]
        for missing in [kicker, punter] {
            var roster = try AvailableRoster(team)
            XCTAssertEqual(roster.specialist(missing.position).id, missing.id)
            XCTAssertTrue(roster.withdraw(missing))
            let replacement = roster.specialist(missing.position)
            XCTAssertEqual(replacement.id, missing.id == kicker.id ? punter.id : kicker.id)
            let kicking = roster.kickingUnit(with: replacement)
            XCTAssertEqual(kicking.first?.id, replacement.id)
            XCTAssertEqual(Set(kicking.map(\.id)).count, 11)
            XCTAssertFalse(kicking.contains { $0.position == .qb || $0.id == missing.id })
        }

        // With no ordinary returners and both specialists lost, field players cover both duties.
        let out: [Position] = [.wr,.rb,.cb,.k,.p]
        for index in team.players.indices where out.contains(team.players[index].position) { team.players[index].weeksOut = 3 }
        let short = try AvailableRoster(team)
        XCTAssertNotEqual(short.returner.position, .qb)
        XCTAssertNotEqual(short.specialist(.k).position, .qb)
        XCTAssertEqual(Set(short.kickingUnit(with: short.returner).map(\.id)).count, 11)
        XCTAssertFalse(short.handsTeam.contains { $0.position == .qb })

        // At the 11-player floor, an unrelated specialist may be the only player left.
        let last = Array(team.depth(at: .og)) + team.depth(at: .qb) + [kicker, punter] + team.depth(at: .c)
        team.players = last.map { player in var healthy = player; healthy.weeksOut = 0; return healthy }
        var exhausted = try AvailableRoster(team)
        XCTAssertFalse(exhausted.withdraw(kicker))
        let available = Set(team.players.map(\.id))
        let eleven = Array(repeating: Position.cb, count: 11)
        XCTAssertEqual(Set(exhausted.unit(eleven, wear: [:]).map(\.id)), available)
        XCTAssertEqual(Set(exhausted.kickingUnit(with: punter).map(\.id)), available)
        XCTAssertEqual(Set(exhausted.handsTeam.map(\.id)), available)
        XCTAssertEqual(team.players, exhausted.club.players)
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
