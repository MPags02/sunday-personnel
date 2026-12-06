import XCTest
@testable import PersonnelCore

/// Issue #7: a spring club's offers in one pass settle against the same room. It sends its preferred offer first,
/// and an offer the room cannot fund beside its other offers waits for the next pass instead of lapsing.
final class JointOfferRoomTests: XCTestCase {
    private func offers(_ salaries: [Int], club: Int = 8) throws -> [MarketOffer] {
        try salaries.enumerated().map { index, salary in
            MarketOffer(playerID: index + 1, clubID: club, deal: try Deal(annual: salary, years: 1, guaranteed: salary, shape: .even))
        }
    }

    /// One rival buyer has an empty starting room and strong corners. A 95 corner who would back up there settles
    /// before an 80 player who would start. Every other rival has no room.
    private func spring(starting: Position, firstYear: Int) throws -> (game: Career, buyer: Int, starter: Athlete, corner: Athlete) {
        var game = Career(seed: 918)
        let user = game.openings[0]
        try game.acceptJob(user)
        let buyer = try XCTUnwrap(game.clubs.indices.first { $0 != user })
        game.draft = nil
        var market = try XCTUnwrap(game.market)
        market.phase = .freeAgency
        market.round = 1
        market.contracts = [:]
        for id in game.clubs.indices where id != user {
            market.dead[id] = id == buyer ? [market.cap - firstYear] + Array(repeating: market.cap - 200_000, count: 3)
                : Array(repeating: market.cap, count: 4)
        }
        // The buyer knows its own corners exactly (#239): at 98 a 95 corner is still depth worth funding with spare room,
        // and still a reserve behind them.
        let strong = Skills(power: 98, speed: 98, technique: 98, awareness: 98, hands: 98, stamina: 98)
        game.clubs[buyer].players.removeAll { $0.position == starting }
        for i in game.clubs[buyer].players.indices where game.clubs[buyer].players[i].position == .cb {
            game.clubs[buyer].players[i].skills = strong
        }
        let players = try [(starting, 80.0), (Position.cb, 95.0)].map { position, level -> Athlete in
            var player = try XCTUnwrap(market.freeAgents.first { $0.position == position })
            player.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
            player.age = 27
            return player
        }
        market.freeAgents = players
        game.market = market
        return (game, buyer, players[0], players[1])
    }

    func testAClubFundsItsPreferredStarterBeforeAReserveWhoSettlesFirst() throws {
        // A receiver search comes before the corner's in the club's list; a safety search comes after it.
        for starting in [Position.wr, .s] { try preferredStarter(starting) }
    }

    private func preferredStarter(_ starting: Position) throws {
        var preferred = 0, both = 0
        for firstYear in stride(from: 40_000, through: 100_000, by: 4_000) {
            let (game, buyer, starter, corner) = try spring(starting: starting, firstYear: firstYear)
            var round = game
            try round.resolveMarketRound()
            let market = try XCTUnwrap(round.market)
            let started = market.signings?[starter.id]?.club == buyer, reserve = market.signings?[corner.id]?.club == buyer
            // Spending the room on the backup corner must not cost the club the starting job it bid on first.
            XCTAssertFalse(reserve && !started, "At \(firstYear) the club signed the reserve corner and lost its starting \(starting.rawValue).")
            if started && !reserve, market.freeAgents.contains(where: { $0.id == corner.id }) { preferred += 1 }
            if started && reserve { both += 1 }
            for offset in 0..<4 { XCTAssertLessThanOrEqual(market.committed(round.clubs[buyer], year: offset), market.cap) }
            var again = game
            try again.resolveMarketRound()
            XCTAssertEqual(again, round)
        }
        // Some springs fund only the starter and leave the corner on the market; larger budgets fund both.
        XCTAssertGreaterThan(preferred, 0, starting.rawValue)
        XCTAssertGreaterThan(both, 0, starting.rawValue)
    }

    func testAnOfferTheRoomCoversOnlyAloneWaitsAndKeepsItsPlace() throws {
        let room = [15_000, 15_000, 15_000, 15_000]
        var search = RivalMarketSearch(club: 8, position: .wr, candidates: try offers([10_000, 8_000]), openings: 1)
        XCTAssertTrue(search.nextOffers(signed: [], room: room, committed: [9_000, 0, 0, 0]).isEmpty)
        XCTAssertEqual(search.cursor, 0)
        XCTAssertTrue(search.active)
        // Next pass the club's other offer has settled. If it was refused, the room covers him again.
        XCTAssertEqual(search.nextOffers(signed: [], room: room, committed: [0, 0, 0, 0]).map(\.offer.playerID), [1])

        // Without a record of the club's other offers, the search behaves as before.
        var unchecked = RivalMarketSearch(club: 8, position: .wr, candidates: try offers([10_000, 8_000]), openings: 1)
        XCTAssertEqual(unchecked.nextOffers(signed: [], room: room).map(\.offer.playerID), [1])
    }

