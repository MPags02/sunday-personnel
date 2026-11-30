import XCTest
@testable import PersonnelCore

final class CoordinatorInstallTests: XCTestCase {
    func testTeachingChangesAnUnfinishedInstallIndependentlyOfPersonnel() throws {
        var career = Career(seed: 76_122)
        let club = career.openings[0]
        try career.acceptJob(club)
        let candidates = try XCTUnwrap(career.staffOffice?.candidates)
        let mercer = try XCTUnwrap(candidates.first { $0.name == "Damon Mercer" })
        let burns = try XCTUnwrap(candidates.first { $0.name == "Kwame Burns" })
        XCTAssertEqual(mercer.defense, burns.defense)
        XCTAssertEqual(mercer.baseNickelRate, burns.baseNickelRate, accuracy: 0.002)
        XCTAssertLessThan(mercer.teaching, burns.teaching)

        let index = try XCTUnwrap(candidates.firstIndex { $0.id == mercer.id })
        for (teaching, weeks) in [(46, 11), (70, 9), (93, 8)] {
            var game = career
            game.staffOffice?.candidates[index].teaching = teaching
            let route = StaffHireRoute.available(mercer.id, as: .defense)
            let quote = try XCTUnwrap(game.previewStaffHire(route))
            XCTAssertTrue(quote.summary.contains { $0.contains("40% familiar, ~\(weeks) weeks to install") })
            XCTAssertEqual(quote.defensiveCoordinator.generatedNickelRate, mercer.generatedNickelRate)
            try game.fillStaffJob(route)
            let callingPlan = game.clubs[club].plan
            XCTAssertEqual(callingPlan.baseNickelRate, mercer.baseNickelRate)
            XCTAssertEqual(callingPlan.baseBlitzRate, mercer.baseBlitzRate)
            XCTAssertEqual(callingPlan.defensiveFamiliarity, 0.4)
            for _ in 1..<weeks { game.updateAvailability([:]) }
            XCTAssertLessThan(try XCTUnwrap(game.clubs[club].plan.defensiveFamiliarity), 1)
            game.updateAvailability([:])
            XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, 1)
            XCTAssertEqual(game.clubs[club].plan.offensiveFamiliarity, 1)
            try game.hire(burns.id, for: .defense)
            XCTAssertEqual(game.clubs[club].plan.defensiveFamiliarity, 1)
            XCTAssertEqual(game.clubs[club].plan.baseNickelRate, burns.baseNickelRate)
        }
    }

    func testLegacyIncumbentKeepsHisInstalledRateAfterAnUnrelatedHireAndReopening() throws {
        var game = Career(seed: 76_122)
        let club = game.openings[0]
        try game.acceptJob(club)
        var office = try XCTUnwrap(game.staffOffice)
        let dc = try XCTUnwrap(office.staffs[club].firstIndex { $0.role == .defense })
        office.staffs[club][dc].preferredNickelRate = nil
        for index in office.candidates.indices { office.candidates[index].preferredNickelRate = nil }
        game.staffOffice = office
        game.clubs[club].plan.nickelRate = 0.831
        game.clubs[club].plan.defensiveFamiliarity = 0.68
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(game)
        var restored = try disk.load(game.id)
        XCTAssertEqual(restored.random, game.random)
        let incumbent = try XCTUnwrap(restored.staffMember(.defense, club: club))
        XCTAssertEqual(incumbent.baseNickelRate, 0.831)
        let new = try XCTUnwrap(restored.staffOffice?.candidates.first {
            $0.role == .medical && restored.previewStaffHire(.available($0.id, as: .medical))?.canHire == true
        })
        try restored.hire(new.id, for: .medical)
        XCTAssertEqual(restored.clubs[club].plan.baseNickelRate, 0.831)
        XCTAssertEqual(restored.clubs[club].plan.defensiveFamiliarity, 0.68)
        try disk.save(restored)
        let loaded = try disk.load(restored.id)
        XCTAssertEqual(loaded.staffOffice, restored.staffOffice)
        XCTAssertEqual(loaded.clubs[club].plan, restored.clubs[club].plan)
    }

    func testSameCoverageAndSimilarTeachingCanProjectDifferentCornerJobs() throws {
        var game = Career(seed: 76_214)
        let club = game.openings[0]
        try game.acceptJob(club)
        let options = try XCTUnwrap(game.staffOffice?.candidates)
        let okoro = try XCTUnwrap(options.first { $0.name == "Rory Okoro" })
        let ramirez = try XCTUnwrap(options.first { $0.name == "Morgan Ramírez" })
        XCTAssertEqual(okoro.defense, ramirez.defense)
        XCTAssertEqual(abs(ramirez.teaching - okoro.teaching), 3)
        for (coach, jobs) in [(okoro, 2), (ramirez, 3)] {
            var season = game
            try season.hire(coach.id, for: .defense)
            XCTAssertEqual(Position.cb.startingJobs(in: season.clubs[club].plan), jobs)
            XCTAssertEqual(season.clubs[club].players, game.clubs[club].players)
        }
    }
}
