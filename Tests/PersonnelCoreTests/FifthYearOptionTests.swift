import XCTest
@testable import PersonnelCore

final class FifthYearOptionTests: XCTestCase {
    private func seasons(_ played: [Int], _ available: [Int], bowls: Set<Int> = []) -> [RookieOptionSeason] {
        zip(played, available).enumerated().map { index, counts in
            RookieOptionSeason(year: 2026 + index, snaps: counts.0, clubPlays: counts.1, proBowl: bowls.contains(index))
        }
    }

    private func qualifyingCareer() throws -> (Career, Int, Athlete) {
        var career = Career(seed: 918)
        let club = try XCTUnwrap(career.openings.first)
        try career.acceptJob(club)
        let player = try XCTUnwrap(career.clubs[club].depth(at: .rb).first)
        let drafted = career.year - 2
        var college = try XCTUnwrap(career.draft?.board.first)
        college.athlete = player
        college.teamID = club
        college.draftSlot = 18
        college.collegeClassYear = drafted
        career.draftArchive = [player.id: college]
        let salary = RookieScale.annual(slot: 18)
        var deal = try Deal(annual: salary, years: 1, guaranteed: 0, shape: .even)
        deal.fifthYearDraftClass = drafted
        career.market?.contracts[player.id] = deal
        career.market?.phase = .retention
        career.rookieOptionSnaps = [player.id: Dictionary(uniqueKeysWithValues: (drafted...drafted + 2).map {
            ($0, RookieOptionSnaps(snaps: 75, clubPlays: 100))
        })]
        career.honorRolls = (drafted...drafted + 2).map { season in
            let proBowl = season == drafted ? [HonorSelection(player: player.id, name: player.name, slot: .rb, club: club, score: 1)] : []
            return SeasonHonorRoll(year: season, firstTeam: [], secondTeam: [], proBowl: proBowl, firstTeamBar: [:])
        }
        return (career, club, player)
    }

    func testPlayingTimeQualifiesAtTheExactThresholdsAndHonorsTakePriority() {
        XCTAssertEqual(FifthYearTier(seasons: seasons([75, 75, 0], [100, 100, 100])), .playingTime)
        XCTAssertEqual(FifthYearTier(seasons: seasons([150, 0, 0], [150, 25, 25])), .playingTime)
        XCTAssertEqual(FifthYearTier(seasons: seasons([50, 50, 50], [100, 100, 100])), .playingTime)
        XCTAssertEqual(FifthYearTier(seasons: seasons([74, 74, 0], [100, 100, 100])), .basic)
        XCTAssertEqual(FifthYearTier(seasons: seasons([50, 50, 0], [100, 100, 0])), .basic)
        XCTAssertEqual(FifthYearTier(seasons: seasons([100, 100, 100], [100, 100, 100], bowls: [0])), .oneProBowl)
        XCTAssertEqual(FifthYearTier(seasons: seasons([0, 0, 0], [100, 100, 100], bowls: [0, 2])), .multipleProBowls)
    }

