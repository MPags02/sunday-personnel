import XCTest
@testable import PersonnelCore

final class CampRosterTests: XCTestCase {
    func testSigningRoomFundsTheSameFlexibleFiftyThreeAsCutdown() throws {
        var game = Career(seed: 571)
        let user = game.openings[0]
        try game.acceptJob(user)
        var club = game.clubs[user]
        var ledger = try XCTUnwrap(game.market)
        // Guarantee all 53 locations for this season, then leave one flex spot to fill.
        for p in club.players { ledger.contracts[p.id] = try Deal(annual: 1_000, years: 1, guaranteed: 0, shape: .even) }
        let bubble = try XCTUnwrap(club.players.lastIndex { $0.position == .lb })
        club.players.remove(at: bubble)
        let room = ledger.cap - ledger.committed(club)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), room)
        // A sixth receiver cannot substitute for an absent punter.
        club.players.removeAll { $0.position == .p }
        let noPunter = ledger.cap - ledger.committed(club)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), noPunter - 750)
        // An overstocked room still cannot cover that specialist vacancy.
        var extra = try XCTUnwrap(club.players.first { $0.position == .wr })
        extra.id = 992_299
        club.players.append(extra)
        ledger.contracts[extra.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        XCTAssertEqual(game.signingRoom(ledger, club: club, signing: .wr), ledger.cap - ledger.committed(club) - 750)
    }

    func testCampWeekProducesLeagueEvidenceAndRecoversExistingInjuries() throws {
        var game = Career(seed: 973)
        let user = game.openings[0]
        try game.acceptJob(user)
        game.market?.phase = .camp
        let player = game.clubs[user].players[0].id
        game.clubs[user].players[0].weeksOut = 3
        try game.playPreseason()
        XCTAssertEqual(game.clubs[user].players[0].weeksOut, 2)
        XCTAssertNil(game.preseasonStatistics?[player])
        for team in game.clubs {
            XCTAssertTrue(team.players.contains { (game.preseasonStatistics?[$0.id]?.snaps ?? 0) > 0 })
        }
        XCTAssertTrue(game.statistics.isEmpty)
        let afterWeek = game
        let projection = try game.campProjection(for: user)
        XCTAssertEqual(game, afterWeek)
        try game.completeCampRoster(for: user)
        XCTAssertEqual(Set(game.clubs[user].players.map(\.id)), Set(projection.players.filter { $0.decision != .release }.map(\.id)))
        XCTAssertEqual(game.market!.cap - game.market!.committed(game.clubs[user]), projection.capRoom)
    }

    func testComparableReservesCanWinASpotOnPuntCoverage() throws {
        let game = Career(seed: 33)
        var club = game.clubs[0]
        var safety = club.depth(at: .s)[0]
        safety.age = 24
        club.players.removeAll { $0.position == .s }
        // Match the scout's grade as well as the underlying attributes.
        let observed = Evaluation.grade(safety, observer: club.id)
        var candidates: [Athlete] = []
        for id in 40_000..<45_000 {
            safety.id = id
            if Evaluation.grade(safety, observer: club.id) == observed { candidates.append(safety) }
            if candidates.count == 8 { break }
        }
        XCTAssertEqual(candidates.count, 8)
        club.players += candidates
        let starter = try CampDepth(club: club, film: [:], protected: [])
        let bubble = try XCTUnwrap(starter.order[.s]?.last)
        XCTAssertFalse(starter.order[.s]!.prefix(starter.slots[.s]!).contains { $0.id == bubble.id })
        var film = PlayerLine()
        film.snaps = 36
        film.specialSnaps = 30
        film.puntStops = 3
        let reviewed = try CampDepth(club: club, film: [bubble.id: film], protected: [])
        XCTAssertTrue(reviewed.order[.s]!.prefix(reviewed.slots[.s]!).contains { $0.id == bubble.id })
        XCTAssertEqual(reviewed.slots.values.reduce(0,+), 53)
    }
}
