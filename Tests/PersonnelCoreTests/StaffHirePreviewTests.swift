import XCTest
@testable import PersonnelCore

final class StaffHirePreviewTests: XCTestCase {
    func testReceivingJobUsesTheInstalledRoleAndNamesTheStaffMemberWhoCallsPlays() throws {
        var game = Career(seed: 19674)
        let club = game.openings[1]
        try game.acceptJob(club)
        let staff = try XCTUnwrap(game.staffOffice?.staffs[club])
        let head = try XCTUnwrap(staff.firstIndex { $0.role == .head })
        let coordinator = try XCTUnwrap(staff.first { $0.role == .offense })
        game.staffOffice?.staffs[club][head].callsOffense = false
        game.clubs[club].plan.offense = .spread
        let spread = try XCTUnwrap(game.receivingJob(for: .wr, at: club))
        XCTAssertEqual(spread.role, "Field stretcher")
        XCTAssertEqual(spread.offense, "Spread vertical · OC " + coordinator.name)

        game.staffOffice?.staffs[club][head].callsOffense = true
        game.clubs[club].plan.offense = .quick
        let quick = try XCTUnwrap(game.receivingJob(for: .wr, at: club))
        XCTAssertEqual(quick.role, "Possession receiver")
        XCTAssertEqual(quick.offense, "Quick game · HC " + staff[head].name)
        game.clubs[club].plan.offense = .protected
        game.clubs[club].plan.extraProtection = 0.85
        game.staffOffice = nil
        let old = try XCTUnwrap(game.receivingJob(for: .te, at: club))
        XCTAssertEqual(old.role, "In-line blocker")
        XCTAssertEqual(old.offense, "Max protection")
        XCTAssertNil(game.receivingJob(for: .qb, at: club))
        XCTAssertNil(game.receivingJob(for: .wr, at: game.clubs.endIndex))
    }

