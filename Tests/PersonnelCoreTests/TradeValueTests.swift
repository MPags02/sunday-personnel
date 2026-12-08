import XCTest
@testable import PersonnelCore

final class TradeValueTests: XCTestCase {
    private func proposal(_ game: Career, _ buyer: Int, _ seller: Int, _ offered: TradeAssets, _ wanted: TradeAssets) -> TradeProposal {
        TradeProposal(id: 0, buyer: buyer, seller: seller, offered: offered, wanted: wanted, year: game.year, week: game.week)
    }

    func testShownPriceAlwaysMatchesTheSellersDecisionThroughTheTradeCalendar() throws {
        var game = Career(seed: 918)
        let user = game.openings[0]
        try game.acceptJob(user)
        var compared = 0, accepted = 0, declined = 0, covered = 0
        for (phase, week) in [(LeaguePhase.season, 1), (.season, 9), (.retention, 23), (.freeAgency, 23), (.draft, 23), (.camp, 23)] {
            game.market?.phase = phase
            game.week = week
            let before = game
            for partner in [(user + 1) % 32, (user + 9) % 32, (user + 20) % 32] {
                let ours = game.clubs[user].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
                let theirs = game.clubs[partner].players.filter { (game.market?.contracts[$0.id]?.years ?? 0) > 0 }
                let picks = game.availablePicks(user), theirPicks = game.availablePicks(partner)
                for i in 0..<12 {
                    let mine = TradeAssets(players: [ours[(i * 5) % ours.count].id], picks: i % 3 == 0 ? [] : [picks[i % picks.count].id])
                    // Most clubs carry one kicker, so losing him also has a replacement cost.
                    let target = i == 0 ? try XCTUnwrap(game.clubs[partner].depth(at: .k).first) : theirs[(i * 4) % theirs.count]
                    let wanted = TradeAssets(players: i % 4 == 3 ? [] : [target.id],
                                             picks: i % 4 == 3 ? [theirPicks[i % theirPicks.count].id] : [])
                    let trade = proposal(game, user, partner, mine, wanted)
                    let review = try game.assess(trade)
                    guard review.feasible else { XCTAssertNil(game.tradePrice(trade)); continue }
                    let price = try XCTUnwrap(game.tradePrice(trade)), values = price.values
                    XCTAssertEqual(values.observer, partner)
                    XCTAssertEqual(price.asking - values.offered, review.difference)
                    XCTAssertEqual(price.shortfall == 0, review.acceptable)
                    XCTAssertEqual(values.offered, mine.players.compactMap { values.players[$0] }.reduce(0, +)
                        + mine.picks.compactMap { values.picks[$0] }.reduce(0, +))
                    XCTAssertEqual(values.wanted, wanted.players.compactMap { values.players[$0] }.reduce(0, +)
                        + wanted.picks.compactMap { values.picks[$0] }.reduce(0, +))
                    for id in mine.players { XCTAssertEqual(values.players[id], game.tradeValue(ofPlayer: id, from: user, for: partner)) }
                    compared += 1
                    if review.acceptable { accepted += 1 } else { declined += 1 }
                    if price.cover > 0 { covered += 1 }
                }
            }
            XCTAssertEqual(game, before, "Reading trade values changed the career.")
        }
        print("Compared \(compared) trades: \(accepted) accepted, \(declined) declined, \(covered) with a missing starter")
        XCTAssertGreaterThan(compared, 100)
        XCTAssertGreaterThan(accepted, 0)
        XCTAssertGreaterThan(declined, 0)
        XCTAssertGreaterThan(covered, 0)
    }

    func testClubsCanValueTheSamePlayerDifferentlyAndEachOpinionIsStable() throws {
        var game = Career(seed: 918)
        let user = game.openings[0], first = (user + 1) % 32, second = (user + 9) % 32
        try game.acceptJob(user)
        var different = 0
        for player in game.clubs[user].players where (game.market?.contracts[player.id]?.years ?? 0) > 0 {
            let one = try XCTUnwrap(game.tradeValue(ofPlayer: player.id, from: user, for: first))
            let two = try XCTUnwrap(game.tradeValue(ofPlayer: player.id, from: user, for: second))
            XCTAssertEqual(one, game.tradeValue(ofPlayer: player.id, from: user, for: first))
            let direct = try game.tradeValue(TradeAssets(players: [player.id]), from: user, for: first)
            XCTAssertEqual(Double(one), direct, accuracy: 0.5)
            if one != two { different += 1 }
        }
        print("\(different) of our players have a different value to the second club")
        XCTAssertGreaterThan(different, 10)
        XCTAssertNil(game.tradeValue(ofPlayer: -1, from: user, for: first))
    }

    func testOneSidedPackageAndIncomingCallUseTheChosenClubsValues() throws {
        var game = Career(seed: 918)
        let user = game.openings[0], rival = (user + 1) % 32
        try game.acceptJob(user)
        let player = try XCTUnwrap(game.clubs[user].players.first { (game.market?.contracts[$0.id]?.years ?? 0) > 0 })
        let pick = try XCTUnwrap(game.availablePicks(rival).first)
        let started = proposal(game, user, rival, TradeAssets(players: [player.id]), TradeAssets())
        let partial = try XCTUnwrap(game.tradeValues(started, for: rival))
        XCTAssertEqual(partial.offered, game.tradeValue(ofPlayer: player.id, from: user, for: rival))
        XCTAssertEqual(partial.wanted, 0)
        XCTAssertNil(game.tradePrice(started))
        // The rival started this call, so its values apply even though our club is the seller.
        let call = proposal(game, rival, user, TradeAssets(picks: [pick.id]), TradeAssets(players: [player.id]))
        let values = try XCTUnwrap(game.tradeValues(call, for: rival))
        XCTAssertEqual(values.observer, rival)
        XCTAssertEqual(values.wanted, game.tradeValue(ofPlayer: player.id, from: user, for: rival))
        XCTAssertEqual(values.offered, values.picks[pick.id])
        XCTAssertNil(game.tradeValues(call, for: (user + 2) % 32))
    }

