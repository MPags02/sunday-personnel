import XCTest
@testable import PersonnelCore

final class RivalMarketTests: XCTestCase {
    func testSpringSigningLimitsMatchEveryPositionAndFutureYear() throws {
        var career = Career(seed: 64511)
        let user = career.openings[0]
        try career.acceptJob(user)
        let club = career.clubs[(user + 1) % career.clubs.count]
        var market = try XCTUnwrap(career.market)
        market.phase = .freeAgency
        let oneYear = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let twoYears = try Deal(annual: 750, years: 2, guaranteed: 0, shape: .even)
        let fourYears = try Deal(annual: 750, years: 4, guaranteed: 0, shape: .even)
        for player in club.players {
            market.contracts[player.id] = player.position == .qb ? oneYear : fourYears
            market.extensions[player.id] = player.position == .qb ? twoYears : nil
        }
        let punter = try XCTUnwrap(club.depth(at: .p).first)
        market.contracts[punter.id] = nil

        let limits = career.springSigningLimits(in: market, club: club)
        XCTAssertEqual(limits.keys.count, Position.allCases.count)
        for position in Position.allCases {
            let expected = (0..<4).map { career.signingRoom(market, club: club, signing: position, offset: $0) }
            XCTAssertEqual(limits[position], expected, position.rawValue)
        }
        XCTAssertGreaterThan(try XCTUnwrap(limits[.p]?.first), try XCTUnwrap(limits[.qb]?.first),
                             "The fixture must price a vacancy differently from signing into a filled room.")
    }


    func testAnAgentCanChooseBetterTermsThanAnOfferHeWouldAlreadySign() throws {
        let cash = try Deal(annual: 8_500, years: 1, guaranteed: 8_500, shape: .even)
        let higher = try Deal(annual: 10_000, years: 1, guaranteed: 10_000, shape: .even)
        let outside = AssessedMarketBid(offer: MarketOffer(playerID: 42, clubID: 1, deal: cash),
            appeal: OfferAppeal(pay: 8_500, security: 702, role: 65, futureOpportunity: 484),
            expectedRole: 0.21, meetsAsk: true)
        func bid(_ terms: Deal, club: Int = 2, pay: Double = 10_000, security: Double = 826,
                 role: Double = 833, later: Double = 6_212, work: Double = 1) -> AssessedMarketBid {
            AssessedMarketBid(offer: MarketOffer(playerID: 42, clubID: club, deal: terms),
                appeal: OfferAppeal(pay: pay, security: security, role: role, futureOpportunity: later),
                expectedRole: work, meetsAsk: false)
        }
        let better = bid(higher)
        XCTAssertTrue(AssessedMarketBid.acceptable(from: [better]).isEmpty)
        XCTAssertEqual(AssessedMarketBid.acceptable(from: [outside, better]).map(\.offer.clubID), [1, 2])
        XCTAssertEqual(AssessedMarketBid.acceptable(from: [better, outside]).count, 2)
        let smallerGuarantee = try Deal(annual: 12_000, years: 1, guaranteed: 8_499, shape: .even)
        let longer = try Deal(annual: 10_000, years: 2, guaranteed: 20_000, shape: .even)
        let tradeoffs = [bid(smallerGuarantee), bid(longer), bid(higher, club: 1),
                         bid(cash, pay: 8_500, security: 702, role: 65, later: 484, work: 0.21),
                         bid(higher, pay: 8_499), bid(higher, security: 701),
                         bid(higher, role: 64), bid(higher, later: 483), bid(higher, work: 0.20)]
        for proposal in tradeoffs {
            XCTAssertEqual(AssessedMarketBid.acceptable(from: [outside, proposal]).count, 1)
        }
    }

    func testTheOutsideOfferPreservesPayTimingAndTheReceiversPassingSituation() throws {
        let game = Career(seed: 77)
        let receiver = game.clubs[0].depth(at: .wr)[0]
        let rooms = game.clubs.map { ReceivingOutlook(receiver, club: $0) }.sorted { $0.support < $1.support }
        let strong = try XCTUnwrap(rooms.last), weak = try XCTUnwrap(rooms.first)
        XCTAssertGreaterThan(strong.support, weak.support)
        let cash = try Deal(annual: 8_000, years: 3, guaranteed: 10_000, shape: .even)
        func bid(_ room: ReceivingOutlook, deal: Deal, accepted: Bool) -> AssessedMarketBid {
            AssessedMarketBid(offer: MarketOffer(playerID: receiver.id, clubID: accepted ? 1 : 2, deal: deal),
                appeal: OfferAppeal(pay: accepted ? 8_000 : 10_000, security: 2_000, role: 300,
                                    futureOpportunity: 0, receiving: room),
                expectedRole: 0.9, meetsAsk: accepted)
        }
        let accepted = bid(strong, deal: cash, accepted: true)
        let later = try Deal(annual: 9_000, years: 3, guaranteed: 11_000, shape: .back)
        XCTAssertLessThan(later.current, cash.current)
        XCTAssertEqual(AssessedMarketBid.acceptable(from: [accepted, bid(strong, deal: later, accepted: false)]).count, 1)
        XCTAssertEqual(AssessedMarketBid.acceptable(from: [accepted, bid(weak, deal: cash, accepted: false)]).count, 1)
    }



