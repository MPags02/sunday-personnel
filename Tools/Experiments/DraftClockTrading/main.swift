import Foundation
#if DRAFT_CLOCK_CANDIDATE
import XCTest

if ProcessInfo.processInfo.environment["DRAFT_CLOCK_TESTS"] == "1" {
    XCTMain([testCase([
        ("buyer moves up while seller can wait", DraftClockMarketTests.testABuyerMovesUpForAPlayerLikelyGoneAndASellerKeepsItsOwnTarget),
        ("late trade can cross rounds and include a future pick", DraftClockMarketTests.testDayThreeDealCanCrossRoundsAndIncludeAFuturePick),
        ("rival trade leaves shared random stream in step", DraftClockMarketTests.testARivalTradeKeepsTheSharedRandomStreamInStep),
        ("GM decides the standing offer across reload", DraftClockMarketTests.testTheGMDecidesAStandingOfferAcrossReloadAndItExpiresWhenTheClockMoves),
        ("rebuilt offer keeps the standing terms", DraftClockMarketTests.testBuildingAnAlreadyOfferedExchangeKeepsTheOfferedTerms),
        ("old drafts reopen without an offer", DraftClockMarketTests.testADraftSavedBeforeCallsReopensWithoutAnOffer)
    ])])
}
#endif

struct DraftResults {
    var drafts = 0
    var rounds: [Int: Int] = [:]
    var betweenRounds = 0
    var futureRights = 0
    var sellerCalls = 0
    var packagesWithThreeRights = 0

    mutating func record(_ office: DraftOffice, rights: [PickRight]) {
        drafts += 1
        let prior = Dictionary(rights.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        for bid in office.clockTransactions ?? [] {
            let current = office.order[bid.slot - 1]
            let incoming = bid.offered.compactMap { prior[$0] }
            precondition(incoming.count == bid.offered.count)
            rounds[current.round, default: 0] += 1
            if incoming.contains(where: { $0.year == office.year && $0.round > current.round }) { betweenRounds += 1 }
            if incoming.contains(where: { $0.year > office.year }) { futureRights += 1 }
            if incoming.count == 3 { packagesWithThreeRights += 1 }
#if DRAFT_CLOCK_CANDIDATE
            if bid.sellerInitiated == true { sellerCalls += 1 }
#endif
        }
    }

    func printResults() {
        print("Drafts: \(drafts)")
        print("Draft-day trades: \(rounds.values.reduce(0, +))")
        print("Draft-day trades by round: \((1...7).map { rounds[$0, default: 0] })")
        print("Deals into a later round of the same draft: \(betweenRounds)")
        print("Deals including next-year rights: \(futureRights)")
        print("Seller-initiated trades: \(sellerCalls)")
        print("Deals with three rights from the buyer: \(packagesWithThreeRights)")
    }
}

var results = DraftResults()
for seed: UInt64 in [27631, 27632, 27633] {
    var league = Career(seed: seed)
    for year in 0..<4 {
        while !league.seasonEnded { try league.advanceDraftClockAuditWeek() }
        try league.openRetention()
        try league.openFreeAgency()
        for _ in 0..<6 { try league.resolveMarketRound(settlingWaivers: true) }
        try league.beginDraft()
        results.record(league.draft!, rights: league.pickRights ?? [])
        if year < 3 { try league.rollCalendar() }
    }
    print("Completed seed \(seed)")
}
results.printResults()
