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

    private func pick(round: Int, price: Double, owner: Int = 0, year: Int = 2027) -> RivalPickTrade.Quote {
        (PickRight(year: year, round: round, original: owner, owner: owner), price)
    }
}
