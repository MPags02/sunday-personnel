import XCTest
@testable import PersonnelCore

final class RosterMembershipTests: XCTestCase {
    func testTradeCutAndInjuredReservesPreserveMembershipWithoutAnySnaps() throws {
        var game = Career(seed: 4812)
        let seller = game.openings[0], buyer = (seller + 1) % game.clubs.count
        try game.acceptJob(seller)
        let a = try XCTUnwrap(game.clubs[seller].depth(at: .lb).last)
        let b = try XCTUnwrap(game.clubs[buyer].depth(at: .lb).last)
        let hurt = try XCTUnwrap(game.clubs[seller].players.firstIndex { $0.position == .ot })
        let hurtID = game.clubs[seller].players[hurt].id
        game.clubs[seller].players[hurt].weeksOut = 8
        try game.placeOnIR(hurtID)
        let practice = try XCTUnwrap(game.market?.freeAgents.first { game.considersPracticeJob($0, club: seller) })
        try game.signPracticePlayer(practice.id)
        let reserve = try XCTUnwrap(game.clubs[seller].depth(at: .qb).last)
        game.market?.contracts[a.id] = try Deal(annual: 18_000, years: 2, guaranteed: 24_000, shape: .even)
        game.market?.contracts[b.id] = try Deal(annual: 3_600, years: 1, guaranteed: 0, shape: .even)
        game.week = 7
        let offer = TradeProposal(id: 414, buyer: buyer, seller: seller, offered: .init(players: [b.id]),
                                  wanted: .init(players: [a.id]), year: game.year, week: game.week)
        game.tradeInbox = [offer]
        try game.submitTrade(offer)
        try game.release(a.id, from: buyer)
        XCTAssertNil(game.statistics[a.id])
        XCTAssertFalse(game.wasOnRosterLastSeason(a.id, club: seller))
        game.fileCompetitiveRosters()
        game.market?.phase = .review
        game.week = 23
        game = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        for player in [a.id, b.id] {
            XCTAssertTrue(game.wasOnRosterLastSeason(player, club: seller))
            XCTAssertTrue(game.wasOnRosterLastSeason(player, club: buyer))
        }
        XCTAssertTrue(game.wasOnRosterLastSeason(hurtID, club: seller))
        XCTAssertTrue(game.wasOnRosterLastSeason(reserve.id, club: seller))
        XCTAssertTrue(game.wasOnRosterLastSeason(practice.id, club: seller))
        XCTAssertFalse(game.wasOnRosterLastSeason(hurtID, club: buyer))

        try game.openRetention()
        XCTAssertTrue(game.wasOnRosterLastSeason(a.id, club: buyer))
        XCTAssertTrue(game.wasOnRosterLastSeason(practice.id, club: seller))
        // The new season's current holder is independent of the completed season's club.
        game.market?.phase = .freeAgency
        game.clubs[buyer].players.append(practice)
        XCTAssertFalse(game.wasOnRosterLastSeason(practice.id, club: buyer))
        game.year += 1
        game.market?.phase = .season
        XCTAssertTrue(game.wasOnRosterLastSeason(a.id, club: buyer))
        XCTAssertFalse(game.wasOnRosterLastSeason(practice.id, club: buyer))
        game.fileCompetitiveRosters()
        game.market?.phase = .review
        XCTAssertFalse(game.wasOnRosterLastSeason(a.id, club: buyer))
        XCTAssertTrue(game.wasOnRosterLastSeason(practice.id, club: buyer))
    }

    func testSignedPracticeStintCountsBeforeFirstPracticeOnlyForTheActualEmployer() throws {
        var game = Career(seed: 4812)
        let club = game.openings[0], other = (club + 1) % 32
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.market?.freeAgents.first { game.considersPracticeJob($0, club: club) })
        try game.signPracticePlayer(player.id)
        XCTAssertFalse(game.wasOnRosterLastSeason(player.id, club: club))
        try game.releasePracticePlayer(player.id)
        XCTAssertNil(game.statistics[player.id])
        XCTAssertNil(game.market?.trainingThisSeason)
        game.fileCompetitiveRosters()
        game.week = 23
        game.market?.phase = .review
        let copy = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertTrue(copy.wasOnRosterLastSeason(player.id, club: club))
        XCTAssertFalse(copy.wasOnRosterLastSeason(player.id, club: other))
    }

    func testActiveOnlyArchiveRecoversOnlyDatedAttendanceForItsOwnClub() throws {
        var game = Career(seed: 101)
        let club = game.openings[0], other = (club + 1) % 32
        let player = try XCTUnwrap(game.market?.freeAgents.first)
        game.market?.phase = .freeAgency
        game.market?.lastRosterSeason = .init(year: game.year, complete: true, playersByClub: [:])
        var prior = TrainingAttendance(year: game.year)
        prior.healthyWeeksByClub = [club: [player.id: 2]]
        game.market?.lastTrainingSeason = prior
        XCTAssertTrue(game.wasOnRosterLastSeason(player.id, club: club))
        XCTAssertFalse(game.wasOnRosterLastSeason(player.id, club: other))
        game.year += 1
        XCTAssertFalse(game.wasOnRosterLastSeason(player.id, club: club))
    }

    func testPartialOldSaveUsesDatedClubFilmAndNeverUnverifiedRightsOrTags() throws {
        var game = Career(seed: 731)
        let home = game.openings[0], away = (home + 1) % game.clubs.count
        try game.acceptJob(home)
        let veteran = game.clubs[home].players[0], injured = game.clubs[home].players[1]
        var line = PlayerLine()
        line.snaps = 3
        game.market?.recordedFromOpening = nil
        game.playerHistory = [veteran.id: [.init(year: game.year - 1, club: home, line: line,
                                                 splits: [home: line, away: line])]]
        XCTAssertTrue(game.wasOnRosterLastSeason(veteran.id, club: away))
        XCTAssertFalse(game.wasOnRosterLastSeason(veteran.id, club: (away + 1) % 32))
        game.market?.tagged = [away]
        game.market?.taggedPlayers = [away: injured.id]
        game.market?.rights[injured.id] = away
        let practice = try XCTUnwrap(game.market?.freeAgents.first)
        game.market?.freeAgents.removeAll { $0.id == practice.id }
        game.market?.reserves = ReserveLists(practice: [away: [practice]])
        XCTAssertFalse(game.wasOnRosterLastSeason(practice.id, club: away))
        game.playerHistory?[injured.id] = [.init(year: game.year - 1, club: away, line: PlayerLine())]
        XCTAssertFalse(game.wasOnRosterLastSeason(injured.id, club: away))
        XCTAssertFalse(game.wasOnRosterLastSeason(injured.id, club: -1))
        game.market?.phase = .review
        game.week = 23
        game.teamStatistics = [away: [veteran.id: line]]
        XCTAssertTrue(game.wasOnRosterLastSeason(injured.id, club: home))
        try game.openRetention()
        XCTAssertTrue(game.wasOnRosterLastSeason(veteran.id, club: away))
        XCTAssertTrue(game.wasOnRosterLastSeason(injured.id, club: home))
        XCTAssertFalse(game.wasOnRosterLastSeason(injured.id, club: away))
        XCTAssertTrue(game.wasOnRosterLastSeason(practice.id, club: away))
        XCTAssertFalse(game.wasOnRosterLastSeason(practice.id, club: home))
    }
}
