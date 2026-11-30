import XCTest
@testable import PersonnelCore

final class DraftClockMarketTests: XCTestCase {
    private func clock() throws -> (Career, Int, Int, [Prospect], [PickRight]) {
        var game = Career(seed: 92_741)
        let seller = game.openings[0]
        try game.acceptJob(seller)
        let buyer = game.clubs.indices.first { $0 != seller }!
        var board = try XCTUnwrap(game.draft)
        let current = PickRight(year: board.year, round: 1, original: seller, owner: seller)
        let back = PickRight(year: board.year, round: 1, original: buyer, owner: buyer)
        let later = PickRight(year: board.year, round: 2, original: seller, owner: seller)
        let extra = PickRight(year: board.year + 1, round: 2, original: buyer, owner: buyer)
        board.order = [current, back, later]
        game.pickRights = board.order + [extra]
        game.market?.phase = .draft
        game.draft = board
        let pool = board.board.sorted { ($0.publicRank ?? $0.id) < ($1.publicRank ?? $1.id) }
        return (game, seller, buyer, pool, [current, back, extra])
    }

    func testNamedTargetCanPromptADealAndTheSellerCanPreferItsOwnPlayer() throws {
        var (game, seller, buyer, pool, rights) = try clock()
        game.userClub = nil
        let board = try XCTUnwrap(game.draft)
        typealias Value = DraftClockMarket.PlayerValue
        let star = Value(id: pool[0].id, score: 90, uncertainty: 6)
        let other = Value(id: pool[3].id, score: 70, uncertainty: 6)
        var desk = DraftClockMarket(game: game)
        desk.rooms[seller] = [Value(id: pool[4].id, score: 74, uncertainty: 6), other]
        desk.rooms[buyer] = [star, other]
        let offer = try XCTUnwrap(desk.offer(for: game, draft: board))
        XCTAssertEqual(offer.target, star.id)
        XCTAssertEqual(offer.offered, [rights[1].id, rights[2].id])
        desk.rooms[seller] = [star, other]
        XCTAssertNil(desk.offer(for: game, draft: board))
        desk.rooms[seller] = [other]
        desk.rooms[buyer] = [other, star]
        XCTAssertNil(desk.offer(for: game, draft: board))
        try game.settleDraftClockBid(offer)
        XCTAssertEqual(game.draft?.selected.first?.id, star.id)
        XCTAssertEqual(game.draft?.selected.first?.teamID, buyer)
        XCTAssertEqual(game.draft?.cursor, 1)
        XCTAssertEqual(game.availablePicks(seller).filter { offer.offered.contains($0.id) }.count, 2)
        XCTAssertEqual(game.draft?.clockTransactions, [offer])
    }

    func testKeepingAndAcceptingAnOfferAcrossReloadAndAStaleAction() throws {
        var (game, seller, buyer, pool, rights) = try clock()
        let target = pool[0].id
        let bid = DraftClockBid(slot: 1, buyer: buyer, seller: seller, offered: [rights[1].id, rights[2].id],
                                currentRight: rights[0].id, target: target)
        game.draft?.clockOffer = bid
        game.draft?.clockCheckedSlot = 1
        let data = try PropertyListEncoder().encode(game)
        var accepted = try PropertyListDecoder().decode(Career.self, from: data)
        XCTAssertEqual(accepted.currentClockBid, bid)
        XCTAssertThrowsError(try accepted.acceptDraftClockBid("wrong slot"))
        XCTAssertEqual(accepted.draft, game.draft)
        let visits = game.draft?.remainingVisits
        try game.declineDraftClockBid(bid.key)
        try game.advanceDraft()
        XCTAssertNil(game.currentClockBid)
        XCTAssertEqual(game.draft?.cursor, 0)
        XCTAssertEqual(game.draft?.remainingVisits, visits)
        XCTAssertEqual(game.draft?.onClock?.owner, seller)
        try accepted.acceptDraftClockBid(bid.key)
        XCTAssertEqual(accepted.draft?.cursor, 1)
        XCTAssertEqual(accepted.draft?.onClock?.owner, seller)
        XCTAssertEqual(accepted.draft?.selected.first?.id, target)
        XCTAssertEqual(accepted.draft?.selected.first?.teamID, buyer)
        XCTAssertEqual(accepted.draft?.clockTransactions?.count, 1)
        XCTAssertThrowsError(try accepted.acceptDraftClockBid(bid.key))
        XCTAssertNotNil(accepted.draft?.selected.first?.draftTradeNote)
    }

    func testBuildingAnAlreadyOfferedExchangeKeepsTheTargetsAndContract() throws {
        var (game, seller, buyer, pool, rights) = try clock()
        let bid = DraftClockBid(slot: 1, buyer: buyer, seller: seller, offered: [rights[1].id, rights[2].id],
                                currentRight: rights[0].id, target: pool[0].id)
        game.draft?.clockOffer = bid
        game.draft?.clockCheckedSlot = 1
        var direct = game
        try direct.acceptDraftClockBid(bid.key)
        var rebuilt = TradeProposal(id: 0, buyer: seller, seller: buyer, offered: TradeAssets(picks: [rights[0].id]),
                                    wanted: TradeAssets(picks: Array(bid.offered.reversed())), year: game.year, week: game.week)
        XCTAssertTrue(try game.assess(rebuilt).acceptable)
        XCTAssertEqual(game.matchingClockBid(for: rebuilt), bid)
        rebuilt.wanted.picks.removeLast()
        XCTAssertNil(game.matchingClockBid(for: rebuilt))
        rebuilt.wanted.picks = bid.offered
        try game.submitTrade(rebuilt)
        XCTAssertEqual(game.draft, direct.draft)
        XCTAssertEqual(game.pickRights, direct.pickRights)
        XCTAssertEqual(game.market?.contracts[bid.target], direct.market?.contracts[bid.target])
    }
}
