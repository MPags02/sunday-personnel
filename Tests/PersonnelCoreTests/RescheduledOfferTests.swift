import XCTest
@testable import PersonnelCore

/// Issue #51: a rival's offers settle after all of them are sent, so its own earlier signing can use the room
/// behind another offer. The club keeps the salary, term and guarantee and may move only the timing.
final class RescheduledOfferTests: XCTestCase {
    private static let note = "The club changed the salary timing to fit its other signings."

    /// One rival needs a receiver and a corner. Every other rival has no room.
    private func spring(firstYear: Int, later: Int = 200_000, draw: UInt64? = nil) throws -> (game: Career, buyer: Int, receiver: Athlete, corner: Athlete) {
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
            market.dead[id] = id == buyer ? [market.cap - firstYear] + Array(repeating: market.cap - later, count: 3)
                : Array(repeating: market.cap, count: 4)
        }
        let positions: [(Position, Double)] = [(.wr, 95), (.cb, 88)]
        let players = try positions.map { position, level -> Athlete in
            game.clubs[buyer].players.removeAll { $0.position == position }
            var player = try XCTUnwrap(market.freeAgents.first { $0.position == position })
            player.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
            player.age = 27
            return player
        }
        market.freeAgents = players
        game.market = market
        if let draw { game.random = RandomSource(seed: draw) }
        return (game, buyer, players[0], players[1])
    }

    private func revise(_ deal: Deal, room: [Int], player: Athlete, club: Int, in game: Career) throws -> Deal? {
        let market = try XCTUnwrap(game.market)
        let value = game.agentEvaluation(of: player, for: club)
        return Career.rescheduledTerms(deal, for: player, club: game.clubs[club], value: value, room: room, ledger: market)
    }

    func testOnlyTheTimingChangesAndEveryContractYearMustFit() throws {
        let (game, buyer, _, corner) = try spring(firstYear: 100_000)
        let market = try XCTUnwrap(game.market)
        let value = game.agentEvaluation(of: corner, for: buyer)
        let annual = value.estimate
        let original = try Deal(annual: annual, years: 3, guaranteed: annual * 2, shape: .even)
        let back = try Deal(annual: annual, years: 3, guaranteed: annual * 2, shape: .back)
        let front = try Deal(annual: annual, years: 3, guaranteed: annual * 2, shape: .front)
        let target = market.acceptanceTarget(for: value)
        for terms in [original, back, front] {
            XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: terms, to: corner, club: game.clubs[buyer], value: value), target)
        }
        XCTAssertNotEqual(back.salaries, original.salaries)

        let later = try XCTUnwrap(revise(original, room: back.salaries, player: corner, club: buyer, in: game))
        XCTAssertEqual(later.salaries, back.salaries)
        XCTAssertEqual(later.originalAnnual, original.originalAnnual)
        XCTAssertEqual(later.guaranteed, original.guaranteed)
        XCTAssertEqual(later.years, original.years)
        XCTAssertEqual(later.salaries.reduce(0, +), original.salaries.reduce(0, +))
        XCTAssertEqual(try revise(original, room: front.salaries, player: corner, club: buyer, in: game)?.salaries, front.salaries)
        // A schedule that misses any contract year by $1,000 stays over budget, and the offer lapses.
        for year in 0..<3 {
            var short = back.salaries
            short[year] -= 1
            XCTAssertNil(try revise(original, room: short, player: corner, club: buyer, in: game))
        }
        // A one-year offer has no other schedule.
        let single = try Deal(annual: annual, years: 1, guaranteed: annual, shape: .even)
        XCTAssertNil(try revise(single, room: [annual - 1], player: corner, club: buyer, in: game))
    }

    func testThePlayerCanTurnDownTheLaterSchedule() throws {
        let (game, buyer, _, corner) = try spring(firstYear: 100_000)
        let market = try XCTUnwrap(game.market)
        let club = game.clubs[buyer], value = game.agentEvaluation(of: corner, for: buyer)
        let target = market.acceptanceTarget(for: value)
        func terms(_ annual: Int, _ shape: SalaryShape) -> Deal { try! Deal(annual: annual, years: 3, guaranteed: annual, shape: shape) }
        func accepts(_ deal: Deal) -> Bool { Evaluation.appeal(of: deal, to: corner, club: club, value: value) >= target }
        // At his lowest acceptable even salary, the same money paid later falls short of his ask.
        let least = try XCTUnwrap(Evaluation.leastExpensiveTerms(upTo: value.estimate * 2, terms: { terms($0, .even) }, accepted: accepts))
        let delayed = terms(least.originalAnnual, .back)
        XCTAssertTrue(accepts(least))
        XCTAssertFalse(accepts(delayed))
        XCTAssertNil(try revise(least, room: delayed.salaries, player: corner, club: buyer, in: game))
        // An offer he would already refuse is not improved into one he accepts.
        let refused = terms(least.originalAnnual - 50, .even)
        let sooner = terms(refused.originalAnnual, .front)
        XCTAssertFalse(accepts(refused))
        XCTAssertTrue(accepts(sooner))
        XCTAssertNil(try revise(refused, room: sooner.salaries, player: corner, club: buyer, in: game))
    }

    /// The first year of room that funds one starter and leaves the other's offer short only because of its timing.
    /// `moved` is the starter the club kept on a revised schedule after `first` signed; the club's own preference
    /// decides which offer goes out first (#7).
    private func rescheduledSpring() throws -> (game: Career, round: Career, buyer: Int, first: Athlete, moved: Athlete)? {
        // Which offer the club prefers to send first includes a random draw. The example needs the club to prefer the
        // starter on a one-year offer, so the other's multi-year offer is the one left short of room. Scan the club's
        // random state as well as the first year's room (the club's exact read of its own roster, #239, moved it).
        for draw in [nil] + (1...24).map { Optional(UInt64($0)) } {
        for firstYear in stride(from: 40_000, through: 120_000, by: 2_000) {
            let (game, buyer, receiver, corner) = try spring(firstYear: firstYear, draw: draw)
            var round = game
            try round.resolveMarketRound()
            for (first, moved) in [(receiver, corner), (corner, receiver)] {
                if let signing = round.market?.signings?[moved.id], signing.club == buyer, signing.reason.contains(Self.note),
                   round.market?.signings?[first.id]?.club == buyer {
                    return (game, round, buyer, first, moved)
                }
            }
        } }
        return nil
    }

    func testARivalKeepsItsSecondStarterWithALaterScheduleAndReplaysTheSameWay() throws {
        guard let (game, round, buyer, _, moved) = try rescheduledSpring() else {
            return XCTFail("No spring kept a starter on a revised schedule after the club's other starter signed.")
        }
        let market = try XCTUnwrap(round.market)
        let signing = try XCTUnwrap(market.signings?[moved.id])
        // The club's earlier signing left too little first-year room for the schedule it offered.
        XCTAssertNotEqual(signing.terms.shape, .even)
        let even = try Deal(annual: signing.terms.originalAnnual, years: signing.terms.years,
                            guaranteed: signing.terms.guaranteed, shape: .even)
        XCTAssertEqual(even.salaries.reduce(0, +), signing.terms.salaries.reduce(0, +))
        XCTAssertGreaterThan(signing.terms.years, 1)
        for offset in 0..<4 { XCTAssertLessThanOrEqual(market.committed(round.clubs[buyer], year: offset), market.cap) }
        XCTAssertTrue(round.clubs[buyer].players.contains { $0.id == moved.id })
        XCTAssertEqual(market.contracts[moved.id], signing.terms)

        var again = game
        try again.resolveMarketRound()
        XCTAssertEqual(again, round)
        let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: folder) }
        let disk = CareerDisk(directory: folder)
        try disk.save(round)
        let reopened = try disk.load(round.id)
        XCTAssertEqual(reopened.market?.signings?[moved.id], signing)
        XCTAssertEqual(reopened.market?.contracts[moved.id], signing.terms)
    }

    func testACompetingOfferStillWinsAndTheGMsOwnOfferIsNeverRewritten() throws {
        guard let (game, _, buyer, kept, moved) = try rescheduledSpring() else {
            return XCTFail("No spring kept a starter on a revised schedule after the club's other starter signed.")
        }
        let (receiver, corner) = kept.position == .wr ? (kept, moved) : (moved, kept)
        let user = try XCTUnwrap(game.userClub)
        var rich = game
        rich.market?.dead[user] = []
        let competing = try Deal(annual: 45_000, years: 1, guaranteed: 45_000, shape: .even)
        try rich.makeOffer(to: moved.id, deal: competing)
        try rich.resolveMarketRound()
        XCTAssertEqual(rich.market?.signings?[moved.id]?.club, user)
        XCTAssertEqual(rich.market?.contracts[moved.id], competing)

        // The GM's offer that his own earlier signing left short is reported, never rescheduled.
        var short = game
        var market = try XCTUnwrap(short.market)
        market.dead[buyer] = Array(repeating: market.cap, count: 4)
        let value = short.agentEvaluation(of: corner, for: user)
        let mine = try Deal(annual: value.estimate, years: 3, guaranteed: value.estimate * 2, shape: .even)
        let later = try Deal(annual: value.estimate, years: 3, guaranteed: value.estimate * 2, shape: .back)
        XCTAssertNotNil(try revise(mine, room: later.salaries, player: corner, club: user, in: short),
                        "A rival in this position would keep the corner on the later schedule.")
        let wanted = short.agentEvaluation(of: receiver, for: user).estimate
        let first = try Deal(annual: wanted, years: 1, guaranteed: wanted, shape: .even)
        market.dead[user] = []
        short.market = market
        let room = (0..<3).map { short.signingRoom(market, club: short.clubs[user], signing: .cb, offset: $0) }
        // Room for both offers on their own, and for the corner's later schedule after the receiver signs.
        market.dead[user] = [room[0] - first.salaries[0] - later.salaries[0], room[1] - later.salaries[1], room[2] - later.salaries[2]]
        short.market = market
        try short.makeOffer(to: receiver.id, deal: first)
        try short.makeOffer(to: corner.id, deal: mine)
        short.prioritizeOffer(to: receiver.id)
        try short.resolveMarketRound()
        XCTAssertEqual(short.market?.signings?[receiver.id]?.club, user)
        let bid = try XCTUnwrap(short.market?.lastBiddingRound?.entries.first { $0.id == corner.id }?.bid)
        XCTAssertEqual(bid.terms, mine)
        XCTAssertEqual(bid.outcome, .cap)
        XCTAssertNil(short.market?.signings?[corner.id])
    }
}
