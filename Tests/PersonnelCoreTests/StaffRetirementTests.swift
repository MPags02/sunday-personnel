import XCTest
@testable import PersonnelCore

final class StaffRetirementTests: XCTestCase {
    private func career() throws -> (Career, Int) {
        var game = Career(seed: 574)
        let user = try XCTUnwrap(game.openings.first)
        try game.acceptJob(user)
        return (game, user)
    }

    func testAnOldRivalCoachRetiresAndHisClubAppointsSomeoneElse() throws {
        let (game, user) = try career()
        var front = try XCTUnwrap(game.staffOffice)
        let rival = try XCTUnwrap(game.clubs.indices.first { $0 != user })
        for role in StaffRole.allCases {
            let index = try XCTUnwrap(front.staffs[rival].firstIndex { $0.role == role })
            front.staffs[rival][index].born = game.year - 74
        }
        let old = Set(front.staffs[rival].map(\.id))
        let own = front.staffs[user]
        var changed: Set<Int> = []
        for season in 0..<12 { changed.formUnion(game.retireStaff(&front, protecting: user, year: game.year + season)) }

        XCTAssertTrue(changed.contains(rival))
        XCTAssertFalse(changed.contains(user))
        // The GM's staff is his to change: same people, whatever their ages.
        XCTAssertEqual(front.staffs[user].map(\.id), own.map(\.id))
        let staff = front.staffs[rival]
        XCTAssertEqual(staff.map(\.role), StaffRole.allCases)
        let gone = old.subtracting(staff.map(\.id))
        XCTAssertGreaterThanOrEqual(gone.count, 5, "twelve springs at 74 and older")
        // A retired coach leaves the league: he is on no staff and not in the pool.
        for id in gone {
            XCTAssertFalse(front.candidates.contains { $0.id == id })
            XCTAssertFalse(front.staffs.contains { $0.contains { $0.id == id } })
        }
        XCTAssertLessThanOrEqual(front.payroll(at: rival), front.budgets[rival])
        for person in staff where !old.contains(person.id) {
            XCTAssertTrue(front.appointments?.contains { $0.club == rival && $0.person == person.id } == true)
        }
    }

    func testThePoolTurnsOverWithoutTouchingTheSharedStream() throws {
        let (game, user) = try career()
        var front = try XCTUnwrap(game.staffOffice)
        let firstID = front.nextID
        var again = front
        for season in 0..<10 { _ = game.retireStaff(&front, protecting: user, year: game.year + season) }
        for season in 0..<10 { _ = game.retireStaff(&again, protecting: user, year: game.year + season) }
        XCTAssertEqual(front, again, "the same league and seasons give the same retirements")
        XCTAssertEqual(front.nextID, firstID + 10 * StaffRole.allCases.count)
        for role in StaffRole.allCases {
            let pool = front.candidates.filter { $0.role == role }
            XCTAssertFalse(pool.isEmpty)
            XCTAssertLessThanOrEqual(pool.count, Career.candidatesKeptPerRole)
        }
        XCTAssertTrue(front.candidates.contains { $0.id >= firstID })
        let everyone = front.staffs.flatMap { $0 } + front.candidates
        XCTAssertEqual(Set(everyone.map(\.id)).count, everyone.count)
        XCTAssertTrue(everyone.allSatisfy { $0.born != nil })
    }

    func testACoachFromAnOlderSaveShowsTheAgeHisFirstReviewFiles() throws {
        let (game, user) = try career()
        var front = try XCTUnwrap(game.staffOffice)
        // A new league files every age at once.
        XCTAssertTrue((front.staffs.flatMap { $0 } + front.candidates).allSatisfy { $0.born != nil })
        // An older save has none on file. It opens as it was saved, and the first review files the age shown until then.
        front.staffs[user][0].born = nil
        let coach = front.staffs[user][0]
        let saved = try JSONDecoder().decode(StaffMember.self, from: JSONEncoder().encode(coach))
        XCTAssertEqual(saved, coach)
        XCTAssertNil(saved.born)
        let shown = game.age(of: coach)
        XCTAssertTrue((32...62).contains(shown))
        _ = game.retireStaff(&front, protecting: user, year: game.year)
        XCTAssertEqual(front.staffs[user][0].born, game.year - shown)
        XCTAssertTrue(game.recordSummary(for: coach).hasPrefix("Age \(shown) · "))
    }

    func testNobodyRetiresBeforeSixty() {
        XCTAssertEqual(StaffMember.retirementChance(age: 59), 0)
        XCTAssertEqual(StaffMember.retirementChance(age: 60), 0.08, accuracy: 1e-9)
        XCTAssertLessThan(StaffMember.retirementChance(age: 64), StaffMember.retirementChance(age: 70))
        XCTAssertLessThanOrEqual(StaffMember.retirementChance(age: 90), 0.7)
    }
}