    func testExercisingAddsTheFixedOptionAndFullyGuaranteesBothYears() throws {
        var (career, club, player) = try qualifyingCareer()
        XCTAssertTrue(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 1)
        let quote = try XCTUnwrap(career.fifthYearOptions.first)
        XCTAssertEqual(quote.tier, .oneProBowl)
        XCTAssertEqual(quote.draftSlot, 18)
        XCTAssertEqual(quote.optionYear, career.year + 2)
        XCTAssertEqual(quote.salary, FifthYearTier.oneProBowl.price(at: .rb))
        XCTAssertTrue(quote.canExercise)
        let before = try XCTUnwrap(career.market)
        try career.decideFifthYearOption(for: player.id, exercise: true)
        let after = try XCTUnwrap(career.market)
        let contract = try XCTUnwrap(after.contracts[player.id])
        XCTAssertEqual(contract.salaries, [quote.fourthYearSalary, quote.salary])
        XCTAssertEqual(contract.releaseCharges, contract.salaries)
        XCTAssertEqual(after.committed(career.clubs[club]), before.committed(career.clubs[club]))
        XCTAssertEqual(after.committed(career.clubs[club], year: 1) - before.committed(career.clubs[club], year: 1), quote.salary)
        XCTAssertEqual(career.fifthYearDecision(for: player.id)?.outcome, .exercised)
        XCTAssertTrue(career.fifthYearOptions.isEmpty)
        XCTAssertFalse(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 0)
        XCTAssertThrowsError(try career.decideFifthYearOption(for: player.id, exercise: true))
        let restored = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(career))
        XCTAssertEqual(restored.fifthYearDecision(for: player.id), career.fifthYearDecision(for: player.id))
        XCTAssertEqual(restored.market?.contracts[player.id], contract)
    }

    func testLegacyRookieCanDeclineAndMissingSnapsStayUncharted() throws {
        var (career, _, player) = try qualifyingCareer()
        let earlierSalary = RookieScale.previousAnnual(slot: 18)
        career.market?.contracts[player.id] = try Deal(annual: earlierSalary, years: 1, guaranteed: 0, shape: .even)
        career.rookieOptionSnaps = nil
        career.honorRolls = nil
        XCTAssertNil(career.fifthYearDecision(for: player.id))
        XCTAssertTrue(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 1)
        let quote = try XCTUnwrap(career.fifthYearOptions.first)
        XCTAssertEqual(quote.tier, .basic)
        XCTAssertTrue(quote.seasons.allSatisfy { $0.snaps == nil && $0.clubPlays == nil })
        let original = career.market?.contracts[player.id]
        try career.decideFifthYearOption(for: player.id, exercise: false)
        XCTAssertEqual(career.market?.contracts[player.id], original)
        XCTAssertEqual(career.fifthYearDecision(for: player.id)?.outcome, .declined)
        XCTAssertFalse(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 0)
    }

    func testLegacyOptionsShareClubSnapsWhileKeepingTheUnitsAndHonorsSeparate() throws {
        var (career, club, back) = try qualifyingCareer()
        let receiver = try XCTUnwrap(career.clubs[club].depth(at: .wr).first)
        let corner = try XCTUnwrap(career.clubs[club].depth(at: .cb).first)
        let file = try XCTUnwrap(career.draftArchive?[back.id])
        let drafted = try XCTUnwrap(file.collegeClassYear)
        for (offset, player) in [receiver, corner].enumerated() {
            let slot = 19 + offset
            var prospect = file
            prospect.athlete = player
            prospect.draftSlot = slot
            career.draftArchive?[player.id] = prospect
            var deal = try Deal(annual: RookieScale.annual(slot: slot), years: 1, guaranteed: 0, shape: .even)
            deal.fifthYearDraftClass = drafted
            career.market?.contracts[player.id] = deal
        }
        career.rookieOptionSnaps = [back.id: [drafted + 2: RookieOptionSnaps(snaps: 21, clubPlays: 30)]]
        career.honorRolls?.removeAll { $0.year == drafted + 1 }

        func snaps(_ count: Int, special: Int = 0) -> PlayerLine {
            var line = PlayerLine()
            line.snaps = count
            line.specialSnaps = special
            return line
        }
        let rival = (club + 1) % career.clubs.count
        career.playerHistory = [
            back.id: [PlayerSeason(year: drafted, club: club, line: snaps(85, special: 10), position: .rb),
                      PlayerSeason(year: drafted + 1, club: club, line: snaps(75), position: .rb, splits: [club: snaps(75)])],
            receiver.id: [PlayerSeason(year: drafted, club: club, line: snaps(75), position: .wr)],
            corner.id: [PlayerSeason(year: drafted, club: club, line: snaps(45, special: 5), position: .cb)],
            90_001: [PlayerSeason(year: drafted, club: club, line: snaps(400), position: .k)]
        ]
        career.historyArchive.filed[90_002] = try XCTUnwrap(FiledPlayerSeasons([
            PlayerSeason(year: drafted, club: club, line: snaps(1_150), position: .ot,
                         splits: [club: snaps(950), rival: snaps(200)])
        ]))
        career.historyArchive.filed[90_003] = try XCTUnwrap(FiledPlayerSeasons([
            PlayerSeason(year: drafted, club: club, line: snaps(510), position: .lb)
        ]))
        let options = career.fifthYearOptions
        XCTAssertEqual(options.map(\.id), [back.id, receiver.id, corner.id])
        let years = Dictionary(uniqueKeysWithValues: options.map { ($0.id, $0.seasons) })
        XCTAssertEqual(years[back.id]?.first?.snaps, 75)
        XCTAssertEqual(years[receiver.id]?.first?.snaps, 75)
        XCTAssertEqual(years[back.id]?.first?.clubPlays, 100)
        XCTAssertEqual(years[receiver.id]?.first?.clubPlays, 100)
        XCTAssertEqual(years[corner.id]?.first?.clubPlays, 50)
        XCTAssertEqual(years[corner.id]?.first?.snaps, 40)
        XCTAssertEqual(years[back.id]?.first?.proBowl, true)
        XCTAssertEqual(years[receiver.id]?.first?.proBowl, false)
        XCTAssertNil(years[back.id]?[1].clubPlays)
        XCTAssertNil(years[back.id]?[1].proBowl)
        XCTAssertEqual(years[back.id]?[2].clubPlays, 30)
        XCTAssertEqual(years[back.id]?[2].snaps, 21)
    }

    func testFutureCapShortfallLeavesTheOptionOpenUntilTheOffseasonEnds() throws {
        var (career, club, player) = try qualifyingCareer()
        career.market?.dead[club] = [0, LeagueMarket.standardCap]
        XCTAssertTrue(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 1)
        XCTAssertFalse(try XCTUnwrap(career.fifthYearOptions.first).canExercise)
        let before = career.market?.contracts[player.id]
        XCTAssertThrowsError(try career.decideFifthYearOption(for: player.id, exercise: true)) {
            XCTAssertEqual($0 as? DealError, .overCap)
        }
        XCTAssertNil(career.fifthYearDecision(for: player.id))
        career.expireFifthYearOptions()
        XCTAssertEqual(career.fifthYearDecision(for: player.id)?.outcome, .expired)
        XCTAssertFalse(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 0)
        XCTAssertEqual(career.market?.contracts[player.id], before)
    }

    func testInactiveGamesCountTowardThePlayingTimeDenominator() throws {
        var (career, club, player) = try qualifyingCareer()
        let opponent = (club + 1) % career.clubs.count
        career.rookieOptionSnaps = nil
        career.rookieOptionTrackingYear = career.year
        var game = GameRecord(homeID: club, awayID: opponent)
        for offset in 0..<3 {
            var play = PlayEvent(id: offset, quarter: 1, seconds: 800 - offset, offenseID: club, down: 1,
                                 toGo: 10, spot: 30, kind: offset == 2 ? .punt : .run, yards: 1)
            play.offensiveUnit = [offset == 0 ? player.id : 8_001] + Array(8_002...8_011)
            play.defensiveUnit = Array(9_001...9_011)
            game.append(play)
        }
        career.recordRookieOptionSnaps(game, tracking: [player.id])
        XCTAssertEqual(career.rookieOptionSnaps?[player.id]?[career.year], RookieOptionSnaps(snaps: 1, clubPlays: 2))
        career.clubs[club].players.removeAll { $0.id == player.id }
        career.market?.reserves = ReserveLists()
        career.market?.reserves?.injured[club] = [player]
        XCTAssertTrue(career.hasFifthYearOptions)
        XCTAssertEqual(career.fifthYearOptionCount, 1)
        XCTAssertEqual(career.fifthYearOptions.map(\.id), [player.id])
        var next = GameRecord(homeID: club, awayID: opponent)
        next.append(game.events[1])
        career.recordRookieOptionSnaps(next, tracking: [player.id])
        XCTAssertEqual(career.rookieOptionSnaps?[player.id]?[career.year], RookieOptionSnaps(snaps: 1, clubPlays: 3))
    }

    func testWeeklyTrackingUsesTheSameEligibilityWithSmallAndLargeArchives() throws {
        var (career, _, player) = try qualifyingCareer()
        var archive = try XCTUnwrap(career.draftArchive)
        let drafted = try XCTUnwrap(archive[player.id])
        var contracts = try XCTUnwrap(career.market?.contracts)
        let deal = try XCTUnwrap(contracts[player.id])

        func prospect(_ id: Int, slot: Int = 18, classYear: Int?) -> Prospect {
            var file = drafted
            file.athlete.id = id
            file.draftSlot = slot
            file.collegeClassYear = classYear
            return file
        }

        var legacy = prospect(100_000, slot: 32, classYear: nil)
        legacy.selectionProjection = DraftRoleProjection(year: career.year, low: 70, high: 80, role: "Runner")
        archive[legacy.id] = legacy
        var expired = deal
        expired.salaries = []
        contracts[legacy.id] = expired

        let secondRound = prospect(100_001, slot: 33, classYear: career.year)
        let veteran = prospect(100_002, classYear: career.year - 3)
        let unsigned = prospect(100_003, slot: 1, classYear: career.year - 1)
        for file in [secondRound, veteran, unsigned] {
            archive[file.id] = file
        }
        contracts[secondRound.id] = deal
        contracts[veteran.id] = deal
        contracts[unsigned.id] = nil
        career.market?.contracts = contracts
        career.draftArchive = archive

        let expected: Set<Int> = [player.id, legacy.id]
        XCTAssertLessThan(archive.count, contracts.count)
        XCTAssertEqual(career.rookieOptionPlayersToTrack(), expected)

        for id in 110_000..<(110_000 + contracts.count) {
            archive[id] = prospect(id, classYear: career.year - 4)
        }
        career.draftArchive = archive
        XCTAssertGreaterThan(archive.count, contracts.count)
        XCTAssertEqual(career.rookieOptionPlayersToTrack(), expected)
    }
}
