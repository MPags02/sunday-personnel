import XCTest
@testable import PersonnelCore

final class DraftClockMarketTests: XCTestCase {
    /// A first round with the seller on the clock at #9 and the buyer's next turn at #21.
    private struct Room {
        var game: Career
        let seller, buyer: Int
        let pool: [Prospect]
        let current, back, extra: PickRight
        let fillers: [Int]
    }

    private func makeRoom(user: Bool = false) throws -> Room {
        var game = Career(seed: 92_741)
        let seller = game.openings[0]
        try game.acceptJob(seller)
        game.staffOffice?.secureJob = true
        if !user { game.userClub = nil }
        let buyer = game.clubs.indices.first { $0 != seller }!
        let fillers = game.clubs.indices.filter { $0 != seller && $0 != buyer }
        var board = try XCTUnwrap(game.draft)
        var sequence = Array(fillers)
        sequence.insert(seller, at: 8)
        sequence.insert(buyer, at: 20)
        board.order = sequence.map { PickRight(year: board.year, round: 1, original: $0, owner: $0) }
        board.cursor = 8
        let nextYear = game.clubs.indices.map { PickRight(year: board.year + 1, round: 1, original: $0, owner: $0) }
        game.pickRights = board.order + nextYear
        game.market?.phase = .draft
        game.draft = board
        let pool = board.board.sorted { ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id) }
        return Room(game: game, seller: seller, buyer: buyer, pool: pool, current: board.order[8], back: board.order[20],
                    extra: nextYear[buyer], fillers: fillers)
    }

    func testClockPricesMatchIndividualQuotesForSettledAndForecastRights() throws {
        var room = try makeRoom()
        var draft = try XCTUnwrap(room.game.draft)
        let compensatory = PickRight(year: draft.year, round: 1, original: room.seller, owner: room.buyer, compensatory: 1)
        let unlisted = PickRight(year: draft.year, round: 2, original: room.seller, owner: room.buyer)
        let distant = PickRight(year: draft.year + 2, round: 5, original: room.buyer, owner: room.seller)
        draft.order.append(compensatory)
        draft.order.append(compensatory)
        room.game.draft = draft
        room.game.pickRights?.append(contentsOf: [compensatory, unlisted, distant, distant])
        room.game.schedule = [
            Fixture(id: 1, week: 1, home: room.buyer, away: room.seller, homeScore: 24, awayScore: 10),
            Fixture(id: 2, week: 2, home: room.seller, away: room.buyer, homeScore: 17, awayScore: 17),
            Fixture(id: 3, week: 3, home: room.seller, away: room.buyer, homeScore: nil, awayScore: nil),
            Fixture(id: 4, week: 4, home: room.seller, away: room.buyer, homeScore: 10, awayScore: nil),
            Fixture(id: 5, week: 19, home: room.seller, away: room.buyer, homeScore: 31, awayScore: 6)
        ]
        let rights = try XCTUnwrap(room.game.pickRights)
        let singlePrices = Dictionary(rights.map { ($0.id, room.game.livePickPrice($0).bitPattern) },
                                      uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(DraftClockMarket(game: room.game).prices.mapValues { $0.bitPattern }, singlePrices)
        XCTAssertEqual(room.game.knownDraftSlot(compensatory)?.slot, draft.order.count - 1)
        XCTAssertNil(room.game.knownDraftSlot(unlisted))

        draft.order = []
        room.game.draft = draft
        let legacyPrices = Dictionary(rights.map { ($0.id, room.game.livePickPrice($0).bitPattern) },
                                      uniquingKeysWith: { first, _ in first })
        XCTAssertEqual(DraftClockMarket(game: room.game).prices.mapValues { $0.bitPattern }, legacyPrices)
    }

    /// Every club reads the class in public order, half a point apart. The buyer sees one clear star.
    private func desk(_ room: Room, buyerStar: Double? = 90, sellerStar: Double? = nil, sellerSleeper: Double? = nil) -> DraftClockMarket {
        // The buyer's and a star-seeking seller's boards fall off far faster than the league's after their star.
        var desk = DraftClockMarket(game: room.game)
        let league = Dictionary(uniqueKeysWithValues: room.pool.enumerated().map { ($0.element.id, 70 - Double($0.offset) * 0.5) })
        for club in room.game.clubs.indices { desk.rooms[club] = league }
        if let buyerStar {
            var buyer = Dictionary(uniqueKeysWithValues: room.pool.enumerated().map { ($0.element.id, 40 - Double($0.offset) * 0.5) })
            buyer[room.pool[0].id] = buyerStar
            desk.rooms[room.buyer] = buyer
        }
        if let sellerStar {
            var seller = Dictionary(uniqueKeysWithValues: room.pool.enumerated().map { ($0.element.id, 40 - Double($0.offset) * 0.5) })
            seller[room.pool[0].id] = sellerStar
            desk.rooms[room.seller] = seller
        }
        if let sellerSleeper { desk.rooms[room.seller]?[room.pool[14].id] = sellerSleeper }
        return desk
    }

    func testABuyerMovesUpForAPlayerLikelyGoneAndASellerKeepsItsOwnTarget() throws {
        var room = try makeRoom()
        let board = try XCTUnwrap(room.game.draft)
        var calls = desk(room, sellerSleeper: 80)
        let offer = try XCTUnwrap(calls.offer(for: room.game, draft: board))
        XCTAssertEqual(offer.buyer, room.buyer)
        XCTAssertEqual(offer.seller, room.seller)
        XCTAssertEqual(offer.target, room.pool[0].id)
        XCTAssertEqual(offer.offered, [room.back.id, room.extra.id])
        XCTAssertEqual(offer.slot, 9)
        // The chart is even or better for the seller.
        let review = try room.game.assess(room.game.proposal(for: offer))
        XCTAssertTrue(review.acceptable && review.feasible)

        // A seller that wants the same player and has no good fallback stands pat.
        calls = desk(room, sellerStar: 95)
        XCTAssertNil(calls.offer(for: room.game, draft: board))
        // A buyer whose board falls off no faster than the league's does not pay to move.
        calls = desk(room, buyerStar: nil)
        XCTAssertNil(calls.offer(for: room.game, draft: board))
        // A player the public board ranks low is not at risk, so the buyer waits.
        calls = desk(room, sellerSleeper: 80)
        calls.rooms[room.buyer]?[room.pool[0].id] = 50
        calls.rooms[room.buyer]?[room.pool[25].id] = 90
        XCTAssertNil(calls.offer(for: room.game, draft: board))

        try room.game.settleDraftClockBid(offer)
        let chosen = try XCTUnwrap(room.game.draft?.selected.last)
        XCTAssertEqual(chosen.id, room.pool[0].id)
        XCTAssertEqual(chosen.teamID, room.buyer)
        XCTAssertEqual(chosen.draftSlot, 9)
        XCTAssertEqual(room.game.draft?.cursor, 9)
        XCTAssertEqual(Set(room.game.availablePicks(room.seller).map(\.id)).intersection(offer.offered).count, 2)
        XCTAssertEqual(room.game.draft?.order[20].owner, room.seller)
        XCTAssertEqual(room.game.draft?.clockTransactions, [offer])
        // Without a GM club involved, the note names both clubs. A pick in this draft is named by its slot.
        XCTAssertEqual(chosen.draftTradeNote, "\(room.game.clubs[room.buyer].name) gave #21 + \(room.extra.year)\u{00A0}round\u{00A0}1 to "
                       + "\(room.game.clubs[room.seller].name) for #9.")
    }

    func testDayThreeDealCanCrossRoundsAndIncludeAFuturePick() throws {
        let fixture = try makeRoom()
        var room = fixture
        var board = try XCTUnwrap(room.game.draft)
        let sequence = board.order.map(\.owner)
        board.order = (1...7).flatMap { round in
            sequence.map { PickRight(year: board.year, round: round, original: $0, owner: $0) }
        }
        board.cursor = 4 * 32 + 8
        board.usesSlotPricing = true
        let targetSlot = 5 * 32 + 20
        let back = PickRight(year: board.year, round: 6, original: fixture.buyer, owner: fixture.buyer)
        XCTAssertEqual(board.order[targetSlot], back)
        for index in board.order.indices where board.order[index].owner == fixture.buyer && board.order[index].id != back.id {
            board.order[index].owner = fixture.fillers[0]
        }
        let future = (4...7).map { PickRight(year: board.year + 1, round: $0, original: fixture.buyer, owner: fixture.buyer) }
        room.game.draft = board
        room.game.pickRights = board.order + future
        var calls = desk(room)
        calls.rooms[fixture.seller]?[fixture.pool[58].id] = 85
        let bid = try XCTUnwrap(calls.offer(for: room.game, draft: board))
        XCTAssertEqual(bid.slot, 137)
        XCTAssertEqual(bid.buyer, fixture.buyer)
        XCTAssertEqual(bid.offered.first, back.id)
        XCTAssertTrue(bid.offered.dropFirst().allSatisfy(Set(future.map(\.id)).contains))
        XCTAssertTrue(room.game.draftTradeFits(bid, draft: board, user: nil))

        try room.game.settleDraftClockBid(bid)
        XCTAssertEqual(room.game.draft?.selected.last?.teamID, fixture.buyer)
        XCTAssertTrue(room.game.availablePicks(fixture.seller).contains { $0.id == back.id })
    }

    func testARivalTradeKeepsTheSharedRandomStreamInStep() throws {
        var room = try makeRoom(user: true)
        // The GM picks last in the round, so the draft stops there before camp.
        let user = room.seller
        var board = try XCTUnwrap(room.game.draft)
        let order = board.order.filter { $0.owner != user } + board.order.filter { $0.owner == user }
        board.order = order
        board.cursor = 0
        room.game.draft = board
        room.game.pickRights = order + room.game.clubs.indices.map { PickRight(year: board.year + 1, round: 1, original: $0, owner: $0) }
        let seller = order[0].owner
        let buyer = order[12].owner
        var calls = DraftClockMarket(game: room.game)
        let league = Dictionary(uniqueKeysWithValues: room.pool.enumerated().map { ($0.element.id, 70 - Double($0.offset) * 0.5) })
        for club in room.game.clubs.indices { calls.rooms[club] = league }
        var star = Dictionary(uniqueKeysWithValues: room.pool.enumerated().map { ($0.element.id, 40 - Double($0.offset) * 0.5) })
        star[room.pool[0].id] = 90
        calls.rooms[buyer] = star
        calls.rooms[seller]?[room.pool[20].id] = 80

        var traded = room.game
        try traded.advanceDraft(calls: calls)
        XCTAssertEqual(traded.draft?.clockTransactions?.first?.slot, 1)
        XCTAssertEqual(traded.draft?.clockTransactions?.first?.buyer, buyer)
        XCTAssertEqual(traded.draft?.selected.first?.teamID, buyer)

        var kept = room.game
        kept.draft?.lastTradedSlot = 1
        try kept.advanceDraft(calls: calls)
        XCTAssertEqual(kept.draft?.selected.first?.teamID, seller)
        XCTAssertEqual(traded.draft?.cursor, kept.draft?.cursor)
        XCTAssertEqual(traded.draft?.onClock?.owner, user)
        XCTAssertEqual(traded.random, kept.random)
    }

    func testTheGMDecidesAStandingOfferAcrossReloadAndItExpiresWhenTheClockMoves() throws {
        var room = try makeRoom(user: true)
        let bid = DraftClockBid(slot: 9, buyer: room.buyer, seller: room.seller, offered: [room.back.id, room.extra.id],
                                currentRight: room.current.id, target: room.pool[0].id)
        room.game.draft?.clockOffer = bid
        room.game.draft?.clockCheckedSlot = 9
        let data = try PropertyListEncoder().encode(room.game)
        var accepted = try PropertyListDecoder().decode(Career.self, from: data)
        XCTAssertEqual(accepted.currentClockBid, bid)
        // The offer's title names the caller, so the line under it lists only the rights: this draft's pick by slot,
        // a later pick with its year.
        // Each right, and "pick #9", stays together on one line.
        XCTAssertEqual(accepted.draftBidSummary(bid), "#21 + \(room.extra.year)\u{00A0}round\u{00A0}1 for\u{00A0}pick\u{00A0}#9")
        XCTAssertNil(accepted.latestDraftTradeNote(for: room.seller))
        XCTAssertNotNil(accepted.draftBidWait(bid))
        XCTAssertThrowsError(try accepted.acceptDraftClockBid("wrong slot"))
        XCTAssertEqual(accepted.draft, room.game.draft)

        // Keeping the pick leaves the GM on the clock with his own right, and no new call arrives for the same turn.
        var kept = room.game
        try kept.declineDraftClockBid(bid.key)
        try kept.advanceDraft()
        XCTAssertNil(kept.currentClockBid)
        XCTAssertNil(kept.draft?.clockOffer)
        XCTAssertEqual(kept.draft?.cursor, 8)
        XCTAssertEqual(kept.draft?.onClock?.owner, room.seller)
        XCTAssertEqual(kept.availablePicks(room.seller).map(\.id), room.game.availablePicks(room.seller).map(\.id))

        // Selecting a player ends the offer. Its terms cannot be taken later.
        var picked = room.game
        let other = try XCTUnwrap(room.pool.dropFirst().first)
        try picked.chooseProspect(other.id)
        XCTAssertNil(picked.draft?.clockOffer)
        XCTAssertThrowsError(try picked.acceptDraftClockBid(bid.key))
        XCTAssertEqual(picked.draft?.selected.first?.teamID, room.seller)

        try accepted.acceptDraftClockBid(bid.key)
        XCTAssertEqual(accepted.draft?.selected.first { $0.draftSlot == 9 }?.id, room.pool[0].id)
        XCTAssertEqual(accepted.draft?.selected.first { $0.draftSlot == 9 }?.teamID, room.buyer)
        XCTAssertEqual(accepted.draft?.clockTransactions?.count, 1)
        XCTAssertEqual(accepted.draft?.order[20].owner, room.seller)
        XCTAssertThrowsError(try accepted.acceptDraftClockBid(bid.key))
        // The GM reads his own trade from his side, on the player's report and in the pick header.
        let note = "You traded #9 to \(accepted.clubs[room.buyer].name) for #21 + \(room.extra.year)\u{00A0}round\u{00A0}1."
        XCTAssertEqual(accepted.draft?.selected.first { $0.draftSlot == 9 }?.draftTradeNote, note)
        XCTAssertEqual(accepted.latestDraftTradeNote(for: room.seller), note)
        XCTAssertNil(accepted.latestDraftTradeNote(for: room.fillers[0]))
    }

    func testBuildingAnAlreadyOfferedExchangeKeepsTheOfferedTerms() throws {
        var room = try makeRoom(user: true)
        let bid = DraftClockBid(slot: 9, buyer: room.buyer, seller: room.seller, offered: [room.back.id, room.extra.id],
                                currentRight: room.current.id, target: room.pool[0].id)
        room.game.draft?.clockOffer = bid
        room.game.draft?.clockCheckedSlot = 9
        var direct = room.game
        try direct.acceptDraftClockBid(bid.key)
        var rebuilt = TradeProposal(id: 0, buyer: room.seller, seller: room.buyer, offered: TradeAssets(picks: [room.current.id]),
                                    wanted: TradeAssets(picks: Array(bid.offered.reversed())), year: room.game.year, week: room.game.week)
        XCTAssertTrue(try room.game.assess(rebuilt).acceptable)
        XCTAssertEqual(room.game.matchingClockBid(for: rebuilt), bid)
        rebuilt.wanted.picks.removeLast()
        XCTAssertNil(room.game.matchingClockBid(for: rebuilt))
        rebuilt.wanted.picks = bid.offered
        try room.game.submitTrade(rebuilt)
        XCTAssertEqual(room.game.draft, direct.draft)
        XCTAssertEqual(room.game.pickRights, direct.pickRights)
        XCTAssertEqual(room.game.market?.contracts[bid.target], direct.market?.contracts[bid.target])
    }

    func testADraftSavedBeforeCallsReopensWithoutAnOffer() throws {
        let room = try makeRoom(user: true)
        var legacy = room.game
        legacy.draft?.clockOffer = nil
        legacy.draft?.clockCheckedSlot = nil
        legacy.draft?.clockTransactions = nil
        let data = try PropertyListEncoder().encode(legacy)
        let reopened = try PropertyListDecoder().decode(Career.self, from: data)
        XCTAssertNil(reopened.currentClockBid)
        XCTAssertNil(reopened.draft?.clockTransactions)
        XCTAssertEqual(reopened.draft, legacy.draft)
    }
}
