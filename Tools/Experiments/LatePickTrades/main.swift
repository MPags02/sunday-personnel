import Foundation
#if RIVAL_SPRING_CANDIDATE
import XCTest

if ProcessInfo.processInfo.environment["RIVAL_PICK_TESTS"] == "1" {
    XCTMain([testCase([
        ("seller returns a late pick to make the veteran affordable", RivalPickTradeTests.testSellerReturnsALatePickToMakeTheVeteranAffordable),
        ("two upcoming late rights can clear the same ask", RivalPickTradeTests.testTwoUpcomingLateRightsCanClearTheSameAsk),
        ("both clubs stay within the cap across the full contract term", RivalPickTradeTests.testReserveSalaryMakesRoomForAVeteranInBothClubsAcrossAllYears),
        ("draft funding includes picks still owed", RivalPickTradeTests.testSpringPickSwapReservesTheCostOfTheIncomingDraftClass),
        ("spring reserve search follows an unfilled backup job", RivalPickTradeTests.testSpringReserveSearchFollowsAnUnfilledBackupJob)
    ])])
}
#endif

enum PickTradeAudit {
    static var stockAtOpening: [Int: Int] = [:]
    static var total = 0
    static var springTrades = 0
    static var springDepthTrades = 0
    static var springDraftPicks: [Int: Int] = [:]
    static var swaps = 0
    static var pairs = 0
    static var moved: [Int: Int] = [:]
    static var future: [Int: Int] = [:]

    static func recordOpeningBoard(_ board: DraftOffice) {
        for right in board.order where right.owner != right.original {
            stockAtOpening[right.round, default: 0] += 1
        }
    }

    static func completed(_ proposal: TradeProposal, in game: Career) {
        total += 1
        let spring = game.market?.phase == .freeAgency
        if spring { springTrades += 1 }
        if proposal.reason?.hasSuffix("depth before the draft.") == true { springDepthTrades += 1 }
        if proposal.offered.picks.count == 2 { pairs += 1 }
        if !proposal.wanted.picks.isEmpty { swaps += 1 }
        let traded = Set(proposal.offered.picks + proposal.wanted.picks)
        for right in game.pickRights ?? [] where traded.contains(right.id) {
            if right.year == game.year + 1 {
                moved[right.round, default: 0] += 1
                if spring { springDraftPicks[right.round, default: 0] += 1 }
            }
            else { future[right.round, default: 0] += 1 }
            if proposal.offered.picks.contains(right.id) { precondition(right.owner == proposal.seller) }
            if proposal.wanted.picks.contains(right.id) { precondition(right.owner == proposal.buyer) }
        }
    }
}

for seed: UInt64 in [56071, 93714, 108517] {
    var career = Career(seed: seed)
    for season in 0..<4 {
        while !career.seasonEnded { try career.advanceTradeAuditWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
        try career.beginDraft()
        if season < 3 { try career.rollCalendar() }
    }
    print("Completed seed \(seed)")
}
print("Executed veteran trades: \(PickTradeAudit.total)")
print("Veteran deals including a pick returned by the seller: \(PickTradeAudit.swaps)")
print("Veteran deals including two late picks from the buyer: \(PickTradeAudit.pairs)")
print("Upcoming draft rights moved, rounds 1 to 7: \((1...7).map { PickTradeAudit.moved[$0, default: 0] })")
print("Later draft rights moved, rounds 1 to 7: \((1...7).map { PickTradeAudit.future[$0, default: 0] })")
print("Pre-draft spring trades: \(PickTradeAudit.springTrades)")
print("Upcoming draft rights moved in spring, rounds 1 to 7: \((1...7).map { PickTradeAudit.springDraftPicks[$0, default: 0] })")
print("Rights held by a new club at draft opening, rounds 1 to 7: \((1...7).map { PickTradeAudit.stockAtOpening[$0, default: 0] })")
print("Spring reserve-depth trades: \(PickTradeAudit.springDepthTrades)")