    func testDefensiveHireShowsTheActualInstallAndBaseCallsThroughReload() throws {
        var original = Career(seed: 76_121)
        let club = original.openings[2]
        try original.acceptJob(club)
        let incumbent = try XCTUnwrap(original.staffMember(.defense, club: club))
        original.clubs[club].plan.defensiveFamiliarity = nil
        original.clubs[club].plan.blitzRate = nil
        original.clubs[club].plan.nickelRate = nil
        // With no adjustments the club's profile shows its base calls and the coordinator's teaching, fully familiar.
        let profile = original.staffProfile(for: incumbent, at: club)
        XCTAssertTrue(profile.contains("Base blitz") && profile.contains("Teaching \(incumbent.teaching)"), profile)
        XCTAssertTrue(profile.hasSuffix(" · 100% familiar"), profile)

        // One defensive coordinator who runs the club's scheme and one who does not, chosen by that property.
        let options = try XCTUnwrap(original.staffOffice?.candidates).filter { $0.role == .defense }
        let matching = try XCTUnwrap(options.first { $0.defense == incumbent.defense })
        let different = try XCTUnwrap(options.first { $0.defense != incumbent.defense })
        func calls(_ coach: StaffMember) throws -> String {
            let range = try XCTUnwrap(coach.jobProfile.range(of: #"Base blitz \d+%, nickel \d+%"#, options: .regularExpression))
            return String(coach.jobProfile[range])
        }
        func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }
        for (hire, changed, expectedCalls) in [(matching, false, try calls(matching)), (different, true, try calls(different))] {
            var game = original
            game.clubs[club].plan.defensiveFamiliarity = 0.68
            let preview = try XCTUnwrap(game.previewStaffHire(.available(hire.id, as: .defense)))
            let expectedInstall = changed ? "new scheme, 40% familiar" : "same scheme, 68% familiar"
            XCTAssertTrue(preview.summary.contains { $0.contains(expectedInstall) && $0.contains(hire.name) })
            XCTAssertTrue(hire.jobProfile.contains(expectedCalls))
            XCTAssertFalse(hire.jobProfile.contains("familiar"))
            try game.hire(hire.id, for: .defense)
            XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, changed ? 0.4 : 0.68)
            XCTAssertEqual(game.clubs[club].plan.blitzRate, hire.baseBlitzRate)
            XCTAssertEqual(game.clubs[club].plan.nickelRate, hire.baseNickelRate)
            XCTAssertTrue(game.staffProfile(for: hire, at: club).contains(expectedCalls))
            XCTAssertFalse(game.staffProfile(for: incumbent, at: club).contains("familiar"))
            try game.advanceWeek()
            let loaded = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(game))
            let status = percent((changed ? 0.4 : 0.68) + hire.defensiveInstallStep) + " familiar"
            XCTAssertTrue(loaded.staffProfile(for: hire, at: club).hasSuffix(status))
        }
    }

    func testRegularSeasonStaffResultsFollowThePeopleWorkingEachGame() throws {
        var career = Career(seed: 891)
        let club = career.openings[0]
        try career.acceptJob(club)
        while career.week < 10 { try career.advanceWeek() }
        let current = try XCTUnwrap(career.staffMember(.offense, club: club))
        let before = Standings.table(career.schedule)[club]
        let played = before.wins + before.losses + before.ties
        XCTAssertEqual(current.wins, before.wins)
        XCTAssertEqual(current.games, played)
        let new = try XCTUnwrap(career.staffOffice?.candidates.first {
            $0.role == .offense && career.previewStaffHire(.available($0.id, as: .offense))?.canHire == true
        })
        try career.hire(new.id, for: .offense)
        while !career.seasonEnded { try career.advanceWeek() }
        let final = Standings.table(career.schedule)[club]
        try career.openRetention()
        let office = try XCTUnwrap(career.staffOffice)
        // The retention meeting can place either coach into a new job before the next game.
        let people = office.candidates + office.staffs.flatMap { $0 }
        let outgoing = try XCTUnwrap(people.first { $0.id == current.id })
        let incoming = try XCTUnwrap(people.first { $0.id == new.id })
        XCTAssertEqual(outgoing.games, played)
        XCTAssertEqual(outgoing.wins, before.wins)
        XCTAssertEqual(incoming.games, final.wins + final.losses + final.ties - played)
        XCTAssertEqual(incoming.wins, final.wins - before.wins)
    }

    func testOlderRecordsOnlyCreditKnownTenuresOnce() throws {
        var career = Career(seed: 891)
        let club = career.openings[0], rival = (club + 1) % career.clubs.count
        try career.acceptJob(club)
        let oc = try XCTUnwrap(career.staffMember(.offense, club: club))
        let fixtures = [Fixture(id: 0, week: 1, home: club, away: rival, homeScore: 24, awayScore: 3),
                        Fixture(id: 1, week: 2, home: rival, away: club, homeScore: 7, awayScore: 7),
                        Fixture(id: 2, week: 19, home: club, away: rival, homeScore: 14, awayScore: 7)]
        career.schedule = fixtures
        career.staffOffice?.creditsGamesAsPlayed = nil
        career.staffOffice?.record(oc, at: club, from: nil, year: career.year)
        var offseason = career
        offseason.market?.phase = .retention
        offseason.restoreStaffRecords()
        XCTAssertEqual(offseason.staffMember(.head, club: club)?.games, 0)
        career.restoreStaffRecords()
        career.restoreStaffRecords()
        XCTAssertEqual(career.staffMember(.head, club: club)?.recordSummary, "1 win in 2 regular-season games on staff")
        XCTAssertEqual(career.staffMember(.offense, club: club)?.games, 0)
        XCTAssertTrue(career.staffMember(.offense, club: club)?.recordSummary.contains("Earlier games unverified") == true)
        XCTAssertEqual(career.staffMember(.head, club: rival)?.games, 2)
        XCTAssertEqual(career.staffMember(.head, club: rival)?.wins, 0)
    }

    func testCoordinatorOfferShowsWhichCoachActuallyCallsPlays() throws {
        var initial = Career(seed: 27)
        let club = initial.openings[0]
        try initial.acceptJob(club)
        initial.staffOffice?.budgets[club] = 40_000
        let candidate = try XCTUnwrap(initial.staffOffice?.candidates.first { $0.role == .offense && $0.attack != initial.clubs[club].plan.offense })
        let head = try XCTUnwrap(initial.staffOffice?.staffs[club].firstIndex { $0.role == .head })
        let route = StaffHireRoute.available(candidate.id, as: .offense)
        for calls in [true, false] {
            var game = initial
            game.staffOffice?.staffs[club][head].callsOffense = calls
            game.refreshScheme(club)
            let before = game
            let preview = try XCTUnwrap(game.previewStaffHire(route))
            XCTAssertEqual(game, before)
            XCTAssertNil(preview.replacement)
            XCTAssertEqual(preview.caller.role, calls ? .head : .offense)
            let status = calls ? "same scheme" : "new scheme, 40% familiar"
            XCTAssertTrue(preview.summary.contains { $0.contains("calls plays") && $0.contains(status) })
            XCTAssertEqual(preview.hire.salary, candidate.salary)
            try game.hire(candidate.id, for: .offense)
            XCTAssertEqual(game.clubs[club].plan.offense, preview.caller.attack)
            XCTAssertEqual(game.staffOffice?.offensiveCaller(at: club), preview.caller)
            XCTAssertEqual(game.staffProfile(for: candidate, at: club).contains("familiar"), !calls)
            XCTAssertEqual(game.staffOffice?.payroll(at: club), preview.payroll)
            XCTAssertEqual(game.clubs[club].players, before.clubs[club].players)
        }
    }

    func testPromotionQuotesInstalledSalaryAndNamesTheActualReplacement() throws {
        var spring = Career(seed: 11)
        let club = spring.openings[0]
        try spring.acceptJob(club)
        let rival = (club + 1) % spring.clubs.count
        for source in [club, rival] {
            var game = spring
            let coach = try XCTUnwrap(game.staffMember(.defense, club: source))
            let route = StaffHireRoute.promotion(coach.id, from: source)
            if source != club { XCTAssertNil(game.previewStaffHire(route)) }
            game.market?.phase = .retention
            game.staffOffice?.budgets[club] = 40_000
            game.staffOffice?.budgets[source] = 40_000
            let before = try XCTUnwrap(game.staffOffice?.payroll(at: club))
            let preview = try XCTUnwrap(game.previewStaffHire(route))
            let replacement = try XCTUnwrap(preview.replacement)
            XCTAssertTrue(preview.canHire)
            XCTAssertGreaterThan(preview.hire.salary, coach.salary)
            XCTAssertEqual(preview.caller.role, .offense)
            XCTAssertEqual(preview.replacementClub, game.clubs[source].name)
            var blocked = game
            blocked.staffOffice?.budgets[source] = 0
            let blockedPreview = try XCTUnwrap(blocked.previewStaffHire(route))
            XCTAssertEqual(blockedPreview.blockedClub, game.clubs[source].name)
            let blockedBefore = blocked
            XCTAssertThrowsError(try blocked.appointHeadCoach(coach.id, from: source))
            XCTAssertEqual(blocked, blockedBefore)
            try game.appointHeadCoach(coach.id, from: source)
            XCTAssertEqual(game.staffMember(.head, club: club), preview.hire)
            XCTAssertEqual(game.staffMember(.defense, club: source), replacement)
            XCTAssertEqual(game.staffOffice?.payroll(at: club), before + preview.change)
            XCTAssertEqual(game.staffOffice?.offensiveCaller(at: club), preview.caller)
            XCTAssertEqual(game.clubs[club].plan.defense, preview.defensiveCoordinator.defense)
        }
    }
}
