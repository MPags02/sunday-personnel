import XCTest
@testable import PersonnelCore

/// #240: between the four roster checkpoints, a rival that has lost a starter looks for a replacement at that position
/// every week it still has games to play.
final class LostStarterReviewTests: XCTestCase {
    private func season(week: Int) throws -> (game: Career, user: Int) {
        var game = Career(seed: 918)
        let user = game.openings[1]
        try game.acceptJob(user)
        game.week = week
        for c in game.clubs.indices { for i in game.clubs[c].players.indices { game.clubs[c].players[i].weeksOut = 0 } }
        return (game, user)
    }

    private func injureStarter(_ game: inout Career, club: Int, at position: Position, weeks: Int, rank: Int = 0) {
        let id = game.clubs[club].depth(at: position)[rank].id
        let i = game.clubs[club].players.firstIndex { $0.id == id }!
        game.clubs[club].players[i].weeksOut = weeks
    }

    func testOnlyAClubPlayingAStandInForAMissingStarterReviewsBetweenCheckpoints() throws {
        var (game, user) = try season(week: 15)
        let rival = (user + 1) % game.clubs.count
        XCTAssertFalse(game.scheduledUpgradeReview)
        XCTAssertTrue(game.lostStarterReviews.isEmpty)
        XCTAssertFalse(game.dueForUpgradeReview, "a healthy league has no review in week 15")

        injureStarter(&game, club: rival, at: .qb, weeks: 1)
        XCTAssertTrue(game.lostStarterReviews.isEmpty, "a starter back for the next game is not lost")
        let backupRank = Position.qb.startingJobs(in: game.clubs[rival].plan)
        injureStarter(&game, club: rival, at: .qb, weeks: 0)
        injureStarter(&game, club: rival, at: .qb, weeks: 4, rank: backupRank)
        XCTAssertTrue(game.lostStarterReviews.isEmpty, "an injured backup leaves the starter in place")

        injureStarter(&game, club: rival, at: .qb, weeks: 2)
        injureStarter(&game, club: user, at: .rb, weeks: 5)
        XCTAssertEqual(game.lostStarterReviews, [rival: [.qb]], "the GM's own club is never reviewed for him")
        XCTAssertTrue(game.dueForUpgradeReview)

        game.market?.lastUpgradeReviewYear = game.year
        game.market?.lastUpgradeReviewWeek = game.week
        XCTAssertFalse(game.dueForUpgradeReview, "one review a week")
    }

    func testOnlyAClubStillPlayingReviewsInThePlayoffs() throws {
        var (game, user) = try season(week: 20)
        let rival = (user + 1) % game.clubs.count, other = (user + 2) % game.clubs.count
        injureStarter(&game, club: rival, at: .qb, weeks: 3)
        XCTAssertTrue(game.lostStarterReviews.isEmpty, "an eliminated club has no game left to play")
        game.schedule.append(Fixture(id: 9_998, week: 20, home: rival, away: other, homeScore: 21, awayScore: 17))
        game.schedule.append(Fixture(id: 9_999, week: 21, home: rival, away: other))
        XCTAssertTrue(game.lostStarterReviews.isEmpty, "a finished game or next week's game does not open a review")
        game.schedule.append(Fixture(id: 10_000, week: 20, home: other, away: rival))
        XCTAssertEqual(game.lostStarterReviews, [rival: [.qb]])
    }

    func testALateLostStarterReviewPursuesACheapReplacementOnlyAtThatPosition() throws {
        var (game, user) = try season(week: 17)
        // A capable quarterback unsigned since spring: by week 17 his ask is close to the minimum salary.
        let index = try XCTUnwrap(game.market?.freeAgents.firstIndex { $0.position == .qb && $0.age >= 27 })
        game.market?.freeAgents[index].skills = Skills(power: 92, speed: 80, technique: 95, awareness: 95, hands: 90, stamina: 90)
        let veteran = game.market!.freeAgents[index]
        game.market?.unsignedSpringMarket = UnsignedSpringMarket(year: game.year, round: 7, players: [veteran.id])
        let value = game.agentEvaluation(of: veteran, for: (user + 1) % game.clubs.count)
        XCTAssertLessThan(game.market!.acceptanceTarget(for: value), 0.58 * Double(value.estimate) * 0.2)
        XCTAssertFalse(game.dueForUpgradeReview)

        var pursued = 0
        for rival in game.clubs.indices where rival != user {
            var trial = game
            injureStarter(&trial, club: rival, at: .qb, weeks: 4)
            XCTAssertEqual(trial.lostStarterReviews, [rival: [.qb]])
            let ledger = try XCTUnwrap(trial.market)
            let found = try trial.rivalReplacementSearches(in: ledger, priority: LeagueMarket.neutralListing(ledger.freeAgents), user: user)
            XCTAssertTrue(found.allSatisfy { $0.club == rival && $0.position == .qb }, "club \(rival)")
            if found.contains(where: { $0.candidates.contains { $0.playerID == veteran.id } }) { pursued += 1 }
        }
        XCTAssertGreaterThan(pursued, 0, "a club that lost its quarterback late goes after the veteran")
    }
}
