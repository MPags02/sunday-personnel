import XCTest
@testable import PersonnelCore

final class SupportStaffReviewTests: XCTestCase {
    func testNewHeadCanUpgradeAllFourDepartmentsWithinTheBudget() throws {
        var career = Career(seed: 398)
        let user = try XCTUnwrap(career.openings.first)
        try career.acceptJob(user)
        let rival = (user + 1) % career.clubs.count
        let finish = SeasonFinish(year: career.year, champion: 0, runnerUp: 1, standings: Standings.table(career.schedule))
        career.history = [finish]
        var office = try XCTUnwrap(career.staffOffice)
        let roles: [StaffRole] = [.special, .development, .scouting, .medical]
        for index in office.staffs[rival].indices where roles.contains(office.staffs[rival][index].role) {
            office.staffs[rival][index].teaching = 50
            office.staffs[rival][index].adaptation = 50
            office.staffs[rival][index].evaluation = 50
        }
        for index in office.candidates.indices where roles.contains(office.candidates[index].role) {
            office.candidates[index].teaching = 80
            office.candidates[index].adaptation = 80
            office.candidates[index].evaluation = 80
        }
        let before = office
        office.budgets[rival] = office.payroll(at: rival)
        XCTAssertTrue(career.reviewSupportStaff(&office, newHeads: [rival], protecting: user, year: career.year).isEmpty)

        office.budgets[rival] += 1_400
        let changed = career.reviewSupportStaff(&office, newHeads: [user, rival], protecting: user, year: career.year)
        XCTAssertEqual(changed, [rival])
        XCTAssertEqual(office.staffs[user], before.staffs[user])
        XCTAssertEqual(office.candidates.count, before.candidates.count)
        XCTAssertLessThanOrEqual(office.payroll(at: rival), office.budgets[rival])
        for role in roles {
            let incumbent = try XCTUnwrap(before.activeMember(role, at: rival))
            let replacement = try XCTUnwrap(office.activeMember(role, at: rival))
            XCTAssertNotEqual(incumbent.id, replacement.id)
            XCTAssertTrue(office.candidates.contains { $0.id == incumbent.id })
            XCTAssertTrue(office.appointments?.contains {
                $0.club == rival && $0.year == career.year && $0.person == replacement.id && $0.role == role
            } == true)
        }
    }

    func testEstablishedHeadCanUpgradeMedicalAtTheSamePayAfterTwoSeasons() throws {
        var career = Career(seed: 399)
        let user = try XCTUnwrap(career.openings.first)
        try career.acceptJob(user)
        let rival = (user + 1) % career.clubs.count
        let standings = Standings.table(career.schedule)
        let finish = SeasonFinish(year: career.year, champion: 0, runnerUp: 1, standings: standings)
        var office = try XCTUnwrap(career.staffOffice)
        let current = try XCTUnwrap(office.staffs[rival].firstIndex { $0.role == .medical })
        office.staffs[rival][current].teaching = 80
        office.staffs[rival][current].adaptation = 80
        office.staffs[rival][current].evaluation = 50
        let incumbent = office.staffs[rival][current]
        let candidate = try XCTUnwrap(office.candidates.firstIndex { $0.role == .medical })
        office.candidates[candidate].teaching = 60
        office.candidates[candidate].adaptation = 70
        office.candidates[candidate].evaluation = 80
        let replacement = office.candidates[candidate]
        office.candidates = [replacement]
        office.budgets[rival] = office.payroll(at: rival)
        XCTAssertEqual(replacement.salary, incumbent.salary)
        career.history = [finish]
        XCTAssertTrue(career.reviewSupportStaff(&office, newHeads: [], protecting: user, year: career.year).isEmpty)

        career.history = [SeasonFinish(year: career.year - 1, champion: 0, runnerUp: 1, standings: standings), finish]
        // Skip other clubs in this fixture so the rival is the only buyer.
        for club in career.clubs.indices where club != rival { office.budgets[club] = 0 }
        career.staffOffice = office
        career.reviewOffices()
        XCTAssertEqual(career.staffMember(.medical, club: rival)?.id, replacement.id)
        XCTAssertEqual(career.clubs[rival].plan.recovery, 0.80)
        XCTAssertEqual(career.staffMember(.medical, club: user), office.activeMember(.medical, at: user))
    }
}
