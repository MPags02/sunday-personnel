import XCTest
@testable import PersonnelCore

final class PostseasonSchemePracticeTests: XCTestCase {
    func testTwoByesAndEachLiveRoundPracticeWhileEliminatedClubsContinueToHeal() throws {
        var game = Career(seed: 76122)
        let user = game.openings[0]
        try game.acceptJob(user)
        while game.week < 19 { try game.advanceWeek() }
        let standings = Standings.table(game.schedule)
        let conferences = (0..<2).map { Standings.seeds(standings, conference: $0) }
        let qualified = Set(conferences.flatMap { $0 })
        XCTAssertEqual(qualified.count, 14)
        XCTAssertFalse(qualified.contains(user))
        let staffs = try XCTUnwrap(game.staffOffice?.staffs)
        for team in game.clubs.indices {
            game.clubs[team].plan.offensiveFamiliarity = 0.40
            game.clubs[team].plan.defensiveFamiliarity = 0.54
            // Use neutral offensive teachers so the 7% fixture measures which clubs practice.
            for slot in staffs[team].indices where [.head, .offense].contains(staffs[team][slot].role) {
                game.staffOffice?.staffs[team][slot].teaching = 70
            }
        }
        // Follow a player who finished the regular season healthy, so only the postseason calendar heals him.
        let slot = try XCTUnwrap(game.clubs[user].players.firstIndex { $0.weeksOut == 0 && game.injuriesByPlayer?[$0.id] == nil })
        let patient = game.clubs[user].players[slot].id
        game.clubs[user].players[slot].weeksOut = 3
        var weeks = [Int](repeating: 0, count: game.clubs.count)
        for round in 19...22 {
            let fixtures = game.schedule.filter { $0.week == round }
            let playing = Set(fixtures.flatMap { [$0.home, $0.away] })
            let practicing = round == 19 ? qualified : playing
            if round == 19 {
                XCTAssertEqual(qualified.subtracting(playing), Set(conferences.compactMap(\.first)))
            }
            try game.advanceWeek()
            for id in game.clubs.indices {
                if practicing.contains(id) { weeks[id] += 1 }
                let step = try XCTUnwrap(game.staffMember(.defense, club: id)).defensiveInstallStep
                let change = Double(weeks[id]) * 0.07
                XCTAssertEqual(try XCTUnwrap(game.clubs[id].plan.offensiveFamiliarity), 0.40 + change, accuracy: 0.00001)
                XCTAssertEqual(try XCTUnwrap(game.clubs[id].plan.defensiveFamiliarity), min(1, 0.54 + Double(weeks[id]) * step), accuracy: 0.00001)
            }
            let injured = try XCTUnwrap(game.clubs[user].players.first { $0.id == patient })
            XCTAssertEqual(injured.weeksOut, max(0, 3 - (round - 18)))
        }
        XCTAssertEqual(weeks.filter { $0 == 0 }.count, 18)
        XCTAssertEqual(weeks.filter { $0 == 4 }.count, 2)
    }

    func testAnEliminatedGMsUnpracticedInstallSurvivesUntilTheActualReturn() throws {
        var game = Career(seed: 76122)
        let club = game.openings[0]
        try game.acceptJob(club)
        while game.week < 19 { try game.advanceWeek() }
        let original = try XCTUnwrap(game.staffMember(.defense, club: club))
        let replacement = try XCTUnwrap(game.staffOffice?.candidates.first { $0.role == .defense && $0.defense != original.defense })
        try game.hire(replacement.id, for: .defense)
        while !game.seasonEnded { try game.advanceWeek() }
        XCTAssertFalse(game.schedule.contains { $0.week > 18 && $0.includes(club) })
        var reopened = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
        XCTAssertEqual(reopened.clubs[club].plan.defensiveFamiliarity, 0.4)
        let offer = StaffHireRoute.available(original.id, as: .defense)
        let preview = try XCTUnwrap(reopened.previewStaffHire(offer))
        XCTAssertTrue(preview.summary.contains { $0.contains("returning scheme, 100% familiar") })
        try reopened.fillStaffJob(offer)
        XCTAssertEqual(reopened.clubs[club].plan.defensiveFamiliarity ?? 1, 1)
    }

    func testRegularSeasonByeStillIncludesTeamPractice() throws {
        var game = Career(seed: 76122)
        let club = game.openings[0]
        try game.acceptJob(club)
        let bye = try XCTUnwrap((1...18).first { week in
            !game.schedule.contains { $0.week == week && $0.includes(club) }
        })
        while game.week < bye { try game.advanceWeek() }
        game.clubs[club].plan.defensiveFamiliarity = 0.47
        try game.advanceWeek()
        let step = try XCTUnwrap(game.staffMember(.defense, club: club)).defensiveInstallStep
        XCTAssertEqual(try XCTUnwrap(game.clubs[club].plan.defensiveFamiliarity), 0.47 + step, accuracy: 0.00001)
    }
}
