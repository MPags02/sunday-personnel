import XCTest
@testable import PersonnelCore

/// #468: every offer the GM makes to a free agent gets a saved answer, yes or no, with the agent's own numbers.
final class OfferAnswerTests: XCTestCase {
    /// A career in the regular season with `players` unsigned since spring and every rival out of cap room,
    /// so the agent's answer to the GM is the only thing that decides each offer.
    private func inSeason(seed: UInt64, week: Int, players pick: (Career, Int) -> [Athlete]) throws -> (game: Career, club: Int, players: [Athlete]) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        let players = pick(game, club)
        XCTAssertFalse(players.isEmpty)
        game.market?.phase = .freeAgency
        game.market?.round = 7
        game.market?.freeAgents = players
        try game.beginDraft()
        game.year += 1
        game.week = week
        game.market?.phase = .season
        game.market?.round = 0
        var ledger = try XCTUnwrap(game.market)
        for rival in game.clubs where rival.id != club { ledger.dead[rival.id] = [ledger.cap] }
        game.market = ledger
        return (game, club, players)
    }

    private func byAsk(_ game: Career, _ club: Int) -> [Athlete] {
        (game.market?.freeAgents ?? []).sorted { a, b in
            let left = game.agentEvaluation(of: a, for: club).estimate, right = game.agentEvaluation(of: b, for: club).estimate
            return left == right ? a.id < b.id : left > right
        }
    }

    private func offer(_ game: inout Career, _ player: Athlete, club: Int, annual: Int, years: Int = 1, guaranteed: Int = 0,
                       fallback: Bool = false) throws {
        let exit = try XCTUnwrap(game.releaseOptions(for: player, club: club).first)
        try game.makeOffer(to: player.id, deal: try Deal(annual: annual, years: years, guaranteed: guaranteed, shape: .even),
                           fallback: fallback, releasing: exit.id)
    }

    func testALowOfferInSeasonGetsANoWithTheGapAndTheChangeThatMeetsTheAsk() throws {
        var (game, club, players) = try inSeason(seed: 6184, week: 3) { Array(self.byAsk($0, $1).prefix(1)) }
        let veteran = players[0]
        XCTAssertTrue(game.offerAnswers.isEmpty)
        try offer(&game, veteran, club: club, annual: 750)
        let sent = try XCTUnwrap(game.market?.offers.first).deal
        try game.resolveMarketRound()

        let answer = try XCTUnwrap(game.offerAnswer(for: veteran.id))
        XCTAssertEqual(answer.verdict, .no)
        XCTAssertEqual(answer.terms, sent, "the answer reports the GM's terms as he sent them")
        XCTAssertEqual(answer.phase, .season)
        XCTAssertEqual(answer.week, 3)
        XCTAssertEqual(game.latestOfferAnswers.map(\.id), [veteran.id])
        let worth = try XCTUnwrap(answer.worth), ask = try XCTUnwrap(answer.ask), short = try XCTUnwrap(answer.shortfall)
        XCTAssertEqual(answer.factors.reduce(0) { $0 + $1.yours }, worth, "the rows add up to the total shown")
        XCTAssertEqual(worth + short, ask)
        XCTAssertGreaterThan(short, 0)
        XCTAssertTrue(answer.reasons[0].contains(OfferAnswer.money(short)), answer.reasons[0])
        XCTAssertEqual(answer.counter, game.market?.counters?[veteran.id]?.terms)

        // The pay he is told would have met his ask does, and one step less does not.
        let pay = try XCTUnwrap(answer.changes.first { $0.name == "Pay per year" })
        XCTAssertGreaterThan(pay.amount, 750)
        var under = game
        try offer(&under, veteran, club: club, annual: pay.amount - 50)
        try under.resolveMarketRound()
        XCTAssertNil(under.market?.signings?[veteran.id])
        XCTAssertEqual(under.offerAnswer(for: veteran.id)?.verdict, .no)

        try offer(&game, veteran, club: club, annual: pay.amount)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[veteran.id]?.club, club)
        let yes = try XCTUnwrap(game.offerAnswer(for: veteran.id))
        XCTAssertEqual(yes.verdict, .yes)
        XCTAssertEqual(yes.outcome, .signed)
        XCTAssertNil(yes.shortfall)
        XCTAssertEqual(game.offerAnswers.count, 1, "one answer per player, the latest")
    }

    func testEveryChangeNamedWouldHaveSigned() throws {
        var checked = 0
        for week in [2, 6, 11] {
            let (game, club, players) = try inSeason(seed: 6184, week: week) { Array(self.byAsk($0, $1).prefix(4)) }
            for veteran in players {
                var low = game
                try offer(&low, veteran, club: club, annual: 800, years: 2, guaranteed: 100)
                try low.resolveMarketRound()
                guard let answer = low.offerAnswer(for: veteran.id), answer.verdict == .no else { continue }
                for change in answer.changes {
                    var retry = game
                    switch change.name {
                    case "Pay per year": try offer(&retry, veteran, club: club, annual: change.amount, years: 2, guaranteed: 100)
                    case "Total guarantee": try offer(&retry, veteran, club: club, annual: 800, years: 2, guaranteed: change.amount)
                    default: try offer(&retry, veteran, club: club, annual: 800, years: change.amount, guaranteed: 100 * change.amount / 2)
                    }
                    try retry.resolveMarketRound()
                    XCTAssertEqual(retry.offerAnswer(for: veteran.id)?.verdict, .yes, "week \(week) \(change.name) \(change.to)")
                    checked += 1
                }
            }
        }
        XCTAssertGreaterThan(checked, 3, "the sample needs several refusals with a change to check")
    }

    func testACounterFromTheWeekTurnStandsTheFollowingWeek() throws {
        var (game, club, players) = try inSeason(seed: 6184, week: 4) { Array(self.byAsk($0, $1).prefix(1)) }
        let veteran = players[0]
        try offer(&game, veteran, club: club, annual: 750)
        // The week's games settle the offer and then the calendar moves on.
        try game.resolveMarketRound(settlingWaivers: false)
        let dated = try XCTUnwrap(game.market?.counters?[veteran.id])
        game.week += 1

        let counter = try XCTUnwrap(game.agentCounter(for: veteran.id, extending: false), "the counter is still on the table")
        XCTAssertEqual(counter.terms.originalAnnual, dated.terms.originalAnnual)
        XCTAssertEqual(counter.terms.years, dated.terms.years)
        XCTAssertEqual(counter.terms.activeSalary?.firstWeek, 5, "paid from the new week")
        XCTAssertEqual(game.offerAnswer(for: veteran.id)?.counter, dated.terms)
        XCTAssertEqual(game.latestOfferAnswers.map(\.id), [veteran.id], "last week's answer is still the latest")

        let exit = try XCTUnwrap(game.releaseOptions(for: veteran, club: club).first)
        try game.makeOffer(to: veteran.id, deal: counter.terms, releasing: exit.id)
        try game.resolveMarketRound()
        XCTAssertEqual(game.market?.signings?[veteran.id]?.club, club, "he signs the terms his agent named")

        game.week += 2
        XCTAssertNil(game.agentCounter(for: veteran.id, extending: false))
    }

    func testAWeeklyCounterUsesTheLastRegularWeekOfAShortSeason() throws {
        var game = Career(seed: 6184, rules: LeagueRules(regularSeasonGames: 8))
        let club = game.openings[0]
        try game.acceptJob(club)
        var ledger = try XCTUnwrap(game.market)
        let player = try XCTUnwrap(ledger.freeAgents.first)
        ledger.phase = .season
        let annual = try Deal(annual: 8_000, years: 1, guaranteed: 0, shape: .even)
        let dated = try annual.starting(in: 7, guaranteeIsCash: false, regularSeasonWeeks: 8)
        ledger.counters = [player.id: AgentCounter(club: club, year: game.year, week: 7, round: ledger.round,
            phase: .season, extensionOffer: false, terms: dated, reason: "Counteroffer", releasing: nil)]
        game.market = ledger
        game.week = 8

        let last = try XCTUnwrap(game.agentCounter(for: player.id, extending: false))
        XCTAssertEqual(last.terms.current, 1_000)
        XCTAssertEqual(last.terms.activeSalary?.firstWeek, 8)
        XCTAssertEqual(last.terms.activeSalary?.regularSeasonWeeks, 8)

        game.market?.counters?[player.id] = last
        game.week = 9
        XCTAssertNil(game.agentCounter(for: player.id, extending: false))
    }

    func testOfferDatesUseTheCareersSeasonLength() throws {
        let standard = Career(seed: 6184)
        let player = standard.clubs[0].players[0]
        let deal = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let examples = [(games: 21, week: 21, expected: "Week 21"),
                        (games: 8, week: 8, expected: "Week 8"),
                        (games: 8, week: 9, expected: "Wild card")]
        for example in examples {
            let game = Career(seed: 6184, rules: LeagueRules(regularSeasonGames: example.games))
            let answer = OfferAnswer(player: player, leagueYear: game.year, week: example.week, round: 0,
                                     phase: .season, terms: deal, outcome: .countered, verdict: .no, reasons: [])
            let restored = try JSONDecoder().decode(OfferAnswer.self, from: JSONEncoder().encode(answer))
            XCTAssertEqual(restored.dateLabel(regularSeasonWeeks: game.regularSeasonWeeks), example.expected)
            XCTAssertEqual(restored.when, standard.weekName(for: example.week))
        }
    }

    func testAWithdrawnFallbackIsAnsweredAsNotSent() throws {
        var found = false
        for seed in [6184, 6185, 6186] as [UInt64] where !found {
            var (game, club, players) = try inSeason(seed: seed, week: 3) { game, club in
                let ranked = self.byAsk(game, club)
                guard let first = ranked.first, let second = ranked.dropFirst().first(where: { $0.position == first.position }) else { return Array(ranked.prefix(1)) }
                return [first, second]
            }
            guard players.count == 2 else { continue }
            let estimate = game.agentEvaluation(of: players[0], for: club).estimate
            let exits = game.releaseOptions(for: players[0], club: club)
            guard exits.count >= 2 else { continue }
            try game.makeOffer(to: players[0].id, deal: try Deal(annual: estimate * 2, years: 1, guaranteed: 0, shape: .even), releasing: exits[0].id)
            try game.makeOffer(to: players[1].id, deal: try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even), fallback: true, releasing: exits[1].id)
            try game.resolveMarketRound()
            guard game.market?.signings?[players[0].id]?.club == club else { continue }
            found = true
            let fallback = try XCTUnwrap(game.offerAnswer(for: players[1].id))
            XCTAssertEqual(fallback.verdict, .void)
            XCTAssertEqual(fallback.outcome, .fallback)
            XCTAssertTrue(fallback.factors.isEmpty)
            XCTAssertEqual(game.offerAnswer(for: players[0].id)?.verdict, .yes)
        }
        XCTAssertTrue(found, "the sample needs two free agents at one position")
    }

    func testSpringBidsCarryTheSameAnswerAndARivalSigningNamesTheClub() throws {
        var lostToRival = 0, refused = 0
        for seed in [6184, 6185, 6186, 6187] as [UInt64] {
            var game = Career(seed: seed)
            let club = game.openings[0]
            try game.acceptJob(club)
            game.market?.phase = .freeAgency
            game.market?.round = 1
            let targets = Array(byAsk(game, club).prefix(3))
            for player in targets {
                try game.makeOffer(to: player.id, deal: try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even))
            }
            try game.resolveMarketRound()
            let round = try XCTUnwrap(game.market?.lastBiddingRound)
            for player in targets {
                let entry = try XCTUnwrap(round.entries.first { $0.id == player.id })
                let answer = try XCTUnwrap(game.offerAnswer(for: player.id))
                XCTAssertEqual(answer.outcome, entry.bid?.outcome)
                XCTAssertEqual(answer.round, round.number)
                XCTAssertEqual(answer.when, "Free agency round \(round.number)")
                if let signing = game.market?.signings?[player.id], signing.club != club {
                    lostToRival += 1
                    XCTAssertEqual(answer.verdict, .no)
                    XCTAssertEqual(answer.signedWith, signing.club)
                    XCTAssertEqual(answer.signedTerms, signing.terms)
                    XCTAssertTrue(answer.reasons[0].contains(game.clubs[signing.club].name), answer.reasons[0])
                } else if answer.verdict == .no {
                    refused += 1
                    XCTAssertNotNil(answer.shortfall)
                }
            }
            XCTAssertEqual(Set(game.latestOfferAnswers.map(\.id)), Set(targets.map(\.id)))
        }
        XCTAssertGreaterThan(lostToRival, 0, "the sample needs a player who took a rival's offer")
        XCTAssertGreaterThan(lostToRival + refused, 3)
    }

    func testAnswersAreSavedAndOlderSavesLoadWithoutThem() throws {
        var (game, club, players) = try inSeason(seed: 6184, week: 3) { Array(self.byAsk($0, $1).prefix(1)) }
        try offer(&game, players[0], club: club, annual: 750)
        try game.resolveMarketRound()
        let market = try XCTUnwrap(game.market)
        let data = try JSONEncoder().encode(market)
        XCTAssertEqual(try JSONDecoder().decode(LeagueMarket.self, from: data).offerAnswers, market.offerAnswers)

        var older = try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
        XCTAssertNotNil(older.removeValue(forKey: "offerAnswers"))
        let loaded = try JSONDecoder().decode(LeagueMarket.self, from: JSONSerialization.data(withJSONObject: older))
        XCTAssertNil(loaded.offerAnswers)

        // A new league year starts with no answers shown.
        game.year += 1
        XCTAssertTrue(game.offerAnswers.isEmpty)
    }
}
