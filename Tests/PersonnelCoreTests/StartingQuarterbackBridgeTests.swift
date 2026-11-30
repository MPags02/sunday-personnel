import XCTest
@testable import PersonnelCore

final class StartingQuarterbackBridgeTests: XCTestCase {
    private let club = 8

    private func skills(_ grade: Double) -> Skills {
        Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
    }

    private func spring() throws -> (Career, LeagueMarket, Athlete) {
        var game = Career(seed: 41827)
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .retention
        ledger.frozenTagPrices = ["QB": 95_000]
        let starter = try XCTUnwrap(game.clubs[club].depth(at: .qb).first)
        for index in game.clubs[club].players.indices where game.clubs[club].players[index].position == .qb {
            let id = game.clubs[club].players[index].id
            game.clubs[club].players[index].skills = skills(id == starter.id ? 87 : 48)
            ledger.contracts[id] = try Deal(annual: 950, years: 1, guaranteed: 0, shape: .even)
            game.clubs[club].players[index].weeksOut = 0
        }
        ledger.contracts[starter.id]?.payYear()
        var film = PlayerLine()
        film.attempts = 544
        film.passYards = 4_450
        film.interceptions = 8
        film.sacksTaken = 20
        ledger.lastSeason[starter.id] = film
        return (game, ledger, try XCTUnwrap(game.clubs[club].depth(at: .qb).first))
    }

    private func terms(_ game: Career, _ ledger: LeagueMarket, _ starter: Athlete,
                       room: Int = 90_000) -> Deal? {
        let value = game.evaluation(of: starter, for: club, extensionMarket: ledger)
        return game.startingQuarterbackBridge(starter, for: club, in: ledger, value: value, room: room)
    }

    func testAgentAndBudgetMustAgreeOnARealShortContract() throws {
        let (game, ledger, starter) = try spring()
        let deal = try XCTUnwrap(terms(game, ledger, starter))
        XCTAssertEqual(deal.years, 1)
        XCTAssertEqual(deal.guaranteed, deal.current)
        let value = game.evaluation(of: starter, for: club, extensionMarket: ledger)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: deal, to: starter, club: game.clubs[club], value: value),
                                    Double(value.estimate) * 1.02)
        XCTAssertEqual(terms(game, ledger, starter, room: deal.current), deal)
        XCTAssertNil(terms(game, ledger, starter, room: deal.current - 50))

        var cheapTender = ledger
        cheapTender.frozenTagPrices = ["QB": 2_000]
        XCTAssertNil(terms(game, cheapTender, starter))
        cheapTender.tagged.insert(club)
        XCTAssertEqual(terms(game, cheapTender, starter), deal)
    }

    func testPastAttemptsAloneDoNotDisplaceAQualifiedSuccessor() throws {
        var (game, ledger, starter) = try spring()
        var successor = try XCTUnwrap(game.clubs[club].depth(at: .qb).dropFirst().first)
        let starterIndex = try XCTUnwrap(game.clubs[club].players.firstIndex(where: { $0.id == starter.id }))
        starter.skills = skills(75)
        game.clubs[club].players[starterIndex] = starter
        successor.skills = skills(98)
        game.clubs[club].players.removeAll { $0.id == successor.id }
        successor.weeksOut = 2
        ledger.reserves = ReserveLists()
        ledger.reserves?.injured[club] = [successor]
        let savedOrder = game.clubs[club].players.map(\.id)
        XCTAssertNil(terms(game, ledger, starter))
        XCTAssertEqual(game.clubs[club].players.map(\.id), savedOrder)
        XCTAssertEqual(ledger.reserves?.injured[club], [successor])

        ledger.reserves?.injured[club] = []
        XCTAssertNotNil(terms(game, ledger, starter))
        ledger.lastSeason[starter.id]?.passYards = 1_250
        XCTAssertNil(terms(game, ledger, starter))
    }

    func testShortSamplesInjuredIncumbentsAndHumanClubsKeepTheirNormalChoices() throws {
        var (game, ledger, starter) = try spring()
        let line = ledger.lastSeason[starter.id]
        ledger.lastSeason[starter.id]?.attempts = 20
        XCTAssertNil(terms(game, ledger, starter))
        ledger.lastSeason[starter.id] = line
        game.userClub = club
        XCTAssertNil(terms(game, ledger, starter))
        game.userClub = nil
        starter.weeksOut = 80
        XCTAssertNil(terms(game, ledger, starter))
        starter.weeksOut = 0
        ledger.phase = .freeAgency
        XCTAssertNil(terms(game, ledger, starter))
    }
}