    func testRivalPickForecastKeepsLiveOwnershipAndExactPackagePrices() throws {
        var game = Career(seed: 571)
        let user = game.openings[0], buyer = (user + 1) % 32, seller = (user + 2) % 32
        try game.acceptJob(user)
        game.market?.phase = .camp
        game.schedule = [
            Fixture(id: 1, week: 1, home: buyer, away: seller, homeScore: 24, awayScore: 17),
            Fixture(id: 2, week: 2, home: seller, away: buyer, homeScore: 20, awayScore: 20),
            Fixture(id: 3, week: 3, home: buyer, away: seller, homeScore: 0, awayScore: nil),
            Fixture(id: 4, week: 4, home: seller, away: buyer, homeScore: nil, awayScore: nil),
            Fixture(id: 5, week: 19, home: buyer, away: seller, homeScore: 6, awayScore: 31)
        ]
        let pricedBeforeTrade = TradePickForecast(schedule: game.schedule)
        let buyerPicks = game.availablePicks(buyer)
        let sellerPicks = game.availablePicks(seller)
        let offered = try XCTUnwrap(buyerPicks.first { $0.year > game.year + 1 && $0.original == buyer })
        let wanted = try XCTUnwrap(sellerPicks.first { $0.year > game.year + 1 && $0.original == seller })
        let trade = proposal(game, buyer, seller, TradeAssets(picks: [offered.id]), TradeAssets(picks: [wanted.id]))
        for right in buyerPicks + sellerPicks {
            XCTAssertEqual(game.expectedPickValue(right).bitPattern,
                           game.expectedPickValue(right, forecast: pricedBeforeTrade).bitPattern)
        }
        XCTAssertEqual(pricedBeforeTrade.winRate(for: buyer), 6.0 / 11.0)
        XCTAssertEqual(pricedBeforeTrade.winRate(for: seller), 5.0 / 11.0)
        XCTAssertEqual(pricedBeforeTrade.winRate(for: user), 0.5)
        XCTAssertEqual(try game.assess(trade), try game.assess(trade, pickForecast: pricedBeforeTrade))

        game.transferAssets(trade)
        XCTAssertThrowsError(try game.assess(trade, pickForecast: pricedBeforeTrade)) { error in
            XCTAssertEqual(error as? TradeError, .ownership)
        }
        let swapped = proposal(game, buyer, seller, trade.wanted, trade.offered)
        XCTAssertEqual(try game.assess(swapped), try game.assess(swapped, pickForecast: pricedBeforeTrade))
        let after = try XCTUnwrap(game.availablePicks(seller).first { $0.id == offered.id })
        XCTAssertEqual(game.expectedPickValue(after, forecast: pricedBeforeTrade).bitPattern,
                       game.expectedPickValue(offered, forecast: pricedBeforeTrade).bitPattern)
    }

    func testPickValuesFollowTheLiveDraftPackage() throws {
        var game = Career(seed: 571)
        let user = game.openings[0], other = (user + 1) % 32
        try game.acceptJob(user)
        let year = game.year + 1
        var order = (0..<224).map { PickRight(year: year, round: 1 + $0 / 32, original: $0 % 32, owner: other) }
        order[65].owner = user
        game.pickRights = order
        game.draft?.order = order
        game.draft?.cursor = 65
        game.market?.phase = .draft
        let empty = proposal(game, user, other, TradeAssets(), TradeAssets())
        let offering = proposal(game, user, other, TradeAssets(picks: [order[65].id]), TradeAssets())
        // Alone, the later pick has its ordinary value. Beside the pick on the clock, it has its live price.
        XCTAssertEqual(game.tradeValue(ofPick: order[81], in: empty), Int(game.expectedPickValue(order[81]).rounded()))
        XCTAssertEqual(game.tradeValue(ofPick: order[81], in: offering), Int(game.livePickPrice(order[81]).rounded()))
        XCTAssertNotEqual(game.tradeValue(ofPick: order[81], in: empty), game.tradeValue(ofPick: order[81], in: offering))
        for wanted in [[order[81].id, order[113].id], [order[81].id, order[107].id]] {
            let swap = proposal(game, user, other, offering.offered, TradeAssets(picks: wanted))
            let review = try game.assess(swap), price = try XCTUnwrap(game.tradePrice(swap))
            XCTAssertEqual(price.values.picks[order[81].id], game.tradeValue(ofPick: order[81], in: offering))
            XCTAssertEqual(price.asking - price.values.offered, review.difference)
            XCTAssertEqual(price.shortfall == 0, review.acceptable)
        }
        game.market?.phase = .season
        game.week = 10
        XCTAssertNil(game.tradePrice(proposal(game, user, other, offering.offered, TradeAssets(picks: [order[81].id]))))
    }
}
