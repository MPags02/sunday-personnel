import XCTest
@testable import PersonnelCore

final class ActingCoordinatorTests: XCTestCase {
    private func loss(_ role: StaffRole, headCalls: Bool) throws -> (Career, ActingCoordinator, StaffMember) {
        for seed in UInt64(710)...760 {
            var career = Career(seed: seed)
            try career.acceptJob(career.openings[0])
            let club = try XCTUnwrap(career.userClub)
            guard career.staffMember(.head, club: club)?.callsOffense == headCalls else { continue }
            let departed = try XCTUnwrap(career.staffMember(role, club: club))
            let plan = career.clubs[club].plan
            for site in career.clubs.indices where site != club {
                var front = try XCTUnwrap(career.staffOffice)
                guard front.promote(departed.id, from: club, to: site, year: career.year) else { continue }
                let caretaker = try XCTUnwrap(front.staffs[club].first { $0.role == role })
                let changed = role == .offense ? caretaker.attack != plan.offense : caretaker.defense != plan.defense
                if !changed { continue }
                front.coverDeparture(of: departed, from: club, to: site, year: career.year, plan: plan)
                career.staffOffice = front
                career.refreshScheme(club)
                career.refreshScheme(site)
                return (career, try XCTUnwrap(career.actingCoordinatorJobs.first), caretaker)
            }
        }
        throw StaffError.unavailable
    }

    func testActingDefenderKeepsInstalledDefenseAndGetsHisOwnGameCredit() throws {
        var (career, job, caretaker) = try loss(.defense, headCalls: false)
        let club = job.club
        let initial = career.clubs[club].plan
        let payroll = try XCTUnwrap(career.staffOffice).payroll(at: club)
        XCTAssertNotEqual(caretaker.defense, initial.defense)
        XCTAssertEqual(job.defense, initial.defense)
        XCTAssertTrue(job.coverage(in: career).contains(initial.defense.rawValue))
        XCTAssertTrue(job.departure(in: career).contains(career.clubs[job.destination].name))
        XCTAssertEqual(career.staffOffice?.appointments?.last?.acting, true)
        XCTAssertEqual(career.staffMember(.head, club: job.destination)?.name, job.departedName)

        let unchangedCoach = try XCTUnwrap(career.staffOffice?.candidates.first {
            $0.role == .medical && career.previewStaffHire(.available($0.id, as: .medical))?.canHire == true
        })
        try career.hire(unchangedCoach.id, for: .medical)
        XCTAssertEqual(career.actingCoordinatorJobs.map(\.id), [caretaker.id])
        XCTAssertEqual(career.clubs[club].plan.defensiveFamiliarity, initial.defensiveFamiliarity)
        try career.advanceWeek()
        let saved = try JSONEncoder().encode(career)
        career = try JSONDecoder().decode(Career.self, from: saved)
        XCTAssertEqual(career.staffMember(.defense, club: club)?.games, caretaker.games + 1)
        XCTAssertEqual(career.clubs[club].plan.defense, job.defense)
        let employee = try XCTUnwrap(career.staffOffice?.staffs[club].first { $0.role == .defense })
        XCTAssertEqual(employee.defense, caretaker.defense)
        let route = StaffHireRoute.confirmActing(caretaker.id, as: .defense)
        let quote = try XCTUnwrap(career.previewStaffHire(route))
        XCTAssertTrue(quote.canHire)
        XCTAssertEqual(quote.change, 0)
        XCTAssertTrue(quote.summary.contains { $0.contains("new scheme, 40% familiar") })
        try career.fillStaffJob(route)
        XCTAssertEqual(career.clubs[club].plan.defense, caretaker.defense)
        XCTAssertEqual(career.clubs[club].plan.defensiveFamiliarity, 0.4)
        XCTAssertTrue(career.actingCoordinatorJobs.isEmpty)
        XCTAssertThrowsError(try career.fillStaffJob(route))
        let office = try XCTUnwrap(career.staffOffice)
        XCTAssertEqual(office.payroll(at: club), quote.payroll)
        XCTAssertLessThanOrEqual(payroll, office.budgets[club])
        XCTAssertEqual((office.staffs.flatMap { $0 } + office.candidates).filter { $0.id == caretaker.id }.count, 1)
        XCTAssertEqual(office.appointments?.filter { $0.person == caretaker.id }.map(\.acting), [true, nil])
    }

