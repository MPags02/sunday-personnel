import XCTest
@testable import PersonnelCore

/// An in-season upgrade review keeps a short ranked list, so a club can turn to its next choice.
final class UpgradeChoiceTests: XCTestCase {
    private func reviewWeek() throws -> (Career, Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        game.week = 5
        // A cheap GM roster with an open spot, so the GM can bid on anyone.
        let minimum = try Deal(annual: 750, years: 2, guaranteed: 0, shape: .even)
        for p in game.clubs[user].players { game.market?.contracts[p.id] = minimum }
        if let spare = game.clubs[user].players.last { game.clubs[user].players.removeAll { $0.id == spare.id } }
        XCTAssertTrue(game.dueForUpgradeReview)
        return (game, user)
    }

    private func searches(_ game: Career, user: Int) throws -> [RivalMarketSearch] {
        let ledger = try XCTUnwrap(game.market)
        let priority = ledger.freeAgents.sorted { $0.id < $1.id }
        return try game.rivalReplacementSearches(in: ledger, priority: priority, user: user)
    }

    func testReviewKeepsAShortRankedListOfDistinctPlayersForOneUpgrade() throws {
        let (game, user) = try reviewWeek()
        let found = try searches(game, user: user)
        XCTAssertFalse(found.isEmpty)
        XCTAssertEqual(Set(found.map(\.club)).count, found.count, "One upgrade search per club.")
        for search in found {
            XCTAssertEqual(search.openings, 1)
            XCTAssertLessThanOrEqual(search.candidates.count, Career.upgradeChoices)
            XCTAssertEqual(Set(search.candidates.map(\.playerID)).count, search.candidates.count)
            XCTAssertTrue(search.candidates.allSatisfy { $0.clubID == search.club && $0.releasing != nil })
        }
        XCTAssertTrue(found.contains { $0.candidates.count > 1 }, "Some club has a second acceptable choice.")
    }

    func testClubTurnsToItsNextChoiceWhenTheFirstSignsWithTheGM() throws {
        let (game, user) = try reviewWeek()
        let found = try searches(game, user: user).filter { $0.candidates.count > 1 }
        XCTAssertFalse(found.isEmpty)
        var turned = 0
        for search in found {
            var trial = game
            let first = search.candidates[0].playerID
            let player = try XCTUnwrap(trial.market?.freeAgents.first { $0.id == first })
            // A starting job and three times his price take the club's first choice to the GM before the club's bid settles.
            for i in trial.clubs[user].players.indices where trial.clubs[user].players[i].position == player.position {
                trial.clubs[user].players[i].skills = Skills(power: 35, speed: 35, technique: 35, awareness: 35, hands: 35, stamina: 35)
            }
            let value = trial.agentEvaluation(of: player, for: user)
            let annual = max(5_000, value.estimate * 3)
            guard (try? trial.makeOffer(to: first, deal: Deal(annual: annual, years: 1, guaranteed: annual / 2, shape: .even))) != nil else { continue }
            let before = Set(trial.clubs[search.club].players.map(\.id))
            try trial.resolveMarketRound()
            guard trial.market?.signings?[first]?.club == user else { continue }
            let arrivals = Set(trial.clubs[search.club].players.map(\.id)).subtracting(before)
            XCTAssertLessThanOrEqual(arrivals.count, 1, "Still one upgrade per club.")
            if let arrival = arrivals.first {
                XCTAssertTrue(search.candidates.dropFirst().contains { $0.playerID == arrival })
                turned += 1
            }
        }
        XCTAssertGreaterThan(turned, 0, "At least one club whose first choice went to the GM signs a later choice the same week.")
    }
}
