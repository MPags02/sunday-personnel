import XCTest
@testable import PersonnelCore

final class ReserveTests: XCTestCase {
    func testRecoveryFollowsACutPlayerThroughWaiversFreeAgencyAndThePracticeSquad() throws {
        var game = Career(seed: 733)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.market?.phase = .camp
        let rival = try XCTUnwrap(game.clubs.first { club in
            club.id != user && club.players.contains { $0.age <= 25 && $0.grade < 65 }
        })
        let index = try XCTUnwrap(rival.players.firstIndex { $0.age <= 25 && $0.grade < 65 })
        let id = rival.players[index].id
        game.clubs[rival.id].players[index].weeksOut = 4
        let follow = MedicalFollowUp(position: rival.players[index].position, otherStarters: nil, adjustment: 0)
        game.injuriesByPlayer = [id: [.init(year: game.year + 1, week: 1, club: rival.id, expectedWeeks: 4, preseason: true, followUp: follow)]]
        try game.release(id, from: rival.id)
        try game.playPreseason()
        XCTAssertEqual(game.market?.reserves?.waivers.first { $0.id == id }?.athlete.weeksOut, 3)
        game.settleWaivers()
        try game.playPreseason()
        XCTAssertEqual(game.market?.freeAgents.first { $0.id == id }?.weeksOut, 2)
        try game.signPracticePlayer(id)
        try game.playPreseason()
        XCTAssertEqual(game.market?.reserves?.practice[user]?.first { $0.id == id }?.weeksOut, 1)
        game.market?.phase = .season
        try game.advanceWeek()
        XCTAssertEqual(game.market?.reserves?.practice[user]?.first { $0.id == id }?.weeksOut, 0)
        let cleared = try XCTUnwrap(game.injuriesByPlayer?[id]?.last)
        XCTAssertEqual(cleared.club, rival.id)
        XCTAssertEqual(cleared.followUp?.elapsed, 4)
        XCTAssertEqual(cleared.followUp?.clearance, "After \(game.year) Week 1")
        XCTAssertTrue(cleared.followUp?.cover.isEmpty == true)
        try game.release(try XCTUnwrap(game.clubs[user].players.last).id)
        try game.activateReserve(id)
        XCTAssertEqual(game.clubs[user].players.first { $0.id == id }?.weeksOut, 0)
    }

    func testReserveSalaryCountsAndPlayerReturns() throws {
        var game = Career(seed: 448)
        let user = game.openings[2]
        try game.acceptJob(user)
        let starter = game.clubs[user].depth(at: .wr)[0].id
        let index = try XCTUnwrap(game.clubs[user].players.firstIndex { $0.id == starter })
        game.clubs[user].players[index].weeksOut = 2
        let cap = game.market!.committed(game.clubs[user])
        try game.placeOnIR(starter)
        XCTAssertEqual(game.market!.committed(game.clubs[user]), cap)
        XCTAssertEqual(game.clubs[user].players.count, 52)
        XCTAssertThrowsError(try game.activateReserve(starter))
        try game.advanceWeek(); try game.advanceWeek()
        try game.activateReserve(starter)
        XCTAssertTrue(game.clubs[user].players.contains { $0.id == starter })
        XCTAssertEqual(game.clubs[user].depth(at: .wr).first?.id, starter)
        XCTAssertEqual(game.clubs[user].players.count, 53)
    }

