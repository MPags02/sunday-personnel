import XCTest
@testable import PersonnelCore

/// #197: a player unsigned since spring lowers his ask through the regular season. Each spring starts a fresh ask.
final class InSeasonAskTests: XCTestCase {
    /// Carry `players` unsigned out of a finished spring into week one of the next regular season.
    private func carriedIntoSeason(seed: UInt64, players pick: (Career, Int) -> [Athlete]) throws -> (game: Career, club: Int, players: [Athlete]) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        let players = pick(game, club)
        XCTAssertFalse(players.isEmpty)
        game.market?.phase = .freeAgency
        game.market?.round = 7
        game.market?.freeAgents = players
        try game.beginDraft()
        XCTAssertEqual(game.market?.unsignedSpringMarket?.players, Set(players.map(\.id)))
        game.year += 1
        game.week = 1
        game.market?.phase = .season
        game.market?.round = 0
        return (game, club, players)
    }

    private func richestFreeAgent(_ game: Career, _ club: Int) -> Athlete? {
        game.market?.freeAgents.max { a, b in
            let left = game.agentEvaluation(of: a, for: club).estimate, right = game.agentEvaluation(of: b, for: club).estimate
            return left == right ? a.id > b.id : left < right
        }
    }

    private func ask(_ game: Career, _ player: Athlete, club: Int) -> (target: Double, floor: Double) {
        let value = game.agentEvaluation(of: player, for: club)
        return (game.market!.acceptanceTarget(for: value), 0.58 * Double(value.estimate))
    }

    func testAskFallsByEqualWeeklyStepsFromTheSpringFloorToTheMinimumSalary() throws {
        let setup = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        var game = setup.game
        let club = setup.club, players = setup.players
        let veteran = players[0]
        var targets: [Double] = []
        for week in 1...22 {
            game.week = week
            let (target, floor) = ask(game, veteran, club: club)
            XCTAssertGreaterThan(floor, 4 * 750, "the example needs an ask well above the minimum")
            let elapsed = Double(min(week - 1, 17)) / 17
            XCTAssertEqual(target, floor - (floor - 750) * elapsed, accuracy: 0.001, "week \(week)")
            targets.append(target)
        }

        XCTAssertEqual(targets[0], ask(game, veteran, club: club).floor, accuracy: 0.001, "week one opens at the spring floor")
        for week in 2...18 { XCTAssertLessThan(targets[week - 1], targets[week - 2], "week \(week)") }
        for week in 18...22 { XCTAssertEqual(targets[week - 1], 750, accuracy: 0.001, "week \(week)") }

        // By the final regular-season week the agent accepts a one-year minimum salary.
        game.week = 18
        let value = game.agentEvaluation(of: veteran, for: club)
        let minimum = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even).starting(in: 18, guaranteeIsCash: true)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: minimum, to: veteran, club: game.clubs[club], value: value),
                                    game.market!.acceptanceTarget(for: value))
        game.week = 1
        let opening = game.agentEvaluation(of: veteran, for: club)
        XCTAssertLessThan(Evaluation.appeal(of: minimum, to: veteran, club: game.clubs[club], value: opening),
                          game.market!.acceptanceTarget(for: opening))
    }

    func testAgentCounterToTheGMFallsAsTheSeasonGoesOn() throws {
        let (start, club, players) = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        let veteran = players[0]
        func counter(atWeek week: Int) throws -> Int {
            var game = start
            game.week = week
            let exit = try XCTUnwrap(game.releaseOptions(for: veteran, club: club).first)
            try game.makeOffer(to: veteran.id, deal: try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even), releasing: exit.id)
            try game.resolveMarketRound()
            XCTAssertNil(game.market?.signings?[veteran.id], "week \(week)")
            return try XCTUnwrap(game.agentCounter(for: veteran.id, extending: false), "week \(week)").terms.annualOffer.originalAnnual
        }
        let early = try counter(atWeek: 2), middle = try counter(atWeek: 8), late = try counter(atWeek: 14)
        XCTAssertLessThan(middle, early)
        XCTAssertLessThan(late, middle)
    }

    func testCheapVeteranKeepsAnAskAlreadyBelowTheMinimum() throws {
        let setup = try carriedIntoSeason(seed: 6184) { game, club in
            (game.market?.freeAgents ?? []).filter { 0.58 * Double(game.agentEvaluation(of: $0, for: club).estimate) < 750 }.prefix(1).map { $0 }
        }
        var game = setup.game
        let club = setup.club, players = setup.players
        let cheap = players[0]
        for week in [1, 9, 18] {
            game.week = week
            let (target, floor) = ask(game, cheap, club: club)
            XCTAssertLessThan(floor, 750)
            XCTAssertEqual(target, floor, accuracy: 0.001, "week \(week)")
        }
    }

    func testOnlyAPlayerUnsignedSinceSpringLowersHisAskInSeason() throws {
        let setup = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        var game = setup.game
        let club = setup.club
        let other = try XCTUnwrap(Career(seed: 6184).market?.freeAgents.first { $0.position == .lb })
        game.market?.freeAgents.append(other)
        game.week = 9
        let value = game.agentEvaluation(of: other, for: club)
        XCTAssertNil(value.unsignedSeasonWeeks)
        XCTAssertEqual(game.market!.acceptanceTarget(for: value), 0.91 * Double(value.estimate), accuracy: 0.001)
    }

    func testNextSpringOpensWithAFreshAsk() throws {
        let setup = try carriedIntoSeason(seed: 6184) { [richestFreeAgent($0, $1)].compactMap { $0 } }
        var game = setup.game
        let club = setup.club, players = setup.players
        let veteran = players[0]
        game.week = 18
        XCTAssertEqual(ask(game, veteran, club: club).target, 750, accuracy: 0.001)
        game.week = 23
        game.market?.phase = .review
        try game.openRetention()
        try game.openFreeAgency()
        XCTAssertEqual(game.market?.round, 1)
        let value = game.agentEvaluation(of: veteran, for: club)
        XCTAssertNil(value.unsignedSeasonWeeks)
        XCTAssertEqual(game.market!.acceptanceTarget(for: value), 0.84 * Double(value.estimate), accuracy: 0.001)
    }
}
