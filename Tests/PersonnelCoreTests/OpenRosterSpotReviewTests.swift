import XCTest
@testable import PersonnelCore

/// #317: a rival with an open roster spot still runs its in-season reviews and can fill the spot without a release.
final class OpenRosterSpotReviewTests: XCTestCase {
    func testAClubWithAnOpenRosterSpotStillReviewsAndCanSignWithoutARelease() throws {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        game.week = 17
        for c in game.clubs.indices { for i in game.clubs[c].players.indices { game.clubs[c].players[i].weeksOut = 0 } }
        // A capable quarterback unsigned since spring: by week 17 his ask is close to the minimum salary.
        let index = try XCTUnwrap(game.market?.freeAgents.firstIndex { $0.position == .qb && $0.age >= 27 })
        game.market?.freeAgents[index].skills = Skills(power: 92, speed: 80, technique: 95, awareness: 95, hands: 90, stamina: 90)
        let veteran = game.market!.freeAgents[index]
        game.market?.unsignedSpringMarket = UnsignedSpringMarket(year: game.year, round: 7, players: [veteran.id])

        var openSpot = 0, fullRosterRelease = 0
        for rival in game.clubs.indices where rival != user {
            var trial = game
            let starter = trial.clubs[rival].depth(at: .qb)[0].id
            trial.clubs[rival].players[trial.clubs[rival].players.firstIndex { $0.id == starter }!].weeksOut = 4
            XCTAssertEqual(trial.lostStarterReviews, [rival: [.qb]])
            var ledger = try XCTUnwrap(trial.market)
            let full = try trial.rivalReplacementSearches(in: ledger, priority: LeagueMarket.neutralListing(ledger.freeAgents), user: user)
            XCTAssertEqual(trial.clubs[rival].players.count, 53)
            for offer in full.flatMap(\.candidates) {
                XCTAssertNotNil(offer.releasing, "a full roster needs a release")
                if offer.playerID == veteran.id { fullRosterRelease += 1 }
            }

            // The club's last reserve at another position left earlier in the season, with no money still owed.
            let reserve = try XCTUnwrap(trial.clubs[rival].depth(at: .lb).last)
            trial.clubs[rival].players.removeAll { $0.id == reserve.id }
            ledger.contracts[reserve.id] = nil
            trial.market = ledger
            XCTAssertEqual(trial.clubs[rival].players.count, 52)
            let found = try trial.rivalReplacementSearches(in: ledger, priority: LeagueMarket.neutralListing(ledger.freeAgents), user: user)
            XCTAssertTrue(found.allSatisfy { $0.club == rival && $0.position == .qb }, "club \(rival)")
            if found.contains(where: { $0.candidates.contains { $0.playerID == veteran.id && $0.releasing == nil } }) { openSpot += 1 }
        }
        XCTAssertGreaterThan(openSpot, 0, "a club with an open spot fills it with the veteran instead of skipping its review")
        XCTAssertGreaterThanOrEqual(openSpot, fullRosterRelease, "an open spot never makes the move harder to fund")
    }
}
