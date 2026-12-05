import XCTest
@testable import PersonnelCore

/// A rival owner whose season has collapsed can dismiss the head coach before the review (#397).
final class InSeasonDismissalTests: XCTestCase {
    /// A league after `week` games in which `club` has lost every game and every other game went to the home side.
    private func collapsedSeason(week: Int, clubWins: Bool = false) throws -> (Career, Int) {
        var game = Career(seed: 81132)
        try game.acceptJob(game.openings[0])
        let club = (game.userClub! + 1) % game.clubs.count
        for index in game.schedule.indices where game.schedule[index].week <= week {
            let fixture = game.schedule[index]
            let homeWins = fixture.includes(club) ? (fixture.home == club) == clubWins : true
            game.schedule[index].homeScore = homeWins ? 24 : 10
            game.schedule[index].awayScore = homeWins ? 10 : 24
        }
        game.week = week
        let patience = game.offices[club].patience
        game.staffOffice?.pressure[club] = max(0, patience - 1)
        return (game, club)
    }

    func testAnOwnerOutOfPatienceCanDismissARivalHeadCoachAndACoordinatorTakesOver() throws {
        let (snapshot, club) = try collapsedSeason(week: 10)
        var dismissed = 0
        for seed in UInt64(0)..<200 {
            var game = snapshot
            game.developmentSeed = seed
            let before = try XCTUnwrap(game.staffOffice?.staffs[club])
            let head = try XCTUnwrap(before.first { $0.role == .head })
            game.reviewRivalHeadCoachesInSeason()
            let front = try XCTUnwrap(game.staffOffice)
            guard let dismissal = front.inSeasonDismissals?.first(where: { $0.club == club }) else {
                XCTAssertEqual(front.staffs[club], before)
                continue
            }
            dismissed += 1
            XCTAssertEqual(dismissal.record, "0-10")
            XCTAssertEqual(dismissal.formerID, head.id)
            // The interim was one of the club's coordinators and is now its head coach.
            let interim = try XCTUnwrap(before.first { $0.id == dismissal.interimID })
            XCTAssertTrue(interim.role == .offense || interim.role == .defense)
            XCTAssertEqual(front.staffs[club].first { $0.role == .head }?.id, interim.id)
            // An assistant from his own staff, not a coach from the market, runs his old system.
            let assistant = try XCTUnwrap(front.staffs[club].first { $0.role == interim.role })
            XCTAssertNotEqual(assistant.id, interim.id)
            XCTAssertFalse(snapshot.staffOffice?.candidates.contains { $0.id == assistant.id } ?? true)
            XCTAssertEqual(assistant.attack, interim.attack)
            XCTAssertEqual(assistant.defense, interim.defense)
            XCTAssertTrue(front.candidates.contains { $0.id == head.id })
            XCTAssertEqual(front.appointments?.last { $0.club == club && $0.role == .head }?.acting, true)
            XCTAssertEqual(front.pressure[club], 0)
            // The play calling follows the new staff.
            XCTAssertEqual(game.clubs[club].plan.offense, front.offensiveCaller(at: club)?.attack)
            XCTAssertEqual(game.clubs[club].plan.defense, front.staffs[club].first { $0.role == .defense }?.defense)
            // He is dismissed once a season.
            game.week += 1
            game.reviewRivalHeadCoachesInSeason()
            XCTAssertEqual(game.staffOffice?.inSeasonDismissals?.filter { $0.club == club }.count, 1)
        }
        XCTAssertGreaterThan(dismissed, 0)
        XCTAssertLessThan(dismissed, 200)
    }

    func testTheGMsClubWinningClubsAndEarlySeasonsKeepTheirCoach() throws {
        let (snapshot, club) = try collapsedSeason(week: 10)
        let (winning, winner) = try collapsedSeason(week: 10, clubWins: true)
        let (early, earlyClub) = try collapsedSeason(week: 3)
        for seed in UInt64(0)..<200 {
            var human = snapshot
            human.developmentSeed = seed
            human.userClub = club
            human.reviewRivalHeadCoachesInSeason()
            XCTAssertNil(human.staffOffice?.inSeasonDismissals?.first { $0.club == club })
            var good = winning
            good.developmentSeed = seed
            good.reviewRivalHeadCoachesInSeason()
            XCTAssertNil(good.staffOffice?.inSeasonDismissals?.first { $0.club == winner })
            var september = early
            september.developmentSeed = seed
            september.reviewRivalHeadCoachesInSeason()
            XCTAssertNil(september.staffOffice?.inSeasonDismissals?.first { $0.club == earlyClub })
        }
    }

    func testAClubThatDismissedItsCoachSearchesForAPermanentOneAfterTheSeason() throws {
        let (snapshot, club) = try collapsedSeason(week: 18)
        var game = snapshot
        game.week = 10
        var found = false
        for seed in UInt64(0)..<200 where !found {
            game.developmentSeed = seed
            var trial = game
            trial.reviewRivalHeadCoachesInSeason()
            guard trial.staffOffice?.inSeasonDismissals?.contains(where: { $0.club == club }) == true else { continue }
            found = true
            // A met target would leave the job alone at the review, but the dismissal already opened it.
            trial.staffOffice?.pressure[club] = 0
            trial.history.append(SeasonFinish(year: trial.year, champion: (club + 2) % 32, runnerUp: (club + 3) % 32,
                                              standings: Standings.table(trial.schedule)))
            trial.reviewOffices()
            XCTAssertEqual(trial.offices[club].reason, "Ownership dismissed the head coach during the season.")
        }
        XCTAssertTrue(found)
    }
}
