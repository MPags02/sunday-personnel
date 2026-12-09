import XCTest
@testable import PersonnelCore

/// A player negotiating only with his own club asks at least what standard terms at his market price are worth to him.
/// Before this, a minimum-salary offer drew a counter at the least he would ever take, about three quarters of his
/// market price, while the same players drew about a third more once they reached free agency.
final class ExclusiveReservationTests: XCTestCase {
    func testALowballExtensionDrawsACounterWorthAtLeastStandardMarketTerms() throws {
        var tested = 0
        for seed: UInt64 in [64511, 64512, 64513] {
            var career = Career(seed: seed)
            let club = career.openings[0]
            try career.acceptJob(club)
            career.staffOffice?.secureJob = true
            while !career.seasonEnded { try career.advanceWeek() }
            try career.openRetention()
            let ledger = try XCTUnwrap(career.market)
            for player in ledger.expiringPlayers(on: career.clubs[club]) {
                let agent = career.agentEvaluation(of: player, for: club, extensionMarket: ledger)
                guard agent.estimate >= 1_500, agent.undraftedOffer == nil else { continue }
                let price = Int((Double(agent.estimate) * 1.02).rounded())
                let years = player.age >= 30 ? 2 : 3
                let standard = try Deal(annual: price, years: years, guaranteed: price * years / 2, shape: .even)
                let lowball = try Deal(annual: 750, years: 1, guaranteed: 750, shape: .even)
                var trial = career
                guard (try? trial.contractOutlook(for: player, club: club, deal: lowball, extending: true))?.fitsCap == true else { continue }
                XCTAssertThrowsError(try trial.offerExtension(player.id, deal: lowball))
                try trial.negotiateExtension(player.id, deal: lowball)
                guard let counter = trial.agentCounter(for: player.id, extending: true) else { continue }
                let club = career.clubs[club]
                XCTAssertGreaterThanOrEqual(Evaluation.appeal(of: counter.terms, to: player, club: club, value: agent),
                                            Evaluation.appeal(of: standard, to: player, club: club, value: agent) - 1,
                                            "\(player.name): counter \(counter.terms.originalAnnual) x \(counter.terms.years)")
                // The counter is his real price: the GM can accept it as quoted.
                if (try? trial.contractOutlook(for: player, club: club.id, deal: counter.terms, extending: true))?.fitsCap == true {
                    XCTAssertNoThrow(try trial.offerExtension(player.id, deal: counter.terms))
                }
                tested += 1
            }
        }
        XCTAssertGreaterThanOrEqual(tested, 8)
    }
}
