import XCTest
@testable import PersonnelCore

final class MarketSettlementOrderTests: XCTestCase {
    private struct Market {
        var game: Career
        let user: Int, buyer: Int
        let higherTrueGrade: Athlete, higherPublicRead: Athlete
    }

    private func athlete(_ id: Int, _ position: Position, level: Double) -> Athlete {
        Athlete(id: id, name: "Settlement \(id)", position: position, age: 27,
                skills: Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level),
                style: Tendencies(vertical: 0.5, risk: 0.5, patience: 0.5))
    }

    /// One rival club has cap room and a single open roster place, so only the first player to settle can join it.
    /// The two free agents are chosen by property: the true overalls and the public read rank them in opposite orders.
    private func market() throws -> Market {
        var start = Career(seed: 18_904)
        let user = start.openings[0]
        try start.acceptJob(user)
        // The first rival that would sign either player if he were the only one available, and whose cap room
        // can carry both bids in the same pass, so the order of settlement rather than his room decides.
        for buyer in start.clubs.indices where buyer != user {
            guard let setup = try market(start, user: user, buyer: buyer) else { continue }
            let room = setup.game.market!.cap - setup.game.market!.committed(setup.game.clubs[buyer])
            let asks = [setup.higherTrueGrade, setup.higherPublicRead].map { setup.game.agentEvaluation(of: $0, for: buyer).estimate }
            guard room >= asks.reduce(0, +) * 3 / 2 else { continue }
            let both = [setup.higherTrueGrade, setup.higherPublicRead].allSatisfy { player in
                var alone = setup.game
                alone.market?.freeAgents = [player]
                return (try? alone.resolveMarketRound()) != nil && signedClub(player, in: alone) == buyer
            }
            if both { return setup }
        }
        return try XCTUnwrap(nil as Market?, "No rival would sign either player")
    }

    private func market(_ start: Career, user: Int, buyer: Int) throws -> Market? {
        var game = start
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .freeAgency
        ledger.round = 6
        ledger.offers = []
        for club in game.clubs where club.id != buyer && club.id != user { ledger.dead[club.id] = [ledger.cap] }
        let filler = try XCTUnwrap(game.clubs[buyer].depth(at: .k).first)
        var next = 9_500_000
        while game.clubs[buyer].players.count < 89 {
            var copy = filler
            copy.id = next
            next += 1
            game.clubs[buyer].players.append(copy)
        }
        game.market = ledger
        func read(_ player: Athlete) -> Int { game.proScoutingReport(for: player, observer: nil, quality: 65).assessment }
        var pair: (Athlete, Athlete)?
        search: for first in 0..<200 {
            let guardPlayer = athlete(9_600_000 + first, .og, level: 84)
            for second in 0..<200 {
                let linebacker = athlete(9_700_000 + second, .lb, level: 82)
                if guardPlayer.grade > linebacker.grade && read(guardPlayer) < read(linebacker) {
                    pair = (guardPlayer, linebacker)
                    break search
                }
            }
        }
        guard let (higherTrueGrade, higherPublicRead) = pair else { return nil }
        return Market(game: game, user: user, buyer: buyer, higherTrueGrade: higherTrueGrade, higherPublicRead: higherPublicRead)
    }

    private func signedClub(_ player: Athlete, in game: Career) -> Int? {
        game.clubs.first { $0.players.contains { $0.id == player.id } }?.id
    }

    func testRemainingBidsSettleByThePublicReadRatherThanTheTrueOverall() throws {
        let setup = try market()
        XCTAssertGreaterThan(setup.higherTrueGrade.grade, setup.higherPublicRead.grade)
        // Either player alone would take the club's open place, so the order of settlement decides the outcome.
        for player in [setup.higherTrueGrade, setup.higherPublicRead] {
            var alone = setup.game
            alone.market?.freeAgents = [player]
            try alone.resolveMarketRound()
            XCTAssertEqual(signedClub(player, in: alone), setup.buyer)
        }
        var both = setup.game
        both.market?.freeAgents = [setup.higherTrueGrade, setup.higherPublicRead]
        let state = both.random
        let rank = both.marketSettlementRank(both.market!.freeAgents)
        XCTAssertEqual(both.random, state)
        XCTAssertLessThan(rank[setup.higherPublicRead.id]!, rank[setup.higherTrueGrade.id]!)
        try both.resolveMarketRound()
        XCTAssertEqual(signedClub(setup.higherPublicRead, in: both), setup.buyer)
        XCTAssertNil(signedClub(setup.higherTrueGrade, in: both))
        XCTAssertEqual(both.clubs[setup.buyer].players.count, 90)
    }

    func testTheGMsAcceptableOfferStillSettlesFirstOnItsOwnTerms() throws {
        let setup = try market()
        var game = setup.game
        // Fund the GM's offer independently of the starting roster's rookie reserve.
        var budget = try XCTUnwrap(game.market)
        for player in game.clubs[setup.user].players where budget.contracts[player.id] != nil {
            budget.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        }
        game.market = budget
        let target = athlete(9_800_000, .s, level: 70)
        game.market?.freeAgents = [setup.higherTrueGrade, setup.higherPublicRead, target]
        let ask = game.agentEvaluation(of: target, for: setup.user).estimate
        let terms = try Deal(annual: max(750, ask * 3 / 2), years: 1, guaranteed: max(750, ask * 3 / 2), shape: .even)
        try game.makeOffer(to: target.id, deal: terms)
        let sent = try XCTUnwrap(game.market?.offers.first { $0.playerID == target.id })
        try game.resolveMarketRound()
        XCTAssertEqual(signedClub(target, in: game), setup.user)
        XCTAssertEqual(game.market?.contracts[target.id], sent.deal)
        XCTAssertEqual(game.market?.signings?[target.id]?.terms, sent.deal)
        // The rival's single place still goes to the higher public read after the GM's signing.
        XCTAssertEqual(signedClub(setup.higherPublicRead, in: game), setup.buyer)
        XCTAssertNil(signedClub(setup.higherTrueGrade, in: game))
    }
}