    func testBothOffensiveCallingArrangementsAndSelectingAnotherCoordinator() throws {
        for headCalls in [false, true] {
            var (career, job, caretaker) = try loss(.offense, headCalls: headCalls)
            let club = job.club
            let before = career.clubs[club].plan
            let head = try XCTUnwrap(career.staffMember(.head, club: club))
            let preview = try XCTUnwrap(career.previewStaffHire(.confirmActing(caretaker.id, as: .offense)))
            XCTAssertEqual(career.staffOffice?.offensiveCaller(at: club)?.id, headCalls ? head.id : caretaker.id)
            XCTAssertEqual(career.clubs[club].plan.offense, job.offense)
            XCTAssertEqual(preview.caller.attack, headCalls ? head.attack : caretaker.attack)
            XCTAssertTrue(job.coverage(in: career).contains(headCalls ? head.name : caretaker.name))
            let candidate = try XCTUnwrap(career.staffOffice?.candidates.first {
                $0.role == .offense && career.previewStaffHire(.available($0.id, as: .offense))?.canHire == true
            })
            let forecast = try XCTUnwrap(career.previewStaffHire(.available(candidate.id, as: .offense)))
            try career.hire(candidate.id, for: .offense)
            XCTAssertEqual(career.staffMember(.offense, club: club)?.id, candidate.id)
            XCTAssertEqual(career.clubs[club].plan.offense, forecast.caller.attack)
            XCTAssertEqual(career.clubs[club].plan.offensiveFamiliarity, before.offense == forecast.caller.attack ? before.offensiveFamiliarity : 0.4)
            XCTAssertEqual(career.staffOffice?.candidates.filter { $0.id == caretaker.id }.count, 1)
            XCTAssertTrue(career.actingCoordinatorJobs.isEmpty)
            XCTAssertNil(career.previewStaffHire(.confirmActing(caretaker.id, as: .offense)))
        }
    }

    func testChoosingOneOfTwoOpenJobsLeavesTheOtherInterimInPlace() throws {
        var (career, defense, _) = try loss(.defense, headCalls: false)
        let club = defense.club
        let departed = try XCTUnwrap(career.staffMember(.offense, club: club))
        let previous = career.clubs[club].plan
        var office = try XCTUnwrap(career.staffOffice)
        let destination = try XCTUnwrap(career.clubs.indices.first { id in
            id != club && id != defense.destination && office.promote(departed.id, from: club, to: id, year: career.year)
        })
        office.coverDeparture(of: departed, from: club, to: destination, year: career.year, plan: previous)
        career.staffOffice = office
        career.refreshScheme(club)
        let pending = career.actingCoordinatorJobs
        XCTAssertEqual(Set(pending.map(\.role)), [.offense, .defense])
        let attack = try XCTUnwrap(pending.first { $0.role == .offense })
        try career.fillStaffJob(.confirmActing(attack.interim, as: .offense))
        XCTAssertEqual(career.actingCoordinatorJobs.map(\.interim), [defense.interim])
        XCTAssertEqual(career.clubs[club].plan.defense, defense.defense)
        XCTAssertTrue(career.previewStaffHire(.confirmActing(defense.interim, as: .defense))?.canHire == true)
        career.retireGM()
        XCTAssertTrue(career.actingCoordinatorJobs.isEmpty)
        XCTAssertNil(career.previewStaffHire(.confirmActing(defense.interim, as: .defense)))
    }

    func testOlderPermanentAppointmentAndFormerEmployerRemainDistinct() throws {
        var (career, job, caretaker) = try loss(.defense, headCalls: true)
        // Earlier saves recorded a permanent replacement without an interim appointment.
        var old = try XCTUnwrap(career.staffOffice)
        old.actingCoordinators = nil
        let previous = try XCTUnwrap(old.appointments?.indices.last)
        old.appointments?[previous].acting = nil
        var historical = career
        historical.staffOffice = old
        historical.refreshScheme(job.club)
        let loaded = try JSONDecoder().decode(Career.self, from: JSONEncoder().encode(historical))
        XCTAssertTrue(loaded.actingCoordinatorJobs.isEmpty)
        XCTAssertEqual(loaded.clubs[job.club].plan.defense, caretaker.defense)
        XCTAssertNil(loaded.previewStaffHire(.confirmActing(caretaker.id, as: .defense)))

        career.staffOffice?.takeOverActingAppointments(at: job.club, year: career.year)
        career.userClub = nil
        career.refreshScheme(job.club)
        let other = (job.club + 1) % career.clubs.count
        career.openings = [other]
        try career.acceptJob(other)
        XCTAssertTrue(career.actingCoordinatorJobs.isEmpty)
        XCTAssertNil(career.previewStaffHire(.confirmActing(caretaker.id, as: .defense)))
        XCTAssertEqual(career.clubs[job.club].plan.defense, caretaker.defense)
    }
}
