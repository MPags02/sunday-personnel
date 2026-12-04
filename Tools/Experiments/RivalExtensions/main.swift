import Foundation
#if RIVAL_EXTENSION_CANDIDATE
import XCTest

if ProcessInfo.processInfo.environment["RIVAL_EXTENSION_TESTS"] == "1" {
    XCTMain([testCase([
        ("strong starter earns a five-year deal", RivalExtensionTests.testYoungRivalStarterAgreesToFiveYearsBeyondHisExistingTerm),
        ("later cap commitments prevent excess salary", RivalExtensionTests.testRivalExtensionCannotSpendReservedCapInALaterSeason),
        ("drafted starter completes three seasons", RivalExtensionTests.testDraftedRivalStarterMustCompleteThreeSeasons),
        ("two remaining market-rate seasons delay extensions", RivalExtensionTests.testRivalWaitsWhenTwoRemainingSeasonsAlreadyPayThePlayersMarketRate),
        ("an ambitious starter can choose free agency", RivalExtensionTests.testAmbitiousYoungStarterCanPlayOutHisContractForAnEarlierMarket)
    ])])
}
#endif

struct Totals {
    var counts: [String: Int] = [:]
    var termYears = 0
    var fourYears = 0
    var fiveYears = 0
    var earlyWithTwoLeft = 0
    var youngEarly = 0
    var youngEarlyLong = 0
    var lowestExtensionCapRoom = Int.max

    mutating func record(_ deal: Deal, cap: Int, source: String, remaining: Int? = nil, age: Int? = nil) {
        guard deal.originalAnnual >= cap / 20 else { return }
        counts[source, default: 0] += 1
        termYears += deal.years
        if deal.years >= 4 { fourYears += 1 }
        if deal.years >= 5 { fiveYears += 1 }
        if remaining == 2 { earlyWithTwoLeft += 1 }
        if let remaining, let age, age + remaining <= 30 {
            youngEarly += 1
            if deal.years >= 4 { youngEarlyLong += 1 }
        }
    }

    func printResult(years: Int) {
        let total = counts.values.reduce(0, +)
        let early = counts["extension", default: 0]
        print("Measured \(years) completed league years, \(years * 32) rival club seasons")
        print("Star deals \(total), extensions \(early), expiry renewals \(counts["retention", default: 0]), tags \(counts["tag", default: 0]), same-club market deals \(counts["market-return", default: 0]), new-club market deals \(counts["market-new", default: 0])")
        print("Mean term \(Double(termYears) / Double(max(1, total))), four-plus years \(fourYears), five-plus years \(fiveYears)")
        print("Star extensions with two remaining seasons \(earlyWithTwoLeft), young star extensions \(youngEarly), four- or five-year young star extensions \(youngEarlyLong)")
        if lowestExtensionCapRoom != .max { print("Lowest cap room in any newly extended year \(lowestExtensionCapRoom)") }
    }
}

var totals = Totals()
let seeds: [UInt64] = [91124, 178032]
let measuredYears = 6
for seed in seeds {
    var career = Career(seed: seed)
    for season in 0...measuredYears {
        let original = career.market!
        try career.advanceExtensionAuditWeek()
        let opening = career.market!
        if season > 0 {
            for club in career.clubs {
                for player in club.players {
                    guard let deal = opening.extensions[player.id], original.extensions[player.id] == nil,
                          let previous = original.contracts[player.id], previous.years > 0 else { continue }
                    totals.record(deal, cap: opening.cap, source: "extension", remaining: previous.years, age: player.age)
                    for offset in previous.years..<(previous.years + deal.years) {
                        let capRoom = opening.capRoom(for: club, year: offset)
                        precondition(capRoom >= 0, "Club \(club.id) exceeds cap in offset \(offset)")
                        totals.lowestExtensionCapRoom = min(totals.lowestExtensionCapRoom, capRoom)
                    }
                }
            }
        }
        while !career.seasonEnded { try career.advanceExtensionAuditWeek() }
        let lastClub = Dictionary(uniqueKeysWithValues: career.clubs.flatMap { club in
            club.players.map { ($0.id, club.id) }
        })
        try career.openRetention()
        let retention = career.market!
        let expiring = retention.rights
        try career.openFreeAgency()
        let spring = career.market!
        if season > 0 {
            for (player, club) in expiring {
                if let deal = spring.contracts[player], deal.years > 0 {
                    totals.record(deal, cap: spring.cap, source: spring.taggedPlayers?[club] == player ? "tag" : "retention")
                }
            }
        }
        for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
        let market = career.market!
        if season > 0 {
            for (player, signed) in market.signings ?? [:] where spring.signings?[player] != signed {
                let prior = expiring[player] ?? lastClub[player]
                totals.record(signed.terms, cap: market.cap, source: prior == signed.club ? "market-return" : "market-new")
            }
        }
        print("Completed seed \(seed) season \(career.year)")
        if season < measuredYears {
            try career.beginDraft()
            try career.rollCalendar()
        }
    }
}
totals.printResult(years: seeds.count * measuredYears)
