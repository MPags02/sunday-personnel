import XCTest
@testable import PersonnelCore

final class TradeArrivalTests: XCTestCase {
    private func completed(incomingCall: Bool = false) throws -> (Career, Int, Int, [Int]) {
        var game = Career(seed: 74123)
        // Openings shift with every engine change. Keep the club this example was built around.
        game.openings = [23]
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        let partner = 17
        let arrival = try XCTUnwrap(game.clubs[partner].depth(at: .edge).first)
        let outgoing = try XCTUnwrap(game.clubs[user].depth(at: .edge).last)
        let remaining = game.clubs[user].depth(at: .edge).map(\.id).filter { $0 != outgoing.id }
        let pick = try XCTUnwrap(game.availablePicks(user).first { $0.original == user && $0.round == 1 })
        let give = TradeAssets(players: [outgoing.id], picks: [pick.id])
        let get = TradeAssets(players: [arrival.id])
        let trade = TradeProposal(id: 71, buyer: incomingCall ? partner : user, seller: incomingCall ? user : partner,
            offered: incomingCall ? get : give, wanted: incomingCall ? give : get, year: game.year, week: game.week)
        if incomingCall { game.tradeInbox = [trade] }
        XCTAssertEqual(game.tradeArrivalSlots(trade, for: user), [arrival.id: "EDGE\(remaining.count + 1)"])
        try game.submitTrade(trade)
        XCTAssertEqual(game.clubs[user].depth(at: .edge).map(\.id), remaining + [arrival.id])
        XCTAssertEqual(game.recentTradeArrivals.map(\.id), [arrival.id])
        return (game, user, arrival.id, remaining)
    }

    func testTradeCanBeKeptAsFiledOrPlacedAheadOfNamedIncumbentAfterReopen() throws {
        for incomingCall in [false, true] {
            let (original, user, arrival, retained) = try completed(incomingCall: incomingCall)
            var game = try PropertyListDecoder().decode(Career.self, from: PropertyListEncoder().encode(original))
            let depth = try XCTUnwrap(game.tradeDepth(for: arrival))
            let move = try XCTUnwrap(depth.placement)
            let incumbent = try XCTUnwrap(game.clubs[user].players.first { $0.id == retained.first })
            XCTAssertEqual(depth.current, "Current depth · EDGE\(retained.count + 1)")
            XCTAssertEqual(move.action, "Move to EDGE1 ahead of \(incumbent.name)")
            try game.placeTradeArrival(arrival, placementKey: move.key)
            XCTAssertEqual(game.clubs[user].depth(at: .edge).map(\.id), [arrival] + retained)
            XCTAssertEqual(game.market?.contracts, original.market?.contracts)
            XCTAssertEqual(game.pickRights, original.pickRights)
            XCTAssertNil(game.tradeDepth(for: arrival)?.placement)
            XCTAssertThrowsError(try game.placeTradeArrival(arrival, placementKey: move.key))
        }
    }

    func testChangedOrderInjuryAndOldReceiptsCannotMovePlayers() throws {
        let (original, club, arrival, retained) = try completed()
        let key = try XCTUnwrap(original.tradeDepth(for: arrival)?.placement?.key)
        var game = original
        game.clubs[club].move(retained[1], to: 0)
        XCTAssertThrowsError(try game.placeTradeArrival(arrival, placementKey: key))
        game = original
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == arrival })
        game.clubs[club].players[index].weeksOut = 2
        XCTAssertNil(game.tradeDepth(for: arrival)?.placement)
        XCTAssertTrue(game.tradeDepth(for: arrival)?.current.contains("Out 2 wk") == true)
        game.clubs[club].players.remove(at: index)
        XCTAssertTrue(game.recentTradeArrivals.isEmpty)
        game = original
        game.week += 1
        XCTAssertThrowsError(try game.placeTradeArrival(arrival, placementKey: key))
        game = original
        game.userClub = nil
        game.openings = [club]
        try game.acceptJob(club)
        XCTAssertTrue(game.recentTradeArrivals.isEmpty)
        let oldSave = try PropertyListEncoder().encode(game)
        XCTAssertNil(try PropertyListDecoder().decode(Career.self, from: oldSave).lastTradeArrival)
    }

    func testTwoArrivalsGetSeparateSlotsAndALaterPickSwapClearsTheDesk() throws {
        var game = Career(seed: 74123)
        // Openings shift with every engine change. Keep the club this example was built around.
        game.openings = [23]
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        let partner = 17
        let incumbents = game.clubs[user].depth(at: .edge)
        let arrivals = Array(game.clubs[partner].depth(at: .edge).prefix(2))
        for player in arrivals {
            game.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
        }
        let replacements = incumbents.suffix(2)
        let picks = game.availablePicks(user).filter { $0.round == 1 && $0.original == user }
        let package = TradeProposal(id: 72, buyer: user, seller: partner,
            offered: TradeAssets(players: replacements.map(\.id), picks: picks.map(\.id)),
            wanted: TradeAssets(players: arrivals.reversed().map(\.id)), year: game.year, week: game.week)
        let preview = game.tradeArrivalSlots(package, for: user)
        try game.submitTrade(package)
        for player in arrivals {
            let slot = try XCTUnwrap(preview[player.id])
            XCTAssertEqual(game.tradeDepth(for: player.id)?.current, "Current depth · \(slot)")
        }
        let prior = try XCTUnwrap(game.tradeDepth(for: arrivals[0].id)?.placement)
        let give = try XCTUnwrap(game.availablePicks(user).first { $0.round == 2 })
        let get = try XCTUnwrap(game.availablePicks(partner).first { $0.round == 7 })
        let swap = TradeProposal(id: 73, buyer: user, seller: partner,
            offered: TradeAssets(picks: [give.id]), wanted: TradeAssets(picks: [get.id]),
            year: game.year, week: game.week)
        XCTAssertTrue(game.tradeArrivalSlots(swap, for: user).isEmpty)
        try game.submitTrade(swap)
        XCTAssertTrue(game.recentTradeArrivals.isEmpty)
        XCTAssertThrowsError(try game.placeTradeArrival(arrivals[0].id, placementKey: prior.key))
    }
}
