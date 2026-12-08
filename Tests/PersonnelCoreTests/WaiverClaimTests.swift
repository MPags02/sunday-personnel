import XCTest
@testable import PersonnelCore

final class WaiverClaimTests: XCTestCase {
    private func wire() throws -> (Career, Int, Int, [Athlete], Athlete) {
        var game = Career(seed: 684)
        let club = game.openings[0], former = (club + 1) % 32
        try game.acceptJob(club)
        let cheap = try Deal(annual: 750, years: 2, guaranteed: 800, shape: .even)
        let extra = try Deal(annual: 1_100, years: 1, guaranteed: 1_000, shape: .even)
        var players: [Athlete] = []
        for i in game.clubs[former].players.indices where game.clubs[former].players[i].position == .s {
            game.clubs[former].players[i].age = 23
            game.clubs[former].players[i].skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
            let player = game.clubs[former].players[i]
            game.market?.contracts[player.id] = cheap
            game.market?.extensions[player.id] = extra
            players.append(player)
            if players.count == 2 { break }
        }
        for p in players { try game.release(p.id, from: former) }
        let i = try XCTUnwrap(game.clubs[club].players.lastIndex { $0.position == .s })
        game.clubs[club].players[i].age = 24
        let outgoing = game.clubs[club].players[i]
        game.market?.contracts[outgoing.id] = cheap
        game.market?.extensions[outgoing.id] = extra
        for id in game.clubs.indices where id != club && id != former { game.market?.dead[id] = [255_000] }
        game.market?.reserves?.openingPriority = [club] + game.clubs.indices.filter { $0 != club }
        return (game, club, former, players, outgoing)
    }

    func testTwoSavedClaimsUseOneSpotAndLeaveTheNewWaiverOpenThroughTheWeek() throws {
        var (game, club, _, pool, outgoing) = try wire()
        let prior = game.market!, roster = game.clubs[club]
        let w = try XCTUnwrap(prior.reserves?.waivers.first { $0.id == pool[0].id })
        let room = try game.waiverRoom(w, for: club, releasing: outgoing.id)
        XCTAssertThrowsError(try game.claim(w.id)) { XCTAssertEqual($0 as? DealError, .fullRoster) }
        for p in pool { try game.claim(p.id, releasing: outgoing.id) }
        game = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertEqual(game.market?.reserves?.waivers.first?.releasing(for: club), outgoing.id)
        XCTAssertEqual(game.clubs[club], roster)
        XCTAssertEqual(game.market?.dead[club], prior.dead[club])
        try game.advanceWeek()
        XCTAssertEqual(game.clubs[club].players.count, 53)
        XCTAssertEqual(game.clubs[club].depth(at: .s).last?.id, w.id)
        XCTAssertFalse(game.clubs[club].players.contains { $0.id == outgoing.id || $0.id == pool[1].id })
        let after = try XCTUnwrap(game.market)
        XCTAssertEqual(after.extensions[w.id], w.agreedExtension)
        XCTAssertEqual(after.dead[club], [800, 0, 1_000])
        XCTAssertTrue(after.reserves?.waivers.contains { $0.id == outgoing.id } == true)
        XCTAssertTrue(after.freeAgents.contains { $0.id == pool[1].id })
        XCTAssertEqual(room, (0..<3).map { after.cap - after.committed(game.clubs[club], year: $0) })
        // The Office hears how each claim came out (#511).
        let results = game.waiverClaimResults(for: club)
        XCTAssertTrue(results.contains("Waiver claim won: \(pool[0].name)"), "\(results)")
        XCTAssertTrue(results.contains { $0.hasPrefix("Claim expired for \(pool[1].name)") }, "\(results)")
        XCTAssertEqual(results.count, 2, "\(results)")
    }

    func testWithdrawAndChangedTermsProtectTheDepartingPlayer() throws {
        var (game, club, _, pool, outgoing) = try wire()
        try game.claim(pool[0].id, releasing: outgoing.id)
        try game.withdrawClaim(pool[0].id)
        XCTAssertNil(game.market?.reserves?.waivers.first?.releasing(for: club))
        try game.claim(pool[1].id, releasing: outgoing.id)
        game.market?.extensions[outgoing.id] = try Deal(annual: 9_000, years: 2, guaranteed: 18_000, shape: .even)
        let before = game.clubs[club]
        game.settleWaivers()
        XCTAssertEqual(game.clubs[club], before)
        XCTAssertEqual(game.market?.dead[club, default: []], [])
        XCTAssertEqual(game.market?.extensions[outgoing.id]?.guaranteed, 18_000)
    }

    func testClaimPreviewEndsAtTheLastSalaryOrOutstandingGuarantee() throws {
        var (game, club, _, pool, outgoing) = try wire()
        var w = try XCTUnwrap(game.market?.reserves?.waivers.first { $0.id == pool[0].id })
        let short = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        w = WaiverPlayer(athlete: w.athlete, formerClub: w.formerClub, contract: short, claims: [])
        // A saved deal without a signing bonus still spreads its guarantee over the next two seasons.
        var spread = try Deal(annual: 1_000, years: 4, guaranteed: 1_500, shape: .even)
        spread.proration = nil
        game.market?.contracts[outgoing.id] = spread
        game.market?.extensions[outgoing.id] = nil
        XCTAssertEqual(try game.waiverRoom(w, for: club, releasing: outgoing.id).count, 2)
        game.market?.extensions[outgoing.id] = short
        XCTAssertEqual(try game.waiverRoom(w, for: club, releasing: outgoing.id).count, 5)
    }