    func testReserveShortlistKeepsStartingSearchesAndReplacesAnUnfundedCall() throws {
        var game = Career(seed: 339)
        let id = game.openings[0]
        try game.acceptJob(id)
        let club = game.clubs[id]
        var market = try XCTUnwrap(game.market)
        market.phase = .freeAgency
        market.round = 6
        let players = Array(market.freeAgents.filter { $0.position == .rb }.prefix(3))
        XCTAssertEqual(players.count, 3)
        guard players.count == 3 else { return }
        let pay = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        let bids = players.map { MarketOffer(playerID: $0.id, clubID: id, deal: pay) }
        func reserve(_ player: Athlete, estimate: Int) -> SpringReserveCandidate {
            let value = Valuation(estimate: estimate, projectedGrade: 67, expectedRole: 0.40, fit: "", evidence: "")
            return SpringReserveCandidate(player: player, value: value, budget: 750, preference: 0.5)
        }
        let reserves = [players[0].id: reserve(players[0], estimate: 9_000), players[2].id: reserve(players[2], estimate: 750)]
        func ranked(_ offers: [MarketOffer], openings: Int = 1) -> [MarketOffer] {
            RivalMarketSearch.alternatives(offers, for: club, reserves: reserves, market: market, funding: [750], openings: openings) { reserves[$0.id]!.value }
        }
        XCTAssertEqual(ranked(bids).map(\.playerID), [players[2].id, players[1].id])
        let startingSearch = [bids[1], bids[0], bids[2]]
        XCTAssertEqual(ranked(startingSearch), startingSearch)
        XCTAssertEqual(ranked(bids, openings: 2), bids)
        let noRoom = RivalMarketSearch.alternatives(bids, for: club, reserves: reserves, market: market,
                                                     funding: [749], openings: 1) { player in
            XCTFail("A reserve bid without room should never need an agent quote.")
            return reserves[player.id]!.value
        }
        XCTAssertEqual(noRoom, [bids[1]])
    }

    func testReserveSearchCanMeetAnAgentsCounterWithinTheClubsActualFunding() throws {
        var game = Career(seed: 339)
        let id = game.openings[0]
        try game.acceptJob(id)
        let club = game.clubs[id]
        var market = try XCTUnwrap(game.market)
        market.phase = .freeAgency
        market.round = 1
        let player = try XCTUnwrap(market.freeAgents.first { $0.position == .rb })
        let value = Valuation(estimate: 1_100, projectedGrade: 67, expectedRole: 0.40, fit: "", evidence: "")
        let initial = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        let target = market.acceptanceTarget(for: value)
        XCTAssertLessThan(Evaluation.appeal(of: initial, to: player, club: club, value: value), target)
        let counter = try XCTUnwrap(Evaluation.counter(to: initial, player: player, club: club, value: value,
                                                      target: target, cap: market.cap))
        func offered(budget: Int, funding: [Int]) -> Deal? {
            RivalMarketSearch.reserveOffer(initial, player: player, club: club, value: value, personal: value, market: market,
                                           funding: funding, budget: budget)?.terms
        }
        let rooms = Array(repeating: 1_200, count: 3)
        XCTAssertEqual(offered(budget: 1_200, funding: rooms), counter.terms)
        XCTAssertNil(offered(budget: 750, funding: rooms))
        XCTAssertNil(offered(budget: 1_200, funding: [1_200, 750, 1_200]))
    }

