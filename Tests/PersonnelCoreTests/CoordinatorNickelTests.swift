import XCTest
@testable import PersonnelCore

/// #74: a defensive coordinator's base personnel is his own preference; his teaching sets how fast a new defense goes in.
final class CoordinatorNickelTests: XCTestCase {
    private func coordinators(_ career: Career) -> [StaffMember] {
        guard let office = career.staffOffice else { return [] }
        return (office.staffs.flatMap { $0 } + office.candidates).filter { $0.role == .defense }
    }

    func testTeachingNoLongerSetsBaseNickel() throws {
        var career = Career(seed: 74_001)
        try career.acceptJob(career.openings[0])
        let coaches = coordinators(career)
        XCTAssertGreaterThan(coaches.count, 32)
        for coach in coaches.prefix(12) {
            var stronger = coach, weaker = coach
            stronger.teaching = 93
            weaker.teaching = 46
            XCTAssertEqual(stronger.baseNickelRate, weaker.baseNickelRate)
            XCTAssertEqual(stronger.baseNickelRate, coach.baseNickelRate)
        }
        for family in Coverage.allCases {
            let rates = coaches.filter { $0.defense == family }.map(\.baseNickelRate)
            guard rates.count > 4 else { continue }
            XCTAssertGreaterThan(try XCTUnwrap(rates.max()) - (try XCTUnwrap(rates.min())), 0.08, "\(family)")
            XCTAssertTrue(rates.allSatisfy { abs($0 - StaffMember.schemeNickelRate(family)) <= StaffMember.nickelLeanSpread })
        }
    }

    func testTheSamePreferenceFollowsTheCoachIntoTheGameAndTheCornerMarket() throws {
        var career = Career(seed: 74_002)
        let club = career.openings[0]
        try career.acceptJob(club)
        let random = career.random
        let options = coordinators(career).filter { candidate in
            career.staffOffice?.candidates.contains { $0.id == candidate.id } == true &&
                career.previewStaffHire(.available(candidate.id, as: .defense))?.canHire == true
        }
        XCTAssertEqual(career.random, random)
        let low = try XCTUnwrap(options.min { $0.baseNickelRate - StaffMember.schemeNickelRate($0.defense) < $1.baseNickelRate - StaffMember.schemeNickelRate($1.defense) })
        let high = try XCTUnwrap(options.max { $0.baseNickelRate - StaffMember.schemeNickelRate($0.defense) < $1.baseNickelRate - StaffMember.schemeNickelRate($1.defense) })
        for coach in [low, high] {
            var game = career
            try game.hire(coach.id, for: .defense)
            XCTAssertEqual(game.clubs[club].plan.baseNickelRate, coach.baseNickelRate)
            XCTAssertEqual(Position.cb.startingJobs(in: game.clubs[club].plan), coach.baseNickelRate >= 0.62 ? 3 : 2)
            XCTAssertTrue(game.staffProfile(for: coach, at: club).contains("nickel \(Int((coach.baseNickelRate * 100).rounded()))%"))
        }
    }

    func testTeachingSetsTheWeeksToInstallANewDefense() throws {
        var career = Career(seed: 74_003)
        let club = career.openings[0]
        try career.acceptJob(club)
        let current = career.clubs[club].plan.defense
        let candidates = try XCTUnwrap(career.staffOffice?.candidates)
        let index = try XCTUnwrap(candidates.firstIndex {
            $0.role == .defense && $0.defense != current && career.previewStaffHire(.available($0.id, as: .defense))?.canHire == true
        })
        let coach = candidates[index]
        var installWeeks: [Int] = []
        for (teaching, weeks) in [(46, 11), (70, 9), (93, 8)] {
            var game = career
            game.staffOffice?.candidates[index].teaching = teaching
            let route = StaffHireRoute.available(coach.id, as: .defense)
            let quote = try XCTUnwrap(game.previewStaffHire(route))
            XCTAssertTrue(quote.summary.contains { $0.contains("new scheme, 40% familiar, ~\(weeks) weeks to install") }, "\(quote.summary)")
            try game.fillStaffJob(route)
            XCTAssertEqual(game.clubs[club].plan.baseNickelRate, coach.baseNickelRate)
            XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, 0.4)
            var played = 0
            while (game.clubs[club].plan.defensiveFamiliarity ?? 1) < 1 {
                game.practiceInstalledSchemes(for: [club])
                played += 1
            }
            XCTAssertEqual(game.clubs[club].plan.offensiveFamiliarity ?? 1, 1)
            installWeeks.append(played)
        }
        XCTAssertEqual(installWeeks, [11, 9, 8])
    }

    func testAnOlderCareersIncumbentKeepsHisRateThroughAnUnrelatedHireAndReopening() throws {
        var game = Career(seed: 74_004)
        let club = game.openings[0]
        try game.acceptJob(club)
        var office = try XCTUnwrap(game.staffOffice)
        office.nickelLeansRecorded = nil
        for team in office.staffs.indices {
            for index in office.staffs[team].indices { office.staffs[team][index].nickelLean = nil }
        }
        game.staffOffice = office
        game.clubs[club].plan.nickelRate = 0.831
        let rival = (club + 1) % game.clubs.count
        let rivalRate = try XCTUnwrap(game.clubs[rival].plan.nickelRate)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(game)
        var restored = try disk.load(game.id)
        XCTAssertEqual(restored.random, game.random)
        XCTAssertEqual(restored.staffOffice?.nickelLeansRecorded, true)
        XCTAssertEqual(try XCTUnwrap(restored.staffMember(.defense, club: club)).baseNickelRate, 0.831, accuracy: 1e-9)
        XCTAssertEqual(try XCTUnwrap(restored.staffMember(.defense, club: rival)).baseNickelRate, rivalRate, accuracy: 1e-9)
        let medical = try XCTUnwrap(restored.staffOffice?.candidates.first {
            $0.role == .medical && restored.previewStaffHire(.available($0.id, as: .medical))?.canHire == true
        })
        try restored.hire(medical.id, for: .medical)
        XCTAssertEqual(try XCTUnwrap(restored.clubs[club].plan.nickelRate), 0.831, accuracy: 1e-9)
        try disk.save(restored)
        let reopened = try disk.load(restored.id)
        XCTAssertEqual(reopened.staffOffice, restored.staffOffice)
        XCTAssertEqual(reopened.clubs[club].plan, restored.clubs[club].plan)
    }
}