    func testCampClaimMustStillFundTheRemainingRoster() throws {
        var (game, club, _, pool, _) = try wire()
        game.market?.phase = .camp
        let w = try XCTUnwrap(game.market?.reserves?.waivers.first { $0.id == pool[0].id })
        let removals = Array(game.clubs[club].players.suffix(3))
        for p in removals { try game.release(p.id) }
        let ledger = try XCTUnwrap(game.market)
        let available = ledger.cap - ledger.committed(game.clubs[club])
        game.market?.dead[club, default: []][0] += available - w.contract.current
        XCTAssertThrowsError(try game.claim(w.id)) { XCTAssertEqual($0 as? DealError, .overCap) }
        XCTAssertTrue(try game.waiverRoom(w, for: club, releasing: nil)[0] < 0)
    }

    func testEarlyPrioritySurvivesOneWinAndSwitchesAfterWeekThree() throws {
        var (game, club, _, _, _) = try wire()
        let order = game.waiverPriority
        for i in game.schedule.indices where game.schedule[i].week == 1 {
            let homeWins = game.schedule[i].home == club || game.schedule[i].away != club
            game.schedule[i].homeScore = homeWins ? 24 : 7
            game.schedule[i].awayScore = homeWins ? 7 : 24
        }
        game.week = 3
        XCTAssertEqual(game.waiverPriority, order)
        game.week = 4
        XCTAssertEqual(game.waiverPriority, Standings.ranked(Standings.table(game.schedule)).reversed().map(\.id))
        XCTAssertNotEqual(game.waiverPriority.first, club)
    }

    func testOptionalWeeklyReportUsesLiveWaiversAndDatedOutcomesFromExistingSaves() throws {
        var (game, club, former, pool, outgoing) = try wire()
        let other = game.clubs[former].name, team = game.clubs[club].name
        try game.claim(pool[0].id, releasing: outgoing.id)
        let before = game
        XCTAssertEqual(game.weeklyWaiverReport.available.count, 2)
        XCTAssertEqual(game, before)
        try game.advanceWeek()
        let report = game.weeklyWaiverReport
        XCTAssertTrue(report.claimed.contains { $0.name == pool[0].name && $0.clubs == "\(other) → \(team)" && $0.period == "Last week" })
        XCTAssertTrue(report.cleared.contains { $0.name == pool[1].name && $0.period == "Last week" })
        XCTAssertTrue(report.available.contains { $0.id == outgoing.id })
        XCTAssertEqual(report.claimed.first { $0.name == pool[0].name }?.playerID, pool[0].id)
        XCTAssertEqual(report.cleared.first { $0.name == pool[1].name }?.playerID, pool[1].id)
        let cleared = try XCTUnwrap(game.currentPersonnel()[pool[1].id]?.player)
        XCTAssertEqual(game.marketLine(for: cleared, observer: club).range, game.displayedProGrade(cleared, observer: club).grade)
        XCTAssertFalse(game.market!.briefingNews.contains { $0.hasSuffix(" cleared waivers.") })
        var old = game.market!.transactionSeasons![game.year]!
        for i in old.indices { old[i].waiver = nil }
        game.market?.transactionSeasons?[game.year] = old
        XCTAssertEqual(game.weeklyWaiverReport.claimed.map(\.name), report.claimed.map(\.name))
        XCTAssertEqual(game.weeklyWaiverReport.cleared.map(\.name), report.cleared.map(\.name))
        // An older entry with only a name cannot be matched to a player safely.
        var unnamed = game
        for i in old.indices { old[i].playerIDs = nil }
        unnamed.market?.transactionSeasons?[game.year] = old
        let legacy = unnamed.weeklyWaiverReport
        XCTAssertEqual(legacy.cleared.map(\.name), report.cleared.map(\.name))
        XCTAssertTrue((legacy.claimed + legacy.cleared).allSatisfy { $0.playerID == nil })
        game.week += 1
        XCTAssertFalse(game.weeklyWaiverReport.claimed.contains { $0.name == pool[0].name })
    }

    func testHigherPriorityFullRivalMakesRoomAndStartsWinner() throws {
        var (game, club, former, pool, outgoing) = try wire()
        let rival = (former + 1) % 32
        game.market?.dead[rival] = []
        for p in game.clubs[rival].players { game.market?.contracts[p.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even) }
        game.market?.reserves?.openingPriority = [rival, club] + game.clubs.indices.filter { $0 != rival && $0 != club }
        game.market?.reserves?.waivers.removeAll { $0.id == pool[1].id }
        try game.claim(pool[0].id, releasing: outgoing.id)
        let before = game.clubs[club], balances = game.market!.dead[former]!
        let eligible = Set(game.clubs[rival].depth(at: .s).dropFirst(Position.s.startingJobs(in: game.clubs[rival].plan)).map(\.id))
        let old = Set(game.clubs[rival].players.map(\.id))
        game.settleWaivers()
        XCTAssertEqual(game.clubs[club], before)
        XCTAssertEqual(game.clubs[rival].players.count, 53)
        XCTAssertEqual(game.clubs[rival].depth(at: .s).first?.id, pool[0].id)
        XCTAssertEqual(eligible.intersection(old.subtracting(game.clubs[rival].players.map(\.id))).count, 1)
        XCTAssertEqual(game.market?.dead[former], zip(balances, [800, 0, 1000]).map { $0 - $1 })
    }
}
