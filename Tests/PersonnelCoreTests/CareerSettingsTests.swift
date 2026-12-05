import XCTest
@testable import PersonnelCore

final class CareerSettingsTests: XCTestCase {
    func testSettingsRoundTripAndLegacySavesUseStandard() throws {
        let legacy = Career(seed: 918)
        let decoder = PropertyListDecoder()
        let encoder = PropertyListEncoder()
        let loaded = try decoder.decode(Career.self, from: encoder.encode(legacy))
        XCTAssertNil(loaded.creationSettings)
        XCTAssertEqual(loaded.effectiveSettings, CareerSettings())
        XCTAssertFalse(loaded.isJobSecure)
        var explicit = Career(seed: 918, settings: CareerSettings(difficulty: .challenging, sandbox: true))
        try explicit.acceptJob(explicit.openings[0])
        let saved = try decoder.decode(Career.self, from: encoder.encode(explicit))
        XCTAssertEqual(saved.creationSettings, explicit.creationSettings)
        XCTAssertTrue(saved.isJobSecure)
        XCTAssertFalse(saved.staffOffice?.secureJob ?? true)

        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(legacy)
        try disk.save(explicit)
        XCTAssertEqual(try disk.shelfEntry(for: legacy.id).settings, CareerSettings())
        XCTAssertEqual(try disk.shelfEntry(for: explicit.id).settings, explicit.effectiveSettings)
        XCTAssertEqual(try disk.shelfOverview(for: explicit.id).settings, explicit.effectiveSettings.label)
        try FileManager.default.removeItem(at: directory.appendingPathComponent(explicit.id.uuidString + ".summary"))
        XCTAssertEqual(try disk.shelfEntry(for: explicit.id).settings, explicit.effectiveSettings)
        XCTAssertEqual(try disk.shelfOverview(for: explicit.id).settings, explicit.effectiveSettings.label)
    }

    func testFirstAppointmentUsesSameLeagueAndRandomStateForEveryPreset() throws {
        let id = UUID()
        let standard = try Career.firstAppointment(seed: 918, id: id)
        for difficulty in [CareerDifficulty.relaxed, .challenging] {
            let settings = CareerSettings(difficulty: difficulty, sandbox: true)
            let game = try Career.firstAppointment(seed: 918, id: id, settings: settings)
            XCTAssertEqual(game.effectiveSettings, settings)
            XCTAssertEqual(game.random, standard.random)
            XCTAssertEqual(game.clubs, standard.clubs)
            XCTAssertEqual(game.offices, standard.offices)
            XCTAssertEqual(game.openings, standard.openings)
            XCTAssertEqual(game.history, standard.history)
            XCTAssertEqual(game.schedule, standard.schedule)
            XCTAssertEqual(game.draft, standard.draft)
        }
    }

    func testScoutingWidthChangesForTheHumanOnly() throws {
        func career(_ difficulty: CareerDifficulty) throws -> Career {
            var game = Career(seed: 918, settings: CareerSettings(difficulty: difficulty))
            try game.acceptJob(game.openings[0])
            return game
        }
        let standard = try career(.standard)
        let relaxed = try career(.relaxed)
        let challenging = try career(.challenging)
        let user = try XCTUnwrap(standard.userClub)
        let rival = (user + 1) % standard.clubs.count
        let owned = try XCTUnwrap(standard.clubs[user].players.first)
        let scouted = try XCTUnwrap(standard.clubs[rival].players.first)
        let baseline = standard.proScoutingReport(for: scouted, observer: user)
        let narrower = relaxed.proScoutingReport(for: scouted, observer: user)
        let wider = challenging.proScoutingReport(for: scouted, observer: user)
        XCTAssertLessThan(narrower.high - narrower.low, baseline.high - baseline.low)
        XCTAssertGreaterThan(wider.high - wider.low, baseline.high - baseline.low)
        for (game, report) in [(relaxed, narrower), (challenging, wider)] {
            XCTAssertEqual(report.assessment, baseline.assessment)
            XCTAssertFalse(report.known)
            XCTAssertEqual(game.proScoutingReport(for: owned, observer: user).range, String(owned.grade))
            XCTAssertEqual(game.proScoutingReport(for: owned, observer: rival).range,
                           standard.proScoutingReport(for: owned, observer: rival).range)
            XCTAssertEqual(game.staffSkills(of: scouted, for: user), standard.staffSkills(of: scouted, for: user))
        }

        let prospect = Prospect(athlete: scouted, school: "State", collegeSnaps: 400, collegeNote: "")
        let director = standard.proScoutQuality(for: prospect.athlete.position, club: user)
        let estimate = prospect.scoutingEstimate(observer: user, role: nil, scoutQuality: director)
        XCTAssertEqual(standard.prospectEstimate(for: prospect, observer: user), estimate)
        XCTAssertEqual(relaxed.prospectEstimate(for: prospect, observer: user).midpoint, estimate.midpoint)
        XCTAssertLessThan(relaxed.prospectEstimate(for: prospect, observer: user).uncertainty, estimate.uncertainty)
        XCTAssertGreaterThan(challenging.prospectEstimate(for: prospect, observer: user).uncertainty, estimate.uncertainty)
        XCTAssertEqual(challenging.prospectEstimate(for: prospect, observer: rival),
                       standard.prospectEstimate(for: prospect, observer: rival))
    }

    func testOwnerReviewUsesTheHumanHorizonAndSandboxProtectsOnlyTheHuman() throws {
        func review(_ difficulty: CareerDifficulty, sandbox: Bool = false) throws -> Career {
            var game = Career(seed: 918, settings: CareerSettings(difficulty: difficulty, sandbox: sandbox))
            let user = game.openings[0]
            let rival = (user + 1) % game.clubs.count
            let champion = (rival + 1) % game.clubs.count
            try game.acceptJob(user)
            for id in game.clubs.indices {
                game.offices[id].targetWins = 0
                game.offices[id].patience = 2
            }
            game.offices[user].targetWins = 8
            game.offices[rival].targetWins = 8
            game.staffOffice?.pressure[rival] = 1
            game.week = 23
            game.market?.phase = .review
            game.history = [SeasonFinish(year: game.year, champion: champion, runnerUp: rival,
                                         standings: Standings.table(game.schedule))]
            XCTAssertEqual(game.humanReviewHorizon(for: user), difficulty.reviewHorizon(2))
            XCTAssertEqual(game.ownershipReport(for: user).pressure,
                           difficulty == .challenging && !sandbox ? "Retention meeting · Dismissal pending" :
                               "Retention meeting · Job secure")
            game.reviewOffices()
            XCTAssertEqual(game.staffOffice?.pressure[rival], 0)
            XCTAssertTrue(game.offices[rival].reason.hasPrefix("Ownership opened the job"))
            return game
        }
        let standard = try review(.standard)
        XCTAssertNotNil(standard.userClub)
        XCTAssertEqual(try review(.relaxed).userClub, standard.userClub)
        let dismissed = try review(.challenging)
        XCTAssertNil(dismissed.userClub)
        XCTAssertTrue(dismissed.vacancyOwnerDecision?.contains("1-season review") == true)
        XCTAssertEqual(try review(.challenging, sandbox: true).userClub, standard.userClub)
    }
}