    func testClearedStarterCanReturnForAnotherPositionWithAnAtomicRelease() throws {
        var game = Career(seed: 448)
        let club = game.openings[2]
        try game.acceptJob(club)
        let starter = try XCTUnwrap(game.clubs[club].depth(at: .wr).first)
        let starterIndex = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == starter.id })
        game.clubs[club].players[starterIndex].weeksOut = 2
        try game.placeOnIR(starter.id)
        let fill = try XCTUnwrap(game.market?.freeAgents.first { game.considersPracticeJob($0, club: club) })
        try game.signPracticePlayer(fill.id)
        try game.activateReserve(fill.id)
        let beforeClearance = game
        XCTAssertThrowsError(try game.activateReserve(starter.id, releasing: fill.id))
        XCTAssertEqual(game, beforeClearance)

        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        let cleared = game
        let review = try XCTUnwrap(game.injuryReturn(for: starter.id, club: club))
        XCTAssertEqual(review.priorRank, 1)
        XCTAssertEqual(review.active, 53)
        let exit = try XCTUnwrap(review.options.first { $0.release.player.position != .wr && $0.id != fill.id && $0.roomAfter >= 0 })
        XCTAssertEqual(exit.returnSlot, "WR1")
        XCTAssertGreaterThanOrEqual(exit.release.healthyAfter, exit.release.player.position.startingJobs(in: game.clubs[club].plan))
        XCTAssertEqual(game, cleared)
        XCTAssertThrowsError(try game.activateReserve(starter.id))
        XCTAssertThrowsError(try game.activateReserve(starter.id, releasing: -1))
        XCTAssertEqual(game, cleared)

        var short = cleared
        short.market?.dead[club] = [LeagueMarket.standardCap * 2]
        let before = short
        XCTAssertThrowsError(try short.activateReserve(starter.id, releasing: exit.id))
        XCTAssertEqual(short, before)

        try game.activateReserve(starter.id, releasing: exit.id)
        XCTAssertEqual(game.clubs[club].players.count, 53)
        XCTAssertEqual(game.clubs[club].depth(at: .wr).first?.id, starter.id)
        XCTAssertTrue(game.clubs[club].players.contains { $0.id == fill.id })
        XCTAssertFalse(game.clubs[club].players.contains { $0.id == exit.id })
        let market = try XCTUnwrap(game.market)
        XCTAssertEqual(market.cap - market.committed(game.clubs[club]), exit.roomAfter)
        XCTAssertEqual((market.dead[club]?.first ?? 0) - (cleared.market?.dead[club]?.first ?? 0), exit.release.charges.first ?? 0)
        XCTAssertNil(game.injuryReturn(for: starter.id, club: club))
        let completed = game
        XCTAssertThrowsError(try game.activateReserve(starter.id, releasing: fill.id))
        XCTAssertEqual(game, completed)
    }

    func testPracticePromotionAndWaiverSettlement() throws {
        var game = Career(seed: 733)
        let user = game.openings[0]
        try game.acceptJob(user)
        let rookie = try XCTUnwrap(game.clubs[user].players.first { $0.age <= 25 })
        let developmental = try XCTUnwrap(game.market!.freeAgents.first { game.considersPracticeJob($0, club: user) })
        try game.release(rookie.id)
        XCTAssertTrue(game.market!.reserves!.waivers.contains { $0.id == rookie.id })
        try game.signPracticePlayer(developmental.id)
        XCTAssertFalse(game.clubs[user].players.contains { $0.id == developmental.id })
        try game.activateReserve(developmental.id)
        try game.advanceWeek()
        XCTAssertFalse(game.market!.reserves!.waivers.contains { $0.id == rookie.id })
        XCTAssertTrue(game.clubs[user].players.contains { $0.id == developmental.id })
    }

    func testRivalRestoresClearedKickerWhenHisVacatedRosterSpotWentToAnotherPosition() throws {
        var game = Career(seed: 5137)
        let user = game.openings[0]
        try game.acceptJob(user)
        let club = (user + 1) % game.clubs.count
        let kicker = try XCTUnwrap(game.clubs[club].depth(at: .k).first)
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == kicker.id })
        game.clubs[club].players[index].weeksOut = 2
        try game.placeOnIR(kicker.id, for: club)
        let backup = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr && $0.weeksOut == 0 })
        game.market?.freeAgents.removeAll { $0.id == backup.id }
        game.clubs[club].players.append(backup)
        game.market?.contracts[backup.id] = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        let before = game.clubs[club]
        let userOrder = game.clubs[user].players.map(\.id)
        let paid = game.market?.contracts[kicker.id]
        _ = try game.prepareRivalRosters()
        let after = game.clubs[club]
        XCTAssertEqual(after.depth(at: .k).first?.id, kicker.id)
        XCTAssertEqual(after.players.count, 53)
        XCTAssertFalse(game.market?.reserves?.injured[club]?.contains { $0.id == kicker.id } == true)
        XCTAssertEqual(game.market?.contracts[kicker.id], paid)
        XCTAssertEqual(game.clubs[user].players.map(\.id), userOrder)
        let exits = before.players.filter { player in !after.players.contains { $0.id == player.id } }
        let exit = try XCTUnwrap(exits.first)
        XCTAssertEqual(exits.count, 1)
        let jobs = exit.position.startingJobs(in: before.plan)
        XCTAssertFalse(before.depth(at: exit.position).prefix(jobs).contains { $0.id == exit.id })
        XCTAssertGreaterThanOrEqual(after.depth(at: exit.position).filter { $0.weeksOut == 0 }.count, jobs)
        XCTAssertLessThanOrEqual(game.market!.committed(after), game.market!.cap)
        let chart = after.players.map(\.id)
        _ = try game.prepareRivalRosters()
        XCTAssertEqual(game.clubs[club].players.map(\.id), chart)
    }

    func testRivalSearchesForAnInjuryReplacementWithoutAHumanBid() throws {
        var game = Career(seed: 919)
        let user = game.openings[0]
        try game.acceptJob(user)
        let rival = (user + 1) % 32
        let starter = try XCTUnwrap(game.clubs[rival].depth(at: .k).first)
        let i = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.id == starter.id })
        game.clubs[rival].players[i].weeksOut = 4
        try game.advanceWeek()
        XCTAssertTrue(game.market?.reserves?.injured[rival]?.contains { $0.id == starter.id } == true)
        XCTAssertTrue(game.clubs[rival].depth(at: .k).contains { $0.id != starter.id && $0.weeksOut == 0 })
        XCTAssertLessThanOrEqual(game.market!.committed(game.clubs[rival]), game.market!.cap)
    }
}
