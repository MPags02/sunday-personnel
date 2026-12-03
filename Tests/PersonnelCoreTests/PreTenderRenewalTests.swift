import XCTest
@testable import PersonnelCore

final class PreTenderRenewalTests: XCTestCase {
    // Hold the long-term negotiation draw fixed so the club reaches its tender decision.
    private func spring() throws -> Career {
        var game = Career(seed: 918)
        try game.acceptJob(game.openings[1])
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .retention
        ledger.rights = [:]
        for club in game.clubs {
            for player in club.players where player.grade >= 86 {
                var expired = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
                expired.payYear()
                ledger.contracts[player.id] = expired
            }
        }
        game.market = ledger
        let seed = try XCTUnwrap((1...100).first { seed in
            var draw = RandomSource(seed: UInt64(seed))
            return draw.unit() >= 0.57
        })
        game.random = RandomSource(seed: UInt64(seed))
        return game
    }

    func testSamePlayerCanRejectTheClubsOneYearOfferAndStillReceiveTheFundedTender() throws {
        var game = try spring()
        // A rival's player its scouts read at the tag line who would reject a one-year offer at the club's quote.
        let candidates = game.clubs.indices.filter { $0 != game.userClub }.lazy.flatMap { club in
            game.clubs[club].players.lazy.map { (club: club, player: $0) }
        }
        let (club, player) = try XCTUnwrap(candidates.first { club, player in
            guard player.grade >= 86, game.staffGrade(of: player, for: club) >= 86, var ledger = game.market else { return false }
            ledger.rights = [player.id: club]
            let quote = game.evaluation(of: player, for: club, extensionMarket: ledger)
            let agent = game.agentEvaluation(of: player, for: club, extensionMarket: ledger)
            let terms = try! Deal(annual: quote.estimate, years: 1, guaranteed: quote.estimate, shape: .even)
            return quote.expectedRole >= 0.6 && Evaluation.appeal(of: terms, to: player, club: game.clubs[club], value: agent) < Double(agent.estimate) * 1.02
        })
        var ledger = try XCTUnwrap(game.market)
        ledger.rights = [player.id: club]
        let quote = game.evaluation(of: player, for: club, extensionMarket: ledger)
        let agent = game.agentEvaluation(of: player, for: club, extensionMarket: ledger)
        let offered = try Deal(annual: quote.estimate, years: 1, guaranteed: quote.estimate, shape: .even)
        XCTAssertLessThan(Evaluation.appeal(of: offered, to: player, club: game.clubs[club], value: agent), Double(agent.estimate) * 1.02)
        let tag = quote.estimate + 50
        ledger.frozenTagPrices = [player.position.rawValue: tag]
        game.market = ledger
        try game.openFreeAgency()
        XCTAssertEqual(game.market?.taggedPlayers?[club], player.id)
        XCTAssertEqual(game.market?.contracts[player.id], try Deal(annual: tag, years: 1, guaranteed: tag, shape: .even))
    }

    func testAffordableVoluntaryYearPreservesDesignationAndUnaffordableTenderStillFallsThrough() throws {
        var game = try spring()
        // A star on any club whose one-year quote would appeal to him.
        let found = game.clubs.indices.lazy.compactMap { club -> (Int, Athlete)? in
            game.clubs[club].players.first { player in
                guard player.grade >= 86, game.staffGrade(of: player, for: club) >= 86, let ledger = game.market else { return false }
                let quote = game.evaluation(of: player, for: club, extensionMarket: ledger)
                let agent = game.agentEvaluation(of: player, for: club, extensionMarket: ledger)
                let terms = try! Deal(annual: quote.estimate, years: 1, guaranteed: quote.estimate, shape: .even)
                return quote.expectedRole >= 0.6 && Evaluation.appeal(of: terms, to: player, club: game.clubs[club], value: agent) >= Double(agent.estimate) * 1.02
            }.map { (club, $0) }
        }.first
        let (club, player) = try XCTUnwrap(found)
        var ledger = try XCTUnwrap(game.market)
        ledger.rights = [player.id: club]
        let quote = game.evaluation(of: player, for: club, extensionMarket: ledger)
        ledger.frozenTagPrices = [player.position.rawValue: quote.estimate + 500]
        game.market = ledger
        var short = game
        short.market?.dead[club] = [ledger.cap]
        var human = game
        human.userClub = club
        try game.openFreeAgency()
        XCTAssertEqual(game.market?.contracts[player.id], try Deal(annual: quote.estimate, years: 1, guaranteed: quote.estimate, shape: .even))
        XCTAssertFalse(try XCTUnwrap(game.market).tagged.contains(club))
        XCTAssertTrue(try XCTUnwrap(game.market).news.contains { $0.contains("retained") && $0.contains(player.name) })
        try short.openFreeAgency()
        XCTAssertTrue(try XCTUnwrap(short.market).freeAgents.contains { $0.id == player.id })
        try human.openFreeAgency()
        XCTAssertTrue(try XCTUnwrap(human.market).freeAgents.contains { $0.id == player.id })
        XCTAssertFalse(try XCTUnwrap(human.market).tagged.contains(club))
    }
}
