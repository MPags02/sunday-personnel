import XCTest
@testable import PersonnelCore

final class RivalPickTradeTests: XCTestCase {
    func testSellerReturnsALatePickToMakeTheVeteranAffordable() throws {
        let buyer = pick(round: 4, price: 4_500)
        let seller = pick(round: 7, price: 1_800, owner: 1)
        let terms = try XCTUnwrap(RivalPickTrade.balance(upcoming: 2027, buyer: [buyer], seller: [seller],
                                                         sellerAsk: 2_300, sellerCredit: 0, spendingRoom: 2_800))
        XCTAssertEqual(terms.sent, [buyer.right.id])
        XCTAssertEqual(terms.received, [seller.right.id])
        XCTAssertNil(RivalPickTrade.balance(upcoming: 2027, buyer: [buyer], seller: [seller],
                                           sellerAsk: 2_600, sellerCredit: 0, spendingRoom: 2_800))
        XCTAssertNil(RivalPickTrade.balance(upcoming: 2027, buyer: [buyer], seller: [seller],
                                           sellerAsk: 2_300, sellerCredit: 0, spendingRoom: 2_650))
    }

    func testTwoUpcomingLateRightsCanClearTheSameAsk() throws {
        let sixth = pick(round: 6, price: 2_350)
        let seventh = pick(round: 7, price: 1_900)
        let later = pick(round: 7, price: 1_850, year: 2028)
        let terms = try XCTUnwrap(RivalPickTrade.balance(upcoming: 2027, buyer: [seventh, later, sixth], seller: [],
                                                         sellerAsk: 4_000, sellerCredit: 0, spendingRoom: 4_350))
        XCTAssertEqual(Set(terms.sent), [sixth.right.id, seventh.right.id])
        XCTAssertTrue(terms.received.isEmpty)
        XCTAssertNil(RivalPickTrade.balance(upcoming: 2027, buyer: [seventh, later], seller: [],
                                           sellerAsk: 3_500, sellerCredit: 0, spendingRoom: 4_350))
    }

    func testReserveSalaryMakesRoomForAVeteranInBothClubsAcrossAllYears() {
        let funding = RivalTradeFunding(buyerRoom: [300, 450, 400], sellerRoom: [600, 350, 500], incoming: [2_000, 2_400])
        XCTAssertTrue(funding.fits(sending: [1_800, 2_000]))
        XCTAssertFalse(funding.fits(sending: [750, 750]))
        XCTAssertFalse(funding.fits(sending: [1_800, 1_000]))
        XCTAssertFalse(funding.fits(sending: [1_800, 2_800]))
        XCTAssertFalse(funding.fits(sending: [1_800, 2_000, 550]))
    }

    func testSpringPickSwapReservesTheCostOfTheIncomingDraftClass() throws {
        var game = Career(seed: 56739)
        let year = game.year + 1
        game.market?.phase = .freeAgency
        game.draft?.usesSlotPricing = true
        game.draft?.order = try XCTUnwrap(game.pickRights).filter { $0.year == year }.sorted {
            ($0.round, $0.original) < ($1.round, $1.original)
        }
        // Any club holding next year's seventh can call any other club holding next year's first.
        let clubs = game.clubs.indices
        let buyer = try XCTUnwrap(clubs.first { club in game.availablePicks(club).contains { $0.year == year && $0.round == 7 } })
        let seller = try XCTUnwrap(clubs.first { club in
            club != buyer && game.availablePicks(club).contains { $0.year == year && $0.round == 1 }
        })
        let cheap = try Deal(annual: 1_000, years: 1, guaranteed: 1_000, shape: .even)
        for athlete in game.clubs[buyer].players { game.market?.contracts[athlete.id] = cheap }
        let first = try XCTUnwrap(game.availablePicks(seller).first { $0.year == year && $0.round == 1 })
        let seventh = try XCTUnwrap(game.availablePicks(buyer).first { $0.year == year && $0.round == 7 })
        let trade = TradeProposal(id: 0, buyer: buyer, seller: seller, offered: TradeAssets(picks: [seventh.id]),
                                  wanted: TradeAssets(picks: [first.id]), year: game.year, week: game.week)
        let old = try XCTUnwrap(game.market)
        let room = game.draftPoolRoom(old, club: game.clubs[buyer], holding: game.remainingDraftSelections(of: buyer))
        XCTAssertGreaterThan(room, 10_000)
        game.market?.dead[buyer] = [room]

        XCTAssertFalse(game.rivalTradePreservesDraftFunding(trade))

        game.market?.dead[buyer] = [room - 10_000]
        XCTAssertTrue(game.rivalTradePreservesDraftFunding(trade))
    }

    func testSpringReserveSearchFollowsAnUnfilledBackupJob() throws {
        var game = Career(seed: 56739)
        let buyer = 0
        let quarterback = try XCTUnwrap(game.clubs[buyer].depth(at: .qb).first)
        let quarterbackRoom = game.clubs[buyer].depth(at: .qb)
        game.clubs[buyer].players.removeAll { $0.position == .qb && $0.id != quarterback.id }

        XCTAssertNil(game.rivalSpringReserveNeed(for: buyer))

        game.market?.phase = .freeAgency
        let need = try XCTUnwrap(game.rivalSpringReserveNeed(for: buyer))
        XCTAssertEqual(need.position, .qb)
        XCTAssertEqual(need.purpose, .reserve)
        XCTAssertTrue(need.reason.contains("depth"))

        game.clubs[buyer].players.append(contentsOf: quarterbackRoom.dropFirst())
        XCTAssertNotEqual(game.rivalSpringReserveNeed(for: buyer)?.position, .qb)
    }

    private func pick(round: Int, price: Double, owner: Int = 0, year: Int = 2027) -> RivalPickTrade.Quote {
        (PickRight(year: year, round: round, original: owner, owner: owner), price)
    }
}
