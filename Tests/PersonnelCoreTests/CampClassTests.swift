import XCTest
@testable import PersonnelCore

/// Rival clubs bring about ninety players to camp. The GM fills his own.
final class CampClassTests: XCTestCase {
    private func camp(seed: UInt64 = 387) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        game.market?.phase = .camp
        game.week = 23
        game.history = [SeasonFinish(year: game.year, champion: 1, runnerUp: 2, standings: Standings.table(game.schedule))]
        return (game, club)
    }

    func testTheCampClassJoinsTheUndraftedRookiesOnceAndRepeatsForASeed() throws {
        var (game, _) = try camp()
        let drafted = try XCTUnwrap(game.draft).board.count
        let free = try XCTUnwrap(game.market).freeAgents.count
        let size = CampClass.size(for: game.clubs)
        XCTAssertGreaterThan(size, 32 * 20, "Clubs at the regular-season size have many camp places to fill")
        let random = game.random
        game.openCampClass()
        XCTAssertTrue(game.random == random, "The class draws from its own stream")
        let board = try XCTUnwrap(game.draft).board
        XCTAssertEqual(board.count, drafted + size)
        XCTAssertEqual(game.market?.freeAgents.count, free + size)
        let rookies = board.filter { CampClass.isMember($0.id) }
        XCTAssertEqual(rookies.count, size)
        XCTAssertEqual(Set(board.map(\.id)).count, board.count)
        XCTAssertEqual(Set(rookies.compactMap(\.publicRank)).count, size, "Every rookie has his own public rank")
        XCTAssertGreaterThan(rookies.compactMap(\.publicRank).min() ?? 0, drafted, "The camp class ranks behind the draft class")
        for rookie in rookies {
            XCTAssertNotNil(rookie.athlete.ceiling)
            XCTAssertNil(rookie.teamID)
            XCTAssertTrue((21...24).contains(rookie.athlete.age))
        }
        XCTAssertEqual(Set(Position.allCases), Set(rookies.map(\.athlete.position)), "Every position has camp rookies")
        let draftable = board.filter { !CampClass.isMember($0.id) }.map { Double($0.athlete.grade) }
        let campGrades = rookies.map { Double($0.athlete.grade) }
        XCTAssertLessThan(campGrades.reduce(0, +) / Double(campGrades.count), draftable.reduce(0, +) / Double(draftable.count) - 3,
                          "Undrafted rookies are weaker than the draft class on average")
        XCTAssertEqual(game.campRookieIDs(in: try XCTUnwrap(game.market)).intersection(rookies.map(\.id)).count, size,
                       "Each one signs a first rookie contract")

        let once = game
        game.openCampClass()
        XCTAssertTrue(game == once, "A second call adds nobody")

        var (again, _) = try camp()
        again.openCampClass()
        XCTAssertEqual(again.draft?.board.map(\.athlete), once.draft?.board.map(\.athlete))
    }

    func testRivalsFillTheirCampsAndTheGMsClubIsLeftAlone() throws {
        var (game, user) = try camp()
        game.openCampClass()
        let mine = game.clubs[user].players
        let room = game.clubs.map { game.market!.capRoom(for: $0) }
        game.fillRivalCamps()
        XCTAssertEqual(game.clubs[user].players, mine, "The GM signs his own camp players")
        for club in game.clubs where club.id != user {
            XCTAssertEqual(club.players.count, CampClass.rivalCampSize)
            XCTAssertLessThanOrEqual(club.players.count, CampClass.campLimit)
            XCTAssertEqual(game.market!.capRoom(for: club), room[club.id], "Camp players below the top 53 cost no cap room")
            let counts = Dictionary(grouping: club.players, by: \.position).mapValues(\.count)
            for position in Position.allCases {
                XCTAssertGreaterThanOrEqual(counts[position, default: 0], position.rosterSize, "\(position.rawValue) is at least a full room")
            }
            for rookie in club.players where CampClass.isMember(rookie.id) {
                XCTAssertEqual(game.market?.contracts[rookie.id]?.guaranteed, 0)
            }
        }
        let signed = Set(game.clubs.flatMap { $0.players.map(\.id) })
        XCTAssertFalse(game.market!.freeAgents.contains { signed.contains($0.id) })
        XCTAssertFalse(game.market!.news.contains("\u{2014}"))
        XCTAssertTrue(game.market!.news.contains { $0.contains("undrafted rookies for training camp") })
        XCTAssertFalse(game.undraftedRookies.isEmpty)
        let list = game.undraftedRookies.filter { !$0.prospect.pinned }
        if let firstTaken = list.firstIndex(where: { !$0.available }) {
            XCTAssertFalse(list[firstTaken...].contains { $0.available }, "Rookies the GM can still sign lead his list")
        }

        let open = list.filter(\.available).map { game.staffGrade(of: $0.player, for: user) }
        XCTAssertEqual(open, open.sorted(by: >), "Available rookies run in the order the GM's staff reads them")

        let filled = game
        game.fillRivalCamps()
        XCTAssertTrue(game == filled, "Camps fill once a summer")
        let saved = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(game))
        XCTAssertTrue(saved == game)
    }

    func testOnlyTheLargestFiftyThreeContractsCountInCamp() throws {
        var (game, user) = try camp()
        let club = game.clubs[(user + 1) % 32]
        var market = try XCTUnwrap(game.market)
        XCTAssertEqual(market.committed(club), market.committed(club, everyContract: true), "A 53-man roster counts in full")
        game.openCampClass()
        game.fillRivalCamps()
        market = try XCTUnwrap(game.market)
        let full = game.clubs[club.id]
        XCTAssertEqual(market.committed(full, everyContract: true) - market.committed(full),
                       (full.players.count - 53) * RookieScale.undraftedAnnual)
        market.phase = .season
        XCTAssertEqual(market.committed(full), market.committed(full, everyContract: true), "Every contract counts once the season starts")
    }

    func testEveryClubStartsTheSeasonAtFiftyThreeAndTheCampClassGoesHome() throws {
        var (game, user) = try camp()
        game.openCampClass()
        try game.completeCampRoster(for: user)
        let wire = game.market?.news.count ?? 0
        try game.startNextSeason()
        let market = try XCTUnwrap(game.market)
        for club in game.clubs {
            XCTAssertEqual(club.players.count, 53)
            XCTAssertLessThanOrEqual(market.committed(club), market.adjustedCap(for: club.id))
        }
        let waiting = Set((market.reserves?.waivers ?? []).map(\.id))
        let stranded = market.freeAgents.filter { CampClass.isMember($0.id) && !waiting.contains($0.id) && game.draftArchive?[$0.id] == nil }
        XCTAssertTrue(stranded.isEmpty, "A camp rookie left in the market keeps his file")
        let kept = game.clubs.flatMap(\.players).filter { CampClass.isMember($0.id) }
        for rookie in kept { XCTAssertNotNil(game.draftArchive?[rookie.id], "A rookie who made a club keeps his draft file") }
        let filed = (game.draftArchive ?? [:]).keys.filter(CampClass.isMember).count
        XCTAssertLessThan(filed, 400, "Rookies who went home leave no file")
        XCTAssertLessThan(market.news.count - wire, 700, "Camp cuts do not flood the league wire")
    }
}
