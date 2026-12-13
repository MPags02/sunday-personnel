import XCTest
@testable import PersonnelCore

final class ReserveTests: XCTestCase {
    func testSpringRestoresTheManagedChartAfterIndividualDevelopmentAndRetirement() throws {
        var career = Career(seed: 90652)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let original = career.clubs[club].depth(at: .og)
        let formerStarter = original[0], promoted = original[2]
        for player in [original[0], original[3]] {
            let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == player.id })
            career.clubs[club].players[index].age = 24
            career.clubs[club].players[index].weeksOut = 6
            try career.placeOnIR(player.id)
        }
        career.moveOnDepthChart(promoted.id, to: 0, for: club)
        career.market?.reserves?.injured[club]?[0].weeksOut = 0
        career.week = 23
        career.market?.phase = .review
        var unranked = career
        unranked.market?.reserves?.depthBeforeInjury = nil
        unranked.market?.reserves?.peersAheadOnReturn = nil
        try unranked.openRetention()
        try career.openRetention()
        let after = career.clubs[club].depth(at: .og)
        let control = unranked.clubs[club].depth(at: .og)
        XCTAssertEqual(Array(after.prefix(2).map(\.id)), [promoted.id, formerStarter.id])
        XCTAssertNotEqual(after.map(\.id), control.map(\.id))
        XCTAssertEqual(after.sorted { $0.id < $1.id }, control.sorted { $0.id < $1.id })
        XCTAssertEqual(career.random.state, unranked.random.state)
        XCTAssertEqual(career.market?.contracts, unranked.market?.contracts)
        XCTAssertEqual(career.injuriesByPlayer, unranked.injuriesByPlayer)
        XCTAssertEqual(career.playerHistory, unranked.playerHistory)
        XCTAssertEqual(career.retirees, unranked.retirees)
        for rival in career.clubs.indices where rival != club {
            XCTAssertEqual(career.clubs[rival].players, unranked.clubs[rival].players)
        }
    }

    func testBothReturnOrdersRestoreReceiversAcrossOldSavesAndGMDepthDecisions() throws {
        var career = Career(seed: 90654)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let original = career.clubs[club].depth(at: .wr)
        let first = original[1], second = original[3], healthy = original[2]
        for player in [first, second] {
            let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == player.id })
            career.clubs[club].players[index].weeksOut = 3
            try career.placeOnIR(player.id)
        }
        for index in 0..<2 { career.market?.reserves?.injured[club]?[index].weeksOut = 0 }
        // This is the schema on the original, already-filed Redwood City save.
        career.market?.reserves?.peersAheadOnReturn = nil
        career.market?.reserves?.injuredReserveSeason = nil
        let bytes = try PropertyListEncoder().encode(career)
        for promoted in [false, true] {
            for order in [[first, second], [second, first]] {
                var replay = try PropertyListDecoder().decode(Career.self, from: bytes)
                replay.restoreInjuredDepthOrder()
                var expected = original.map(\.id)
                if promoted {
                    replay.moveOnDepthChart(healthy.id, to: 0, for: club)
                    expected.removeAll { $0 == healthy.id }
                    expected.insert(healthy.id, at: 0)
                }
                let projection = replay.clubs[club].includingInjuredReserve(replay.market?.reserves) { replay.staffGrade(of: $0, for: club) }
                XCTAssertEqual(projection.depth(at: .wr).map(\.id), expected)
                for player in order {
                    try replay.activateReserve(player.id)
                    let encoded = try PropertyListEncoder().encode(replay)
                    replay = try PropertyListDecoder().decode(Career.self, from: encoded)
                    replay.restoreInjuredDepthOrder()
                }
                XCTAssertEqual(replay.clubs[club].depth(at: .wr).map(\.id), expected)
            }
        }
    }

    func testReleasingAnotherReceiverChangesBothThePreviewAndTheRestoredSlot() throws {
        var game = Career(seed: 90654)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let original = game.clubs[club].depth(at: .wr)
        let first = original[1], second = original[3], released = original[2]
        for player in [first, second] {
            let i = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == player.id })
            game.clubs[club].players[i].weeksOut = 3
            try game.placeOnIR(player.id)
        }
        for i in 0..<2 { game.market?.reserves?.injured[club]?[i].weeksOut = 0 }
        game.completeIRWaitingPeriod(for: club)
        let additions = try XCTUnwrap(game.market?.freeAgents.filter { $0.age <= 25 && $0.grade < 65 }.prefix(2))
        XCTAssertEqual(additions.count, 2)
        for rookie in additions {
            try game.signPracticePlayer(rookie.id)
            try game.activateReserve(rookie.id)
        }
        let review = try XCTUnwrap(game.injuryReturn(for: second.id, club: club))
        let exit = try XCTUnwrap(review.options.first { $0.id == released.id })
        XCTAssertEqual(exit.returnSlot, "WR2")
        try game.activateReserve(second.id, releasing: released.id)
        let temp = try XCTUnwrap(additions.first)
        try game.activateReserve(first.id, releasing: temp.id)
        let originalIDs = Set(original.map(\.id))
        XCTAssertEqual(game.clubs[club].depth(at: .wr).filter { originalIDs.contains($0.id) }.map(\.id),
                       original.filter { $0.id != released.id }.map(\.id))
    }

    func testDepthPromotionWhileStartingTackleIsOutSurvivesHisReturn() throws {
        var game = Career(seed: 90652)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let before = game.clubs[club].depth(at: .ot)
        let starter = before[0], promoted = before[2]
        let i = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == starter.id })
        game.clubs[club].players[i].weeksOut = 2
        try game.placeOnIR(starter.id)
        game.moveOnDepthChart(promoted.id, to: 0, for: club)
        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        game.completeIRWaitingPeriod(for: club)
        var unrecorded = game
        unrecorded.market?.reserves?.depthBeforeInjury = nil
        unrecorded.market?.reserves?.peersAheadOnReturn = nil
        unrecorded.restoreInjuredDepthOrder()
        XCTAssertNil(unrecorded.injuryReturn(for: starter.id, club: club)?.priorRank)
        try unrecorded.activateReserve(starter.id)
        XCTAssertEqual(unrecorded.clubs[club].depth(at: .ot).last?.id, starter.id)
        let review = try XCTUnwrap(game.injuryReturn(for: starter.id, club: club))
        XCTAssertEqual(review.priorRank, 1)
        XCTAssertEqual(review.openSlot, "OT2")
        try game.activateReserve(starter.id)
        XCTAssertEqual(Array(game.clubs[club].depth(at: .ot).prefix(2).map(\.id)), [promoted.id, starter.id])
    }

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
        try game.advanceWeek()
        try game.advanceWeek()
        XCTAssertTrue(game.market?.reserves?.injured[user]?.contains { $0.id == starter && $0.weeksOut == 0 } == true)
        XCTAssertThrowsError(try game.activateReserve(starter))
        for _ in 0..<3 where game.injuredReserveEligibility(for: starter, club: user) != .eligible {
            try game.advanceWeek()
        }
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
        game.completeIRWaitingPeriod(for: club)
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
        // The rival with the most cap room, so the restore isn't decided by what it can afford.
        let market = try XCTUnwrap(game.market)
        let club = try XCTUnwrap(game.clubs.indices.filter { $0 != user }
            .max { market.capRoom(for: game.clubs[$0]) == market.capRoom(for: game.clubs[$1]) ? $0 > $1
                : market.capRoom(for: game.clubs[$0]) < market.capRoom(for: game.clubs[$1]) })
        let kicker = try XCTUnwrap(game.clubs[club].depth(at: .k).first)
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == kicker.id })
        game.clubs[club].players[index].weeksOut = 2
        try game.placeOnIR(kicker.id, for: club)
        let backup = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr && $0.weeksOut == 0 })
        game.market?.freeAgents.removeAll { $0.id == backup.id }
        game.clubs[club].players.append(backup)
        game.market?.contracts[backup.id] = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        game.completeIRWaitingPeriod(for: club)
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

    func testIRUsesPlayedClubGamesAndPersistsReturnLimits() throws {
        var game = Career(seed: 448)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let injured = game.clubs[club].players[0].id
        game.clubs[club].players[0].weeksOut = 3
        try game.placeOnIR(injured)
        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        let opponent = (club + 1) % game.clubs.count
        game.schedule = [1, 2, 4, 5].map { week in
            Fixture(id: week, week: week, home: club, away: opponent,
                    homeScore: week <= 4 ? 10 : nil, awayScore: week <= 4 ? 7 : nil)
        }
        game.week = 5
        XCTAssertEqual(game.injuredReserveEligibility(for: injured, club: club), .gamesRemaining(1))
        let pending = game
        XCTAssertThrowsError(try game.activateReserve(injured))
        XCTAssertEqual(game, pending)
        game.schedule[3].homeScore = 10
        game.schedule[3].awayScore = 7
        game.week = 6
        game.market?.reserves?.injuredReserveSeason?.clubDesignations[club] = 7
        game.market?.reserves?.injuredReserveSeason?.playerDesignations[injured] = 1
        let saved = try PropertyListEncoder().encode(game)
        game = try PropertyListDecoder().decode(Career.self, from: saved)
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 1)
        try game.activateReserve(injured)
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 0)

        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == injured })
        game.clubs[club].players[index].weeksOut = 5
        try game.placeOnIR(injured)
        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        for week in 6...9 {
            game.schedule.append(Fixture(id: week, week: week, home: club, away: opponent, homeScore: 10, awayScore: 7))
        }
        game.week = 10
        XCTAssertEqual(game.injuredReserveEligibility(for: injured, club: club), .playerLimit)
        game.market?.reserves?.injuredReserveSeason?.playerDesignations[injured] = 1
        XCTAssertEqual(game.injuredReserveEligibility(for: injured, club: club), .clubLimit)
        XCTAssertThrowsError(try game.activateReserve(injured))
    }

    func testPlayoffByeCountsAndAddsTwoReturnDesignations() throws {
        var game = Career(seed: 448)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let injured = game.clubs[club].players[0].id
        game.clubs[club].players[0].weeksOut = 3
        game.week = 16
        try game.placeOnIR(injured)
        game.market?.reserves?.injured[club]?[0].weeksOut = 0
        game.market?.reserves?.injuredReserveSeason?.clubDesignations[club] = 8
        let opponent = (club + 1) % game.clubs.count
        game.schedule = (16...18).map {
            Fixture(id: $0, week: $0, home: club, away: opponent, homeScore: 10, awayScore: 7)
        }
        game.week = 18
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 0)
        game.schedule.append(Fixture(id: 20, week: 20, home: club, away: opponent))
        game.week = 20
        XCTAssertEqual(game.injuredReserveEligibility(for: injured, club: club), .eligible)
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 2)
        try game.activateReserve(injured)
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 1)
    }

    func testCutdownDesignationsUseTwoOfTheEightReturns() throws {
        var game = Career(seed: 448)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        let players = game.clubs[club].players.prefix(4).map(\.id)
        for index in 0..<4 { game.clubs[club].players[index].weeksOut = 5 }
        game.market?.phase = .camp
        game.campGamesPlayed = 2
        XCTAssertThrowsError(try game.placeOnIR(players[0], designatingReturn: true))
        try game.placeOnIR(players[0])
        game.campGamesPlayed = 3
        for id in players[1...2] { try game.placeOnIR(id, designatingReturn: true) }
        XCTAssertThrowsError(try game.placeOnIR(players[3], designatingReturn: true))
        XCTAssertEqual(game.cutdownInjuryDesignationsRemaining(for: club), 0)
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 6)

        game.market?.phase = .season
        game.completeIRWaitingPeriod(for: club)
        for index in 0..<3 { game.market?.reserves?.injured[club]?[index].weeksOut = 0 }
        XCTAssertEqual(game.injuredReserveEligibility(for: players[0], club: club), .seasonEnding)
        XCTAssertThrowsError(try game.activateReserve(players[0]))
        for id in players[1...2] { try game.activateReserve(id) }
        XCTAssertEqual(game.injuredReserveReturnsRemaining(for: club), 6)
    }

    func testRivalPlacesALongInjuryEvenWhenTheStartersAreHealthy() throws {
        var game = Career(seed: 919)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        let ledger = try XCTUnwrap(game.market)
        let rival = try XCTUnwrap(game.clubs.filter { $0.id != user }.max { ledger.capRoom(for: $0) < ledger.capRoom(for: $1) })
        let player = try XCTUnwrap(rival.depth(at: .wr).last)
        let index = try XCTUnwrap(game.clubs[rival.id].players.firstIndex { $0.id == player.id })
        game.clubs[rival.id].players[index].weeksOut = 6
        let capRoom = ledger.capRoom(for: rival)
        XCTAssertGreaterThanOrEqual(capRoom, 750)
        XCTAssertTrue(try game.prepareRivalRosters())
        XCTAssertTrue(game.market?.reserves?.injured[rival.id]?.contains { $0.id == player.id } == true)
        XCTAssertFalse(game.clubs[rival.id].players.contains { $0.id == player.id })
        XCTAssertEqual(game.market?.capRoom(for: game.clubs[rival.id]), capRoom)
    }

    func testRivalRefillsTheRosterSpotAnInjuredReserveMoveOpened() throws {
        var game = Career(seed: 919)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        let ledger = try XCTUnwrap(game.market)
        // A full, funded rival whose starting jobs are all healthy, so only the new depth search can act for it.
        let rival = try XCTUnwrap(game.clubs.filter { club in
            club.id != user && club.players.count == 53 && ledger.capRoom(for: club) >= 4 * LeagueMarket.minimumSalary
                && Position.allCases.allSatisfy { position in
                    let healthy = club.players.filter { $0.position == position && $0.weeksOut == 0 }.count
                    return healthy >= position.startingJobs(in: club.plan)
                }
        }.max { ledger.capRoom(for: $0) < ledger.capRoom(for: $1) })
        // A new league's pool is thin everywhere, so stock one position well clear of the floor depth bids keep.
        let position = Position.wr
        let model = try XCTUnwrap(ledger.freeAgents.first { $0.position == position && $0.weeksOut == 0 })
        let firstID = (game.clubs.flatMap(\.players) + ledger.freeAgents).map(\.id).max()! + 1
        for offset in 0..<(Career.streetDepthKept + 4) {
            var extra = model
            extra.id = firstID + offset
            game.market?.freeAgents.append(extra)
        }
        let untouched = game
        let player = try XCTUnwrap(rival.depth(at: position).last)
        let index = try XCTUnwrap(game.clubs[rival.id].players.firstIndex { $0.id == player.id })
        game.clubs[rival.id].players[index].weeksOut = 6
        XCTAssertTrue(try game.prepareRivalRosters())
        XCTAssertEqual(game.clubs[rival.id].players.count, 52)
        // The club stays in the market while the spot is open, not only in the week of the move.
        XCTAssertTrue(try game.prepareRivalRosters())

        let market = try XCTUnwrap(game.market)
        let plan = try game.rivalMarketPlan(in: market, priority: market.freeAgents, user: user, limit: 53)
        let search = try XCTUnwrap(plan.searches.first { $0.club == rival.id })
        let group = game.clubs[rival.id].players.filter { $0.position == search.position && $0.weeksOut == 0 }
        XCTAssertLessThan(group.count, search.position.rosterSize)
        let offer = try XCTUnwrap(search.candidates.first)
        XCTAssertEqual(market.freeAgents.first { $0.id == offer.playerID }?.position, search.position)
        XCTAssertEqual(offer.deal.years, 1)

        // With only a handful of healthy free agents left at the position, the club leaves them for a lost starter.
        var thin = game
        var kept = 0
        thin.market?.freeAgents.removeAll { player in
            guard player.position == search.position, player.weeksOut == 0 else { return false }
            kept += 1
            return kept > Career.streetDepthKept
        }
        let thinMarket = try XCTUnwrap(thin.market)
        let thinPlan = try thin.rivalMarketPlan(in: thinMarket, priority: thinMarket.freeAgents, user: user, limit: 53)
        XCTAssertFalse(thinPlan.searches.contains { $0.club == rival.id && $0.position == search.position })

        // The depth search draws from its own stream: the shared one ends where it would have without the injury.
        var control = untouched
        let controlMarket = try XCTUnwrap(control.market)
        let controlPlan = try control.rivalMarketPlan(in: controlMarket, priority: controlMarket.freeAgents, user: user, limit: 53)
        XCTAssertFalse(controlPlan.searches.contains { $0.club == rival.id })
        XCTAssertEqual(game.random, control.random)
    }

    func testRivalFundsASecondVacancyOnlyWhenBothSpotsCanBeFilled() throws {
        var game = Career(seed: 919)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        let rival = try XCTUnwrap(game.clubs.indices.first { $0 != user })
        let injured = try XCTUnwrap(game.clubs[rival].depth(at: .wr).last)
        let released = try XCTUnwrap(game.clubs[rival].depth(at: .cb).last)
        try game.release(released.id, from: rival)
        let index = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.id == injured.id })
        game.clubs[rival].players[index].weeksOut = 6
        XCTAssertEqual(game.clubs[rival].players.count, 52)
        let originalGM = game.clubs[user]
        let ledger = try XCTUnwrap(game.market)
        let room = ledger.capRoom(for: game.clubs[rival])
        let minimum = LeagueMarket.minimumSalary
        let priorDebt = ledger.dead[rival]?.first ?? 0

        for (available, expectedPlacement) in [(minimum, false), (2 * minimum, true)] {
            var scenario = game
            var budget = ledger
            var charges = budget.dead[rival] ?? []
            if charges.isEmpty { charges = [0] }
            charges[0] = priorDebt + room - available
            budget.dead[rival] = charges
            scenario.market = budget
            _ = try scenario.prepareRivalRosters()
            let placed = scenario.market?.reserves?.injured[rival]?.contains { $0.id == injured.id } == true
            XCTAssertEqual(placed, expectedPlacement)
            XCTAssertEqual(scenario.clubs[user], originalGM)
            XCTAssertEqual(scenario.market?.capRoom(for: scenario.clubs[rival]), available)
        }
    }

    func testRivalSearchesForAnInjuryReplacementWithoutAHumanBid() throws {
        var game = Career(seed: 919)
        let user = game.openings[0]
        try game.acceptJob(user)
        let rival = (user + 1) % 32
        let starter = try XCTUnwrap(game.clubs[rival].depth(at: .k).first)
        let i = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.id == starter.id })
        game.clubs[rival].players[i].weeksOut = 4
        let before = Set(game.clubs[rival].players.map(\.id))
        try game.advanceWeek()
        XCTAssertTrue(game.market?.reserves?.injured[rival]?.contains { $0.id == starter.id } == true)
        // The kicker he signed can still be hurt in that week's game. What matters is that someone new kicks.
        XCTAssertTrue(game.clubs[rival].depth(at: .k).contains { !before.contains($0.id) })
        XCTAssertLessThanOrEqual(game.market!.committed(game.clubs[rival]), game.market!.cap)
    }
}

extension Career {
    mutating func completeIRWaitingPeriod(for club: Int) {
        for index in schedule.indices.filter({ schedule[$0].includes(club) }).prefix(4) where !schedule[index].played {
            schedule[index].homeScore = 10
            schedule[index].awayScore = 7
        }
    }
}
