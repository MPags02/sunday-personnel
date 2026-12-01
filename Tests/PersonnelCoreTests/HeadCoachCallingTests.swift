import XCTest
@testable import PersonnelCore

final class HeadCoachCallingTests: XCTestCase {
    func testEquivalentFundedAppointmentsHaveTheSameCallerWithTheSameSevenStaff() throws {
        var counts = [StaffRole: Int]()
        var headCalls = Set<Bool>()
        for (seed, opening) in [(UInt64(76122), 0), (52917, 1)] {
            var start = Career(seed: seed)
            let club = start.openings[opening]
            try start.acceptJob(club)
            let staff = try XCTUnwrap(start.staffOffice)
            for coach in staff.candidates where [.offense, .defense, .special].contains(coach.role) {
                var direct = start, promoted = start
                let incumbent = try XCTUnwrap(start.staffMember(coach.role, club: club))
                let head = StaffHireRoute.available(coach.id, as: .head)
                let forecast = try XCTUnwrap(direct.previewStaffHire(head))
                XCTAssertTrue(forecast.canHire)
                try direct.fillStaffJob(head)
                try promoted.hire(coach.id, for: coach.role)
                try promoted.appointHeadCoach(coach.id, from: club)
                if promoted.staffMember(coach.role, club: club)?.id != incumbent.id {
                    try promoted.hire(incumbent.id, for: coach.role)
                }
                let later = try XCTUnwrap(promoted.staffOffice)
                let installed = try XCTUnwrap(direct.staffOffice)
                XCTAssertEqual(installed.staffs[club].map(\.id), later.staffs[club].map(\.id))
                XCTAssertEqual(installed.payroll(at: club), later.payroll(at: club))
                XCTAssertEqual(direct.clubs[club].players, promoted.clubs[club].players)
                XCTAssertEqual(later.offensiveCaller(at: club)?.id, forecast.caller.id)
                XCTAssertEqual(direct.clubs[club].plan.offense, promoted.clubs[club].plan.offense)
                XCTAssertEqual(forecast.hire.callsOffense, coach.role == .offense && coach.callsOffense)
                counts[coach.role, default: 0] += 1
                if coach.role == .offense { headCalls.insert(forecast.hire.callsOffense) }
            }
        }
        XCTAssertEqual(counts, [.offense: 8, .defense: 8, .special: 8])
        XCTAssertEqual(headCalls, [false, true])
    }

    func testDocumentedOffensiveExperienceAllowsAFormerCoordinatorToKeepHisChoice() throws {
        var game = Career(seed: 76122)
        let club = game.openings[0]
        try game.acceptJob(club)
        let initial = try XCTUnwrap(game.staffOffice)
        for willing in [false, true] {
            var office = initial
            let i = try XCTUnwrap(office.candidates.firstIndex { $0.role == .defense })
            office.candidates[i].callsOffense = willing
            let candidate = office.candidates[i]
            let offer = StaffHireRoute.available(candidate.id, as: .head)
            XCTAssertEqual(office.appointment(offer, at: club, year: game.year)?.hire.callsOffense, false)
            var earlier = candidate
            earlier.role = .offense
            office.record(earlier, at: (club + 1) % 32, from: nil, year: game.year - 2)
            let reopened = try JSONDecoder().decode(StaffOffice.self, from: JSONEncoder().encode(office))
            XCTAssertEqual(reopened.appointment(offer, at: club, year: game.year)?.hire.callsOffense, willing)
        }
    }

    func testEstablishedHeadCoachRetainsHisCallingArrangement() throws {
        let game = Career(seed: 76122)
        let club = game.openings[0]
        let office = try XCTUnwrap(game.staffOffice)
        for role in [true, false] {
            var copy = office
            let i = try XCTUnwrap(copy.candidates.firstIndex { $0.role == .head })
            copy.candidates[i].callsOffense = role
            let person = copy.candidates[i]
            let result = try XCTUnwrap(copy.appointment(.available(person.id, as: .head), at: club, year: game.year))
            XCTAssertEqual(result.hire.callsOffense, role)
            XCTAssertEqual(result.office.offensiveCaller(at: club)?.role, role ? .head : .offense)
        }
    }
}
