import XCTest
@testable import PersonnelCore

/// #412: late in the spring market a rival can still release a reserve to fund a clear starting upgrade.
final class SpringUpgradeReviewTests: XCTestCase {
    func testLateSpringReviewsReleaseAReserveForAStarterAndNeverTouchTheGM() throws {
        var searches = 0, releases = 0
        for seed in [64511, 64512] as [UInt64] {
            var career = Career(seed: seed)
            let user = career.openings[0]
            try career.acceptJob(user)
            career.staffOffice?.secureJob = true
            for _ in 1...22 { try career.advanceWeek() }
            try career.openRetention()
            try career.openFreeAgency()
            while (career.market?.round ?? 0) < LeagueMarket.springUpgradeRound { try career.resolveMarketRound() }
            let ledger = try XCTUnwrap(career.market)
            XCTAssertEqual(ledger.phase, .freeAgency)
            let found = try career.rivalReplacementSearches(in: ledger, priority: LeagueMarket.neutralListing(ledger.freeAgents),
                                                            user: user, spring: true)
            for search in found {
                XCTAssertNotEqual(search.club, user, "the GM's roster and money are his own")
                XCTAssertLessThanOrEqual(search.candidates.count, Career.upgradeChoices)
                for offer in search.candidates {
                    let player = try XCTUnwrap(ledger.freeAgents.first { $0.id == offer.playerID })
                    if let released = offer.releasing {
                        releases += 1
                        XCTAssertTrue(career.clubs[search.club].players.contains { $0.id == released }, "he releases his own reserve")
                        let starters = career.clubs[search.club].depth(at: player.position).prefix(player.position.startingJobs(in: career.clubs[search.club].plan))
                        XCTAssertFalse(starters.contains { $0.id == released }, "never the starter he upgrades")
                    }
                }
            }
            searches += found.count
        }
        XCTAssertGreaterThan(searches, 0)
        XCTAssertGreaterThan(releases, 0, "with the spring room spent, some upgrades are funded by a release")
    }
}
