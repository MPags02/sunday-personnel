import XCTest
@testable import PersonnelCore

final class RosterMembershipTests: XCTestCase {
    func testSinglePersonnelLookupMatchesTheIndexAcrossRostersAndMarketFiles() throws {
        var game = Career(seed: 4812)
        let club = game.clubs[0].id
        let other = game.clubs[1].id
        let roster = game.clubs[0].players
        let agent = try XCTUnwrap(game.market?.freeAgents.first)
        let deal = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let injured = roster[0], practice = roster[1], waived = roster[2], duplicate = roster[3]
        var updatedInjury = injured
        updatedInjury.weeksOut = 6
        var updatedPractice = practice
        updatedPractice.name = "Filed practice player"
        var waiver = waived
        waiver.name = "Filed waiver player"
        var laterClubCopy = duplicate
        laterClubCopy.name = "Later club copy"
        game.clubs[other].players.append(laterClubCopy)
        let claim = WaiverPlayer(athlete: waiver, formerClub: club, contract: deal, claims: [])
        game.market?.reserves = .init(practice: [club: [updatedPractice]], injured: [club: [updatedInjury]],
                                      waivers: [claim])

        func assertMatch(_ id: Int, in career: Career, file: StaticString = #filePath, line: UInt = #line) {
            let result = career.currentPersonnel(for: id)
            let expected = career.currentPersonnel()[id]
            let subset = career.currentPersonnel(for: Set([id, -1]))
            XCTAssertEqual(Set(subset.keys), expected == nil ? [] : Set([id]), file: file, line: line)
            XCTAssertEqual(subset[id]?.player, expected?.player, file: file, line: line)
            XCTAssertEqual(subset[id]?.club, expected?.club, file: file, line: line)
            XCTAssertEqual(result?.player, expected?.player, file: file, line: line)
            XCTAssertEqual(result?.club, expected?.club, file: file, line: line)
            let expectedName = expected?.player.name ?? career.historyArchive.name(for: id) ?? "Player #\(id)"
            XCTAssertEqual(career.filmNameLookup()(id), expectedName, file: file, line: line)
        }
        for player in [injured, practice, waived, duplicate, roster[4], agent] {
            assertMatch(player.id, in: game)
        }
        assertMatch(-1, in: game)

        // The market index gives a free-agent entry precedence over an earlier waiver or roster copy.
        var released = waiver
        released.name = "Released from waivers"
        game.market?.freeAgents.append(released)
        assertMatch(waived.id, in: game)

        game.market = nil
        assertMatch(injured.id, in: game)
        assertMatch(duplicate.id, in: game)
        assertMatch(agent.id, in: game)
    }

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

    func testOlderSignedPracticeReceiptsRequireTheRightPlayerClubAndCompetitiveSeason() throws {
        var game = Career(seed: 4812)
        let club = game.openings[0], other = (club + 1) % game.clubs.count
        try game.acceptJob(club)
        let pool = try XCTUnwrap(game.market?.freeAgents)
        let signed = pool[0], released = pool[1]
        let team = game.clubs[club].name
        func receipt(_ person: Athlete, clubID: Int? = nil, phase: LeaguePhase = .season, week: Int = 4,
                     text: String? = nil) -> LeagueTransaction {
            .init(phase: phase, week: week, summary: text ?? "\(person.name) joined the \(team) practice squad.",
                  clubIDs: [clubID ?? club], playerIDs: [person.id])
        }
        var untagged = receipt(pool[2])
        untagged.playerIDs = nil
        let wrongID = receipt(pool[3], text: "\(pool[4].name) joined the \(team) practice squad.")
        game.market?.transactionSeasons = [
            game.year: [
                receipt(signed),
                receipt(released, text: "\(team) released \(released.name) from its practice squad."),
                untagged, wrongID, receipt(pool[5], clubID: other), receipt(pool[6], week: 23),
                receipt(pool[7], phase: .camp), receipt(pool[8], phase: .freeAgency),
                receipt(pool[9], text: "\(team) withdrew its offer to sign \(pool[9].name) to its practice squad."),
                receipt(pool[10], text: "\(pool[10].name) visited the \(team) practice squad."),
                receipt(pool[11], text: "\(team) signed \(pool[11].name) to a future contract.")
            ],
            game.year + 1: [receipt(pool[12])]
        ]
        game.market?.phase = .freeAgency
        game.market?.signedPracticeClubs = nil
        game.market?.lastRosterSeason = .init(year: game.year, complete: true, playersByClub: [:])
        game.prepareManagement()
        let reopened = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        for player in [signed, released] {
            XCTAssertTrue(reopened.wasOnRosterLastSeason(player.id, club: club))
            XCTAssertFalse(reopened.wasOnRosterLastSeason(player.id, club: other))
        }
        for player in pool[2...12] {
            XCTAssertFalse(reopened.wasOnRosterLastSeason(player.id, club: club))
            XCTAssertFalse(reopened.wasOnRosterLastSeason(player.id, club: other))
        }
        game.year += 1
        XCTAssertFalse(game.wasOnRosterLastSeason(signed.id, club: club))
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
        let previousSeason = game.year - 1
        game.playerHistory?[injured.id] = [.init(year: previousSeason, club: away, line: PlayerLine())]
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
