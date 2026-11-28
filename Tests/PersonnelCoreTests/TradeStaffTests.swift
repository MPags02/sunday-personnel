import XCTest
@testable import PersonnelCore

final class TradeStaffTests: XCTestCase {
    func testPickRightsChangeHandsAndCannotBeSpentTwice() throws {
        var game = Career(seed: 144)
        let user = game.openings[0]
        try game.acceptJob(user)
        let other = (user + 1) % 32
        let rights = game.availablePicks(user)
        let give = try XCTUnwrap(rights.first(where: { $0.round == 1 }))
        let get = try XCTUnwrap(game.availablePicks(other).first(where: { $0.round == 5 }))
        let deal = TradeProposal(id: 1, buyer: user, seller: other, offered: TradeAssets(picks: [give.id]),
                                 wanted: TradeAssets(picks: [get.id]), year: game.year, week: 1)
        XCTAssertTrue(try game.assess(deal).acceptable)
        try game.submitTrade(deal)
        XCTAssertTrue(game.availablePicks(user).contains { $0.id == get.id })
        let notes = try XCTUnwrap(game.clubReport(other).first { $0.title == "Recent moves" })
        XCTAssertTrue(notes.lines.first?.contains("\(give.year) R1") == true)
        XCTAssertTrue(notes.lines.first?.contains("\(get.year) R5") == true)
        XCTAssertThrowsError(try game.submitTrade(deal))
        game.week = 10
        XCTAssertThrowsError(try game.assess(deal))
    }

    func testCoachSetsSchemeAndDepthOrderSurvivesHire() throws {
        var game = Career(seed: 3)
        let id = game.openings[1]
        try game.acceptJob(id)
        let order = game.clubs[id].players.map(\.id)
        let before = game.staffMember(.defense, club: id)!
        let newDC = try XCTUnwrap(game.staffOffice!.candidates.first { $0.role == .defense && $0.defense != before.defense })
        try game.hire(newDC.id, for: .defense)
        XCTAssertEqual(game.clubs[id].plan.defense, newDC.defense)
        XCTAssertEqual(game.clubs[id].players.map(\.id), order)
    }

    func testWeeklyStaffPlanRespondsToTheOpponentAndPreservesTheGMChart() throws {
        var game = Career(seed: 503)
        let club = 0, rival = 1
        let tackle = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == .ot })
        let edge = try XCTUnwrap(game.clubs[rival].players.firstIndex { $0.position == .edge })
        game.clubs[club].players[tackle].skills.technique = 48
        game.clubs[rival].players[edge].skills.technique = 89
        game.clubs[club].plan.offense = .protected
        game.clubs[club].plan.extraProtection = 0.55
        let active = game.clubs[club].players.map(\.id)
        let protect = game.weeklyPlan(for: club, against: rival)
        XCTAssertGreaterThan(protect.team.plan.extraProtection ?? 0, 0.55)
        game.clubs[club].plan.offense = .quick
        let release = game.weeklyPlan(for: club, against: rival)
        XCTAssertLessThan(release.team.plan.verticalReadAdjustment ?? 0, 0)
        XCTAssertEqual(release.team.players.map(\.id), active)
        XCTAssertEqual(game.clubs[club].plan.extraProtection, 0.55)
    }

    func testScoutsCanPriceIdenticalYardageDifferently() throws {
        let game = Career(seed: 7)
        let club = game.clubs[0]
        let p = try XCTUnwrap(club.depth(at: .wr).first)
        var low = PlayerLine()
        low.snaps = 700; low.targets = 90; low.catches = 50; low.receivingYards = 650
        var lowFilm = FilmCounts()
        lowFilm.firstReads = 120; lowFilm.wonWindow = 36; lowFilm.catchableTargets = 75; lowFilm.drops = 14
        low.film = lowFilm
        var context = low
        context.film?.wonWindow = 86; context.film?.catchableTargets = 54; context.film?.drops = 3
        let a = Evaluation.value(p, to: club, line: low, cap: 255_000)
        let b = Evaluation.value(p, to: club, line: context, cap: 255_000)
        XCTAssertGreaterThan(b.estimate, a.estimate)
    }

    func testRivalCoordinatorGetsHeadJobAndBothClubsKeepACompleteStaff() throws {
        var game = Career(seed: 200)
        let club = game.openings[0]
        try game.acceptJob(club)
        let rival = (club + 1) % 32
        let coach = try XCTUnwrap(game.staffMember(.offense, club: rival))
        let mentor = try XCTUnwrap(game.staffMember(.head, club: rival)).name
        XCTAssertThrowsError(try game.appointHeadCoach(coach.id, from: rival))
        game.market?.phase = .retention
        game.staffOffice?.budgets[club] = 40_000
        try game.appointHeadCoach(coach.id, from: rival)
        XCTAssertEqual(game.staffMember(.head, club: club)?.mentor, mentor)
        XCTAssertEqual(game.staffMember(.head, club: club)?.id, coach.id)
        XCTAssertNotEqual(game.staffMember(.offense, club: rival)?.id, coach.id)
        let office = try XCTUnwrap(game.staffOffice)
        let ids = (office.staffs.flatMap { $0 } + office.candidates).map(\.id)
        XCTAssertEqual(Set(ids).count, ids.count)
        XCTAssertTrue(office.appointments?.contains { $0.person == coach.id && $0.previousClub == rival && $0.club == club } == true)
    }
}