    func testTwoOpeningsAtOnePositionShareTheRoom() throws {
        let room = [15_000, 15_000, 15_000, 15_000]
        var search = RivalMarketSearch(club: 8, position: .ot, candidates: try offers([10_000, 8_000, 4_000]), openings: 2)
        XCTAssertEqual(search.nextOffers(signed: [], room: room, committed: [0, 0, 0, 0]).map(\.offer.playerID), [1])
        // The second tackle waits rather than giving up his place to the cheaper third choice.
        XCTAssertEqual(search.cursor, 1)
        var old = RivalMarketSearch(club: 8, position: .ot, candidates: try offers([10_000, 8_000, 4_000]), openings: 2)
        XCTAssertEqual(old.nextOffers(signed: [], room: room).map(\.offer.playerID), [1, 2])
    }

    func testTheNextCandidateCannotUseRoomFromAnEarlierRosterOpening() throws {
        var search = RivalMarketSearch(club: 8, position: .p, candidates: try offers([10_000, 8_000]), openings: 1)
        XCTAssertTrue(search.nextOffers(signed: [1], room: [2_000], signingWeek: 16, onlyCurrent: true).isEmpty)
        XCTAssertEqual(search.cursor, 1)
        XCTAssertTrue(search.nextOffers(signed: [1], room: [1_000], signingWeek: 16, onlyCurrent: true).isEmpty)
        XCTAssertFalse(search.active)
    }

    func testAnOfferTheRoomCannotCoverAloneIsStillPassedOver() throws {
        let room = [15_000, 15_000, 15_000, 15_000]
        var search = RivalMarketSearch(club: 8, position: .cb, candidates: try offers([20_000, 6_000]), openings: 1)
        XCTAssertEqual(search.nextOffers(signed: [], room: room, committed: [8_000, 0, 0, 0]).map(\.offer.playerID), [2])
        XCTAssertFalse(search.active)
    }

    func testOnlyTheTimingMovesAfterTheClubsOwnSigningUsedTheRoom() throws {
        let room = [15_000, 15_000, 15_000, 15_000]
        let original = try Deal(annual: 9_000, years: 2, guaranteed: 9_000, shape: .even)
        let later = try Deal(annual: 9_000, years: 2, guaranteed: 9_000, shape: .back)
        var search = RivalMarketSearch(club: 8, position: .cb, candidates: [MarketOffer(playerID: 5, clubID: 8, deal: original)], openings: 1)
        var asked: [[Int]] = []
        func move(_ offer: MarketOffer, _ available: [Int]) -> MarketOffer? {
            asked.append(available)
            var moved = offer
            moved.deal = later
            return later.fits(room: available) ? moved : nil
        }
        // While the club's other offer is pending, his offer waits on its original schedule.
        XCTAssertTrue(search.nextOffers(signed: [], room: room, committed: [7_000, 0, 0, 0], reschedule: move).isEmpty)
        XCTAssertTrue(asked.isEmpty)
        // That offer signed and used the first-year room. The same terms move to a later schedule.
        let sent = search.nextOffers(signed: [], room: [8_000, 15_000, 15_000, 15_000], committed: [0, 0, 0, 0], reschedule: move)
        XCTAssertEqual(asked, [[8_000, 15_000, 15_000, 15_000]])
        XCTAssertEqual(sent.map(\.offer.deal), [later])
        XCTAssertEqual(later.originalAnnual, original.originalAnnual)
        XCTAssertEqual(later.guaranteed, original.guaranteed)

        // An offer the room never covered is passed over as before, not rescheduled into one.
        var never = RivalMarketSearch(club: 8, position: .cb, candidates: [MarketOffer(playerID: 6, clubID: 8, deal: original)], openings: 1)
        asked = []
        XCTAssertTrue(never.nextOffers(signed: [], room: [8_000, 15_000, 15_000, 15_000], committed: [0, 0, 0, 0], reschedule: move).isEmpty)
        XCTAssertTrue(asked.isEmpty)
        XCTAssertFalse(never.active)
    }
}