    func testReserveBidValuesTheStaffsFilmAndRealAcceptedPay() throws {
        var game = Career(seed: 339)
        let id = game.openings[0]
        try game.acceptJob(id)
        let club = game.clubs[id]
        var market = try XCTUnwrap(game.market)
        market.phase = .freeAgency
        market.round = 6
        var player = try XCTUnwrap(market.freeAgents.first { $0.position == .rb })
        player.skills = Skills(power: 65, speed: 65, technique: 65, awareness: 65, hands: 65, stamina: 65)
        let value = Valuation(estimate: 1_100, projectedGrade: 67, expectedRole: 0.40, fit: "", evidence: "")
        let cheap = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        let higher = try Deal(annual: 1_100, years: 1, guaranteed: 1_100, shape: .even)
        for terms in [cheap, higher] {
            XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: terms, to: player, club: club, value: value),
                                        market.acceptanceTarget(for: value))
        }
        func priority(_ terms: Deal) throws -> Double {
            try XCTUnwrap(RivalMarketSearch.reserveOffer(terms, player: player, club: club, value: value, personal: value, market: market,
                                                        funding: [1_200, 1_200, 1_200], budget: 1_200)).priority
        }
        let lowerGuarantee = try Deal(annual: 750, years: 1, guaranteed: 187, shape: .even)
        XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: lowerGuarantee, to: player, club: club, value: value),
                                    market.acceptanceTarget(for: value))
        XCTAssertGreaterThan(try priority(lowerGuarantee), try priority(cheap))
        XCTAssertGreaterThan(try priority(cheap), try priority(higher))
        let beforeFilm = try priority(cheap)
        var film = PlayerLine()
        film.snaps = 180
        film.specialSnaps = 100
        film.puntStops = 2
        film.targets = 12
        film.catches = 11
        film.receivingYards = 115
        market.lastSeason[player.id] = film
        XCTAssertGreaterThan(try priority(cheap), beforeFilm)
        let futureGuarantees = try Deal(annual: 750, years: 3, guaranteed: 2_250, shape: .even)
        XCTAssertLessThan(try priority(futureGuarantees), try priority(cheap))
        let expensive = Valuation(estimate: 9_000, projectedGrade: 80, expectedRole: 0.40, fit: "", evidence: "")
        XCTAssertNil(RivalMarketSearch.reserveOffer(cheap, player: player, club: club, value: expensive, personal: expensive, market: market,
                                                    funding: [750], budget: 750))
        XCTAssertNil(RivalMarketSearch.reserveOffer(futureGuarantees, player: player, club: club, value: value, personal: value, market: market,
                                                    funding: [1_200, 600, 1_200], budget: 1_200))
    }
    func testSigningPlacementRechecksInjuryIncumbentsAndClubControl() throws {
        var game = Career(seed: 803)
        let club = game.openings[0]
        try game.acceptJob(club)
        var receivers = Array(game.clubs[club].depth(at: .wr).prefix(4))
        for rank in receivers.indices {
            let grade = Double([73, 65, 95, 87][rank])
            receivers[rank].skills = Skills(power: grade, speed: grade, technique: grade, awareness: grade, hands: grade, stamina: grade)
            receivers[rank].weeksOut = 0
        }
        game.clubs[club].players = receivers
        let terms = try Deal(annual: 8_000, years: 1, guaranteed: 8_000, shape: .even)
        let entries = receivers.suffix(2).map {
            SpringMarketEntry(player: $0, signing: SigningReport(year: game.year + 1, week: 1, club: club,
                bidders: 2, terms: terms, reason: ""), bid: SpringBid(terms: terms, outcome: .signed, counter: nil, interestedClub: nil))
        }
        game.market?.phase = .freeAgency
        game.market?.lastBiddingRound = SpringBiddingRound(year: game.year + 1, number: 1, managedClub: club, entries: entries)
        let first = receivers[2].id, second = receivers[3].id
        let placement = try XCTUnwrap(game.signingDepth(for: first)?.placement)
        let other = try XCTUnwrap(game.signingDepth(for: second)?.placement)
        XCTAssertTrue(placement.action.contains("WR1"))
        XCTAssertTrue(placement.action.contains(receivers[0].name))
        XCTAssertEqual(game.clubs[club].depth(at: .wr), receivers)
        game.clubs[club].players[2].weeksOut = 2
        XCTAssertNil(game.signingDepth(for: first)?.placement)
        XCTAssertThrowsError(try game.placeSigning(first, placementKey: placement.key))
        game.clubs[club].players[2].weeksOut = 0
        try game.placeSigning(first, placementKey: placement.key)
        XCTAssertEqual(game.clubs[club].depth(at: .wr).map(\.id), [first, receivers[0].id, receivers[1].id, second])
        XCTAssertNil(game.signingDepth(for: first)?.placement)
        XCTAssertThrowsError(try game.placeSigning(second, placementKey: other.key))
        let revised = try XCTUnwrap(game.signingDepth(for: second)?.placement)
        XCTAssertTrue(revised.action.contains("WR2"))
        let filed = try XCTUnwrap(game.market?.lastBiddingRound)
        game.market?.phase = .camp
        XCTAssertTrue(filed.hasCurrentActions(in: game))
        XCTAssertEqual(game.signingDepth(for: second)?.placement?.key, revised.key)
        game.market?.phase = .freeAgency
        var nextSpring = game
        nextSpring.year += 1
        XCTAssertFalse(filed.hasCurrentActions(in: nextSpring))
        XCTAssertNil(nextSpring.signingDepth(for: second))
        XCTAssertThrowsError(try nextSpring.placeSigning(second, placementKey: revised.key))
        XCTAssertEqual(nextSpring.clubs[club].depth(at: .wr), game.clubs[club].depth(at: .wr))
        var laterRound = game
        laterRound.market?.lastBiddingRound = SpringBiddingRound(year: filed.year, number: filed.number + 1,
                                                                 managedClub: club, entries: entries)
        XCTAssertFalse(filed.hasCurrentActions(in: laterRound))
        XCTAssertEqual(filed.entries, entries)
        game.userClub = (club + 1) % game.clubs.count
        XCTAssertNil(game.signingDepth(for: second))
        XCTAssertThrowsError(try game.placeSigning(second, placementKey: revised.key))
        game.userClub = club
        game.clubs[club].players.removeAll { $0.id == second }
        XCTAssertNil(game.signingDepth(for: second))
    }

    private func market(for position: Position, buyers: Int) throws -> (Career, [Int], [Athlete]) {
        var game = Career(seed: 6026)
        let gm = game.openings[0]
        try game.acceptJob(gm)
        let bidders = Array(game.clubs.indices.filter { $0 != gm }.prefix(buyers))
        var ledger = try XCTUnwrap(game.market)
        ledger.phase = .freeAgency
        ledger.round = 3
        ledger.contracts = [:]
        for id in game.clubs.indices {
            if bidders.contains(id) { game.clubs[id].players.removeAll { $0.position == position } }
            else { ledger.dead[id] = Array(repeating: ledger.cap, count: 4) }
        }
        let levels = [96.0, 70.0, 61.0, 54.0]
        let candidates = zip(ledger.freeAgents.filter { $0.position == position }, levels).map { player, level in
            var candidate = player
            candidate.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
            return candidate
        }
        ledger.freeAgents = candidates
        game.market = ledger
        return (game, bidders, candidates)
    }

    func testSpringBuyerCanSignARecoveringStarterBeforeOpeningDay() throws {
        let (base, bidders, pool) = try market(for: .qb, buyers: 1)
        let player = pool[0].id
        func trial(_ phase: LeaguePhase, recoveringFor weeks: Int) throws -> Career {
            var game = base
            game.market?.phase = phase
            game.market?.freeAgents[0].weeksOut = weeks
            try game.resolveMarketRound()
            return game
        }
        let spring = try trial(.freeAgency, recoveringFor: 2)
        let signing = try XCTUnwrap(spring.market?.signings?[player])
        XCTAssertEqual(signing.club, bidders[0])
        XCTAssertEqual(spring.clubs[signing.club].players.first { $0.id == player }?.weeksOut, 2)
        XCTAssertGreaterThan(signing.terms.current, 750)
        let healthy = try trial(.freeAgency, recoveringFor: 0)
        XCTAssertEqual(healthy.market?.signings?[player]?.terms, signing.terms)
        for phase in [LeaguePhase.camp, .season] {
            XCTAssertNil(try trial(phase, recoveringFor: 2).market?.signings?[player])
        }
        let opening = MedicalCalendar.beforeContract(phase: .freeAgency, week: 1, played: 0, offset: 0)
        XCTAssertNil(try trial(.freeAgency, recoveringFor: opening + 1).market?.signings?[player])
    }

    func testLosingTheFirstQuarterbackLeadsToARealSecondOffer() throws {
        var (game, bidders, pool) = try market(for: .qb, buyers: 2)
        try game.resolveMarketRound()
        let market = try XCTUnwrap(game.market)
        let top = try XCTUnwrap(market.signings?[pool[0].id])
        XCTAssertEqual(top.bidders, 2)
        let other = try XCTUnwrap(bidders.first { $0 != top.club })
        let alternative = try XCTUnwrap(game.clubs[other].depth(at: .qb).first)
        let deal = try XCTUnwrap(market.signings?[alternative.id])
        XCTAssertEqual(deal.previousTarget, pool[0].id)
        XCTAssertTrue(deal.reason.contains(pool[0].name))
        XCTAssertTrue(deal.reason.contains(game.clubs[top.club].name))
        XCTAssertNil(top.previousTarget)
        XCTAssertEqual(bidders.map { game.clubs[$0].depth(at: .qb).count }, [1, 1])
        XCTAssertEqual(market.freeAgents.count, pool.count - 2)
        let round = try XCTUnwrap(market.lastBiddingRound)
        XCTAssertEqual(round.number, 3)
        XCTAssertEqual(round.signingCount, 2)
        XCTAssertEqual(round.contestedCount, 1)
        XCTAssertEqual(round.entries.map(\.id), [pool[0].id, alternative.id])
        XCTAssertEqual(round.entries.last?.signing?.previousTarget, pool[0].id)
    }

    func testRejectedBidForAnotherPositionLeavesTheRivalsFirstAffordableSigningInPlace() throws {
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
            // After roster reserves this funds the receiver's first offer or the corner, but not both.
            let room = id == buyer ? 68_000 : 0
            market.dead[id] = Array(repeating: market.cap - room, count: 4)
        }
        let positions: [(Position, Double)] = [(.wr, 95), (.cb, 88)]
        let candidates = try positions.map { position, level -> Athlete in
            game.clubs[buyer].players.removeAll { $0.position == position }
            var player = try XCTUnwrap(market.freeAgents.first { $0.position == position })
            player.skills = Skills(power: level, speed: level, technique: level, awareness: level, hands: level, stamina: level)
            player.age = 27
            return player
        }
        market.freeAgents = candidates
        game.market = market

        // The rival funds one of the two, the one it prefers (#7). The GM then bids for the other.
        var quiet = game
        try quiet.resolveMarketRound()
        let signed = candidates.filter { quiet.market?.signings?[$0.id] != nil }
        XCTAssertEqual(signed.count, 1)
        let kept = try XCTUnwrap(signed.first).id, other = try XCTUnwrap(candidates.first { $0.id != kept }).id
        let keptSigning = try XCTUnwrap(quiet.market?.signings?[kept])
        XCTAssertEqual(keptSigning.club, buyer)
        XCTAssertNil(quiet.market?.signings?[other])

        var minimum = game
        try minimum.makeOffer(to: other, deal: Deal(annual: 750, years: 1, guaranteed: 0, shape: .even))
        try minimum.resolveMarketRound()
        XCTAssertEqual(minimum.market?.contracts, quiet.market?.contracts)
        XCTAssertEqual(minimum.clubs, quiet.clubs)
        XCTAssertEqual(minimum.random, quiet.random)
        XCTAssertEqual(minimum.market?.lastBiddingRound?.entries.first { $0.id == other }?.bid?.outcome, .countered)

        var funded = game
        let competitive = try Deal(annual: 35_000, years: 1, guaranteed: 35_000, shape: .even)
        try funded.makeOffer(to: other, deal: competitive)
        try funded.resolveMarketRound()
        XCTAssertEqual(funded.market?.signings?[other]?.club, user)
        XCTAssertEqual(funded.market?.contracts[other], competitive)
        XCTAssertEqual(funded.market?.signings?[kept], keptSigning)
    }

    func testEarlierFundedOfferCountsOnceWhenAClubReturnsForItsNextTarget() throws {
        let (start, _, pool) = try market(for: .qb, buyers: 2)
        var baseline = start
        try baseline.resolveMarketRound()
        let signing = try XCTUnwrap(baseline.market?.lastBiddingRound?.entries.first { $0.signing?.previousTarget == pool[0].id })
        let user = try XCTUnwrap(start.userClub)
        let low = try Deal(annual: 750, years: 3, guaranteed: 0, shape: .even)

        for funded in [true, false] {
            var game = start
            game.market?.dead[user] = []
            game.clubs[user].players.removeAll { $0.position == .qb }
            try game.makeOffer(to: signing.id, deal: low)
            if !funded { game.market?.dead[user] = Array(repeating: LeagueMarket.standardCap, count: 4) }
            try game.resolveMarketRound()
            let round = try XCTUnwrap(game.market?.lastBiddingRound)
            let entry = try XCTUnwrap(round.entries.first { $0.id == signing.id })
            let won = try XCTUnwrap(entry.signing)
            XCTAssertEqual(won.club, signing.signing?.club)
            XCTAssertEqual(won.bidders, 1)
            XCTAssertEqual(won.roundBidders, funded ? 2 : 1)
            XCTAssertEqual(entry.bid?.outcome, funded ? .elsewhere : .cap)
            XCTAssertEqual(entry.report(clubs: game.clubs, showBid: true).first?.contains("Your earlier offer fell short"), funded)
            XCTAssertNil(entry.bid?.personalResponse)
            XCTAssertTrue(entry.report(clubs: game.clubs, showBid: true).last?.contains("Final offers · ") == true)
            XCTAssertEqual(won.bidderSummary, funded ? "2 clubs bid this round · 1 at signing" : "1 club bid this round")
            XCTAssertFalse(funded && won.reason.contains("only cap-backed offer"))
            XCTAssertEqual(round.contestedCount, funded ? 2 : 1)
        }
    }

    func testPrivateOfferComparisonAndLegacyRoundKeepTheLeagueSigningIntact() throws {
        let (game, rivals, players) = try market(for: .wr, buyers: 2)
        let player = players[0]
        let own = try Deal(annual: 6_000, years: 3, guaranteed: 15_000, shape: .even)
        let winning = try Deal(annual: 8_311, years: 2, guaranteed: 11_469, shape: .even)
        let publicReason = "The $11.47M guarantee gave this offer its strongest advantage."
        let signing = SigningReport(year: 2026, week: 23, club: rivals[0], bidders: 3, terms: winning, reason: publicReason)
        let bid = SpringBid(terms: own, outcome: .elsewhere, counter: nil, interestedClub: nil)
        var entry = SpringMarketEntry(player: player, signing: signing, bid: bid)
        let decoder = JSONDecoder()
        let legacy = try decoder.decode(SpringMarketEntry.self, from: JSONEncoder().encode(entry))
        XCTAssertTrue(legacy.report(clubs: game.clubs, showBid: true).last?.contains("Final offers · " + publicReason) == true)
        var personal = bid
        personal.personalResponse = "Your offer fell short of his terms for this job."
        entry = SpringMarketEntry(player: player, signing: signing, bid: personal)
        let saved = try decoder.decode(SpringMarketEntry.self, from: JSONEncoder().encode(entry))
        let ownReport = saved.report(clubs: game.clubs, showBid: true)
        XCTAssertTrue(ownReport[0].contains("$15.00M guaranteed"))
        XCTAssertTrue(ownReport[1].contains("$11.47M guaranteed"))
        XCTAssertTrue(ownReport[2].hasSuffix("Your offer fell short of his terms for this job."))
        let leagueReport = saved.report(clubs: game.clubs, showBid: false)
        XCTAssertEqual(leagueReport.count, 2)
        XCTAssertTrue(leagueReport.last?.hasSuffix(publicReason) == true)
        XCTAssertFalse(leagueReport.joined().contains("Your offer"))
    }

    func testBothTackleJobsCanBeFilledInTheSameRound() throws {
        var (game, buyers, pool) = try market(for: .ot, buyers: 1)
        try game.resolveMarketRound()
        let market = try XCTUnwrap(game.market)
        let tackles = game.clubs[buyers[0]].depth(at: .ot)
        XCTAssertEqual(tackles.count, 2)
        XCTAssertEqual(market.freeAgents.count, pool.count - 2)
        XCTAssertTrue(tackles.allSatisfy { market.signings?[$0.id]?.club == buyers[0] })
    }

    func testNextChoiceMustStillBeUnsignedAndAffordableEveryYear() throws {
        let expensive = try Deal(annual: 12_000, years: 2, guaranteed: 15_000, shape: .back)
        let affordable = try Deal(annual: 6_000, years: 1, guaranteed: 4_000, shape: .even)
        let bids = [expensive, affordable, affordable].enumerated().map {
            MarketOffer(playerID: $0.offset + 1, clubID: 8, deal: $0.element)
        }
        var search = RivalMarketSearch(club: 8, position: .cb, candidates: bids, openings: 1)
        XCTAssertEqual(search.nextOffers(signed: [2], room: [20_000, 8_000]).map(\.offer.playerID), [3])
        XCTAssertFalse(search.active)
    }

    func testTwoReplacementsKeepDistinctEarlierTargets() throws {
        let deal = try Deal(annual: 7_000, years: 1, guaranteed: 3_000, shape: .even)
        let offers = [140, 141, 142].map { MarketOffer(playerID: $0, clubID: 9, deal: deal) }
        var search = RivalMarketSearch(club: 9, position: .ot, candidates: offers, openings: 2)
        search.lostBids = [(41, 4), (63, 7)]
        let next = search.nextOffers(signed: [140], room: [7_000])
        XCTAssertEqual(next.map(\.offer.playerID), [141, 142])
        XCTAssertEqual(next.compactMap { $0.after?.player }, [41, 63])
        XCTAssertTrue(search.lostBids.isEmpty)
    }

    func testClubWithAFullUnitPassesOnWeakerCampCompetition() throws {
        var (game, buyers, pool) = try market(for: .p, buyers: 1)
        var veteran = game.clubs[game.userClub!].depth(at: .p)[0]
        game.clubs[game.userClub!].players.removeAll { $0.id == veteran.id }
        veteran.skills = Skills(power: 99, speed: 99, technique: 99, awareness: 99, hands: 99, stamina: 99)
        game.clubs[buyers[0]].players.append(veteran)
        game.market?.freeAgents = Array(pool.dropFirst())
        try game.resolveMarketRound()
        XCTAssertEqual(game.clubs[buyers[0]].depth(at: .p).map(\.id), [veteran.id])
        XCTAssertEqual(game.market?.freeAgents.count, pool.count - 1)
        XCTAssertEqual(game.market?.lastBiddingRound?.entries, [])
    }

    func testSpringReportPreservesPriorityAndWithdrawnFallbackThroughSaveAndDraft() throws {
        var (game, _, pool) = try market(for: .wr, buyers: 0)
        let gm = try XCTUnwrap(game.userClub)
        game.market?.dead[gm] = []
        game.market?.newsYear = game.year + 1
        let high = try Deal(annual: 36_000, years: 2, guaranteed: 66_000, shape: .back)
        let backup = try Deal(annual: 16_000, years: 1, guaranteed: 16_000, shape: .even)
        try game.makeOffer(to: pool[2].id, deal: backup, fallback: true)
        try game.makeOffer(to: pool[0].id, deal: high)
        game.prioritizeOffer(to: pool[0].id)
        try game.resolveMarketRound()
        let report = try XCTUnwrap(game.market?.lastBiddingRound)
        XCTAssertEqual(report.entries.map(\.id), [pool[0].id, pool[2].id])
        XCTAssertEqual(report.entries.map { $0.bid?.outcome }, [.signed, .fallback])
        XCTAssertEqual(report.entries.first?.signing?.terms, high)
        XCTAssertEqual(report.entries.last?.bid?.terms, backup)
        XCTAssertNil(report.entries.last?.signing)
        XCTAssertTrue(report.entries[0].report(clubs: game.clubs, showBid: true).joined().contains("$66.00M guaranteed"))
        try game.beginDraft()
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        try CareerDisk(directory: directory).save(game)
        let restored = try CareerDisk(directory: directory).load(game.id)
        XCTAssertEqual(restored.market?.phase, .draft)
        XCTAssertEqual(restored.market?.lastBiddingRound, report)
    }

    func testShortDealCanWinOnPayOrOnAnotherPayday() throws {
        let club = Career(seed: 508).clubs[3]
        var player = club.depth(at: .qb)[0]
        let value = Valuation(estimate: 25_000, projectedGrade: 82, expectedRole: 1, fit: "", evidence: "")
        let one = try Deal(annual: 20_000, years: 1, guaranteed: 0, shape: .even)
        let lower = try Deal(annual: 12_000, years: 3, guaranteed: 8_000, shape: .even)
        player.age = 33
        let immediate = Evaluation.assess(one, for: player, club: club, value: value)
        let rival = Evaluation.assess(lower, for: player, club: club, value: value)
        XCTAssertGreaterThan(immediate.total, rival.total)
        XCTAssertEqual(immediate.nextContract, 0)
        XCTAssertTrue(immediate.signingReason(over: rival, deal: one, other: lower).contains("pay per season"))
        player.age = 25
        let three = try Deal(annual: 20_000, years: 3, guaranteed: 0, shape: .even)
        let early = Evaluation.assess(one, for: player, club: club, value: value)
        let longer = Evaluation.assess(three, for: player, club: club, value: value)
        XCTAssertGreaterThan(early.total, longer.total)
        XCTAssertTrue(early.signingReason(over: longer, deal: one, other: three).contains("next contract"))
    }

    func testEarlierNegotiationOnlyExplainsTheChoiceWhenItsTermAdvantageChangesTheWinner() throws {
        let one = try Deal(annual: 18_759, years: 1, guaranteed: 8_816, shape: .even)
        let three = try Deal(annual: 19_200, years: 3, guaranteed: 25_920, shape: .even)
        let receiver = OfferAppeal(pay: 18_759, security: 344, role: 1_228, futureOpportunity: 866)
        let rival = OfferAppeal(pay: 17_178, security: 1_011, role: 2_180, futureOpportunity: 0)
        XCTAssertGreaterThan(receiver.total, rival.total)
        XCTAssertLessThan(receiver.total - receiver.nextContract, rival.total)
        XCTAssertEqual(receiver.signingReason(over: rival, deal: one, other: three),
                       "He chose the 1-year offer over 3 years to negotiate his next contract sooner.")

        let two = try Deal(annual: 19_200, years: 2, guaranteed: 20_000, shape: .even)
        XCTAssertGreaterThan(receiver.total - receiver.nextContract / 2, rival.total)
        XCTAssertTrue(receiver.signingReason(over: rival, deal: one, other: two).contains("pay per season"))
        let bridge = try Deal(annual: 18_759, years: 2, guaranteed: 8_816, shape: .even)
        let four = try Deal(annual: 19_200, years: 4, guaranteed: 25_920, shape: .even)
        XCTAssertEqual(receiver.signingReason(over: rival, deal: bridge, other: four),
                       "He chose the 2-year offer over 4 years to negotiate his next contract sooner.")
        let capped = OfferAppeal(pay: 18_759, security: 344, role: 1_228, futureOpportunity: 40_000)
        let cappedRival = OfferAppeal(pay: 18_000, security: 300, role: 1_200, futureOpportunity: 40_000)
        XCTAssertTrue(capped.signingReason(over: cappedRival, deal: one, other: two).contains("pay per season"))
    }

    func testEarlyReserveOfferCompetesWithFundedStartingInterest() throws {
        var spring = Career(seed: 6026)
        let user = spring.openings[0]
        let buyer = 26
        try spring.acceptJob(user)
        var market = try XCTUnwrap(spring.market)
        market.phase = .freeAgency
        market.round = 1
        market.contracts = [:]
        spring.draft = nil
        for id in spring.clubs.indices where id != user && id != buyer {
            market.dead[id] = Array(repeating: market.cap, count: 4)
        }
        // Five more urgent starting jobs delay this club's QB bid until the next round.
        let positions: [Position] = [.wr, .wr, .ot, .ot, .edge, .cb, .qb]
        spring.clubs[buyer].players.removeAll { positions.contains($0.position) }
        var pool: [Athlete] = []
        func skills(_ value: Double) -> Skills {
            Skills(power: value, speed: value, technique: value, awareness: value, hands: value, stamina: value)
        }
        for position in positions {
            var player = try XCTUnwrap(market.freeAgents.first { free in
                free.position == position && !pool.contains { $0.id == free.id }
            })
            player.skills = skills(position == .qb ? 74 : 96)
            player.age = 28
            pool.append(player)
        }
        for i in spring.clubs[user].players.indices where spring.clubs[user].players[i].position == .qb {
            spring.clubs[user].players[i].skills = skills(99)
        }
        market.freeAgents = pool
        spring.market = market
        let qb = try XCTUnwrap(pool.first { $0.position == .qb })
        let value = spring.agentEvaluation(of: qb, for: user)
        XCTAssertLessThan(value.expectedRole, 0.6)
        XCTAssertGreaterThanOrEqual(spring.evaluation(of: qb, for: buyer).expectedRole, 0.8)
        let low = try XCTUnwrap(Evaluation.leastExpensiveTerms(upTo: value.estimate * 2, terms: { annual in
            try! Deal(annual: annual, years: 1, guaranteed: annual, shape: .even)
        }, accepted: { terms in
            Evaluation.appeal(of: terms, to: qb, club: spring.clubs[user], value: value) >= market.acceptanceTarget(for: value)
        }))
        var forecast = spring
        let priority = pool.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
        let plan = try forecast.rivalMarketPlan(in: market, priority: priority, user: user, limit: 90)
        let searches = plan.searches.filter { $0.club == buyer }
        XCTAssertEqual(searches.reduce(0) { $0 + $1.openings }, 5)
        XCTAssertFalse(searches.contains { $0.position == .qb })
        let rival = try XCTUnwrap(plan.inquiries[qb.id]?.first { $0.clubID == buyer })
        XCTAssertGreaterThan(rival.deal.originalAnnual, low.originalAnnual)
        var live = spring
        try live.makeOffer(to: qb.id, deal: low)
        try live.resolveMarketRound()
        let entry = try XCTUnwrap(live.market?.lastBiddingRound?.entries.first { $0.id == qb.id })
        let inquiry = try XCTUnwrap(entry.bid?.interestedClub)
        XCTAssertEqual(entry.bid?.outcome, .waiting)
        XCTAssertEqual(inquiry, buyer)
        XCTAssertTrue(entry.canRevisitInterest(in: live.market))
        XCTAssertEqual(entry.report(clubs: live.clubs, showBid: true).first, "Starting-role inquiry · \(live.clubs[inquiry].name)")
        XCTAssertEqual(entry.report(clubs: live.clubs, showBid: false), [])
        XCTAssertNil(entry.signing)
        XCTAssertNil(live.market?.contracts[qb.id])
        for _ in 2...6 where live.market?.signings?[qb.id] == nil {
            try live.resolveMarketRound()
        }
        let eventual = try XCTUnwrap(live.market?.signings?[qb.id])
        XCTAssertEqual(eventual.club, buyer)
        XCTAssertGreaterThan(eventual.terms.originalAnnual, low.originalAnnual)
        XCTAssertFalse(entry.canRevisitInterest(in: live.market))

        var secure = spring
        let strong = try Deal(annual: rival.deal.originalAnnual * 2, years: 3, guaranteed: rival.deal.originalAnnual * 5, shape: .even)
        try secure.makeOffer(to: qb.id, deal: strong)
        try secure.resolveMarketRound()
        XCTAssertEqual(secure.market?.contracts[qb.id], strong)
        XCTAssertEqual(secure.market?.signings?[qb.id]?.club, user)

        var quiet = spring
        let cap = try XCTUnwrap(quiet.market?.cap)
        for rival in quiet.clubs.indices where rival != user {
            quiet.market?.dead[rival] = Array(repeating: cap, count: 4)
        }
        try quiet.makeOffer(to: qb.id, deal: low)
        try quiet.resolveMarketRound()
        XCTAssertEqual(quiet.market?.contracts[qb.id], low)
        XCTAssertEqual(quiet.market?.signings?[qb.id]?.club, user)
    }
}
