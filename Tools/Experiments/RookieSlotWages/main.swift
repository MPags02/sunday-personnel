import Foundation
#if ROOKIE_WAGE_REVIEW
import XCTest

if ProcessInfo.processInfo.environment["ROOKIE_WAGE_TESTS"] == "1" {
    XCTMain([
        testCase([
            ("audited salary bands hold under different caps", CampRosterTests.testRookieWageScaleTracksTheAuditedBandsAsShareOfCap),
            ("pay tracks the cap that opened the draft", CampRosterTests.testRookiePayQuoteUsesTheCapSetForItsDraft),
            ("salary and guarantees remain signed and saved", CampRosterTests.testLateRookieQuoteBecomesTheSignedAndSavedGuarantee),
            ("open historical drafts use their saved pricing", CampRosterTests.testDraftSlotPayAcrossRoundsAndInAnAlreadyOpenHistoricalDraft),
            ("draft budget follows picks through a trade", CampRosterTests.testDraftReserveFollowsTheSeatThroughTradeAndSelection),
            ("multi-year budget reserves overlapping classes", CampRosterTests.testOverlappingUnsignedClassesCarryFourSeasonsOfPayAndRosterSpots)
        ]),
        testCase([
            ("undrafted wages retain the separate minimum", CampRecruitmentTests.testFirstRookieScaleEndsAfterSigningAndSurvivesWaiverRelease)
        ]),
        testCase([
            ("legacy fifth-year options use earlier contract amounts", FifthYearOptionTests.testLegacyRookieCanDeclineAndMissingSnapsStayUncharted)
        ]),
        testCase([
            ("settled picks are reserved before the draft", PostseasonDraftPoolTests.testSettledSlotsFundTheUpcomingClassBeforeTheDraftOpens),
            ("pick swaps use the same quote before and during the draft", PostseasonDraftPoolTests.testSettledPickSwapAndFuturePickRiskBeforeAndAfterOpeningTheClock)
        ])
    ])
}
#endif

struct Observations {
    var drafts = 0
    var firstRound = 0, firstRoundAnnual = 0
    var dayThree = 0, dayThreeAnnual = 0, dayThreeActive = 0
    var draftedAnnual = 0
    var springContracts = 0, springAnnual = 0
    var leagueCaps = 0, committed = 0, dead = 0, lowestRoom = Int.max

    func report() {
        print("Drafts: \(drafts)")
        print("Rookie APY per club as share of cap (%): \(100 * Double(draftedAnnual) / Double(leagueCaps))")
        print("First-round average APY ($K): \(firstRoundAnnual / max(firstRound, 1))")
        print("Day-3 average APY ($K): \(dayThreeAnnual / max(dayThree, 1))")
        print("Day-3 picks on the active or IR rosters at the opener: \(dayThreeActive)/\(dayThree)")
        print("Spring veteran signings: \(springContracts); average APY ($K): \(springAnnual / max(springContracts, 1))")
        print("Opening commitments ($K): \(committed); opening dead money ($K): \(dead); minimum room ($K): \(lowestRoom)")
    }
}

var total = Observations()
for seed: UInt64 in [33201, 33202, 33203, 33204] {
    var career = Career(seed: seed)
    for _ in 0..<3 {
        while !career.seasonEnded { try career.advanceRookieWageAuditWeek() }
        try career.openRetention()
        try career.openFreeAgency()
        let oldSignings = career.market?.signings ?? [:]
        for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
        for (player, signing) in career.market?.signings ?? [:] where oldSignings[player] != signing {
            total.springContracts += 1
            total.springAnnual += signing.terms.originalAnnual
        }

        try career.beginDraft()
        let board = career.draft!
        let draftedLedger = career.market!
        total.drafts += 1
        total.leagueCaps += draftedLedger.cap * career.clubs.count
        var latePicks = Set<Int>()
        for prospect in board.selected {
            let index = prospect.draftSlot! - 1
            let quote = board.quote(at: index)
            let pay = draftedLedger.contracts[prospect.id]!.originalAnnual
            precondition(quote.annual == pay, "The signed contract differs from the draft quote")
            total.draftedAnnual += pay
            if quote.round == 1 {
                total.firstRound += 1
                total.firstRoundAnnual += pay
            } else if quote.round >= 4 {
                total.dayThree += 1
                total.dayThreeAnnual += pay
                latePicks.insert(prospect.id)
            }
        }
        try career.rollCalendar()
        let opener = career.market!
        let active = career.clubs.flatMap(\.players) + (opener.reserves?.injured.values.flatMap { $0 } ?? [])
        total.dayThreeActive += active.filter { latePicks.contains($0.id) }.count
        total.dead += opener.dead.values.reduce(0) { $0 + ($1.first ?? 0) }
        for club in career.clubs {
            let room = opener.capRoom(for: club)
            precondition(room >= 0, "Illegal opening cap for \(club.name)")
            total.committed += opener.committed(club)
            total.lowestRoom = min(total.lowestRoom, room)
        }
    }
    print("Completed seed \(seed)")
}
total.report()
