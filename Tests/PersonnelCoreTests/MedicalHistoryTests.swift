import XCTest
@testable import PersonnelCore

final class MedicalHistoryTests: XCTestCase {
    func testLateReviewClearsEarlyOnTimeOrLateWithoutChangingTheInitialEstimate() throws {
        let team = Career(seed: 19).clubs[0]
        for adjustment in -1...1 {
            var player = team.depth(at: .qb)[0]
            player.weeksOut = 4
            let follow = MedicalFollowUp(position: .qb, otherStarters: [], adjustment: adjustment)
            var reports: [Int: [InjuryRecord]]? = [player.id: [.init(year: 2026, week: 3, club: 0, expectedWeeks: 4, preseason: false, followUp: follow)]]
            for elapsed in 1...(4 + adjustment) {
                XCTAssertGreaterThan(player.weeksOut, 0)
                InjuryRecord.recover(&player, weeks: 1, date: "After 2026 Week \(3 + elapsed)", reports: &reports)
                if elapsed == 1 { XCTAssertEqual(player.weeksOut, 3) }
            }
            XCTAssertEqual(player.weeksOut, 0)
            let record = try XCTUnwrap(reports?[player.id]?.last)
            XCTAssertEqual(record.expectedWeeks, 4)
            XCTAssertEqual(record.followUp?.elapsed, 4 + adjustment)
            XCTAssertEqual(record.followUp?.clearance, "After 2026 Week \(7 + adjustment)")
            InjuryRecord.recover(&player, weeks: 1, date: "Later", reports: &reports)
            XCTAssertEqual(reports?[player.id]?.last, record)
        }
    }

    func testReserveCoverUsesActualSnapsAndTheGMCanKeepTheNewStarter() throws {
        var career = Career(seed: 448)
        let club = career.openings[2]
        try career.acceptJob(club)
        let qbs = career.clubs[club].depth(at: .qb)
        let starter = qbs[0], backup = qbs[1]
        let gameWeek = try XCTUnwrap(career.schedule.first { $0.week == 1 && $0.includes(club) })
        var incident = PlayEvent(id: 1, quarter: 3, seconds: 30, offenseID: club, down: 1, toGo: 10, spot: 40, kind: .sack, yards: -5)
        incident.injuredID = starter.id
        incident.recoveryWeeks = 2
        career.recordInjury(incident, home: gameWeek.home, away: gameWeek.away, preseason: false)
        career.updateAvailability([starter.id: 2])
        try career.placeOnIR(starter.id)
        try career.advanceWeek()
        let file = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.first?.followUp)
        let line = try XCTUnwrap(career.latestGame?.players[backup.id])
        XCTAssertGreaterThan(line.attempts, 0)
        XCTAssertEqual(file.games, 1)
        XCTAssertEqual(file.cover[backup.id]?.snaps, line.snaps - (line.specialSnaps ?? 0))
        XCTAssertNil(file.clearance)
        try career.advanceWeek()
        let saved = try PropertyListEncoder().encode(career)
        career = try PropertyListDecoder().decode(Career.self, from: saved)
        XCTAssertTrue(career.market?.reserves?.injured[club]?.contains { $0.id == starter.id && $0.weeksOut == 0 } == true)
        try career.activateReserve(starter.id)
        career.clubs[club].move(backup.id, to: 0)
        XCTAssertEqual(career.clubs[club].depth(at: .qb).first?.id, backup.id)
        let first = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.first)
        XCTAssertEqual(first.followUp?.clearance, "After \(career.year) Week 2")
        XCTAssertTrue(career.medicalHistory(for: starter.id)[0].contains(backup.name))

        // Stage a new injury with the promoted quarterback available. He may have been hurt in week two.
        let promoted = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == backup.id })
        career.clubs[club].players[promoted].weeksOut = 0
        incident.recoveryWeeks = 1
        career.recordInjury(incident, home: gameWeek.home, away: gameWeek.away, preseason: false)
        XCTAssertEqual(career.injuriesByPlayer?[starter.id]?.first, first)
        XCTAssertEqual(career.medicalHistory(for: starter.id).count, 2)
        XCTAssertNil(career.injuriesByPlayer?[starter.id]?.last?.followUp?.otherStarters)
    }

    func testSpringClearanceAndUnobservedOlderRecords() throws {
        var career = Career(seed: 90)
        let club = career.openings[0]
        try career.acceptJob(club)
        let id = career.clubs[club].depth(at: .wr)[0].id
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == id })
        career.clubs[club].players[index].weeksOut = 3
        let follow = MedicalFollowUp(position: .wr, otherStarters: [], adjustment: 1)
        let old = try JSONDecoder().decode(InjuryRecord.self, from: Data(#"{"year":2025,"week":6,"club":0,"expectedWeeks":2,"preseason":false}"#.utf8))
        career.injuriesByPlayer = [id: [old, .init(year: career.year, week: 22, club: club, expectedWeeks: 3, preseason: false, followUp: follow)]]
        career.week = 23
        career.market?.phase = .review
        try career.openRetention()
        XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.followUp?.clearance, "Spring \(career.year + 1) · before retention")
        XCTAssertEqual(career.injuriesByPlayer?[id]?.last?.followUp?.elapsed, 4)
        XCTAssertTrue(career.medicalHistory(for: id)[1].contains("Clearance date unrecorded"))
    }

    func testCoverOmitsEstablishedStartersSpecialTeamsWorkAndWeeksWithoutAGame() throws {
        var career = Career(seed: 101)
        let club = career.openings[0], opponent = (club + 1) % 32
        try career.acceptJob(club)
        let receivers = career.clubs[club].depth(at: .wr)
        let starter = receivers[0], reserve = receivers[3]
        let record = InjuryRecord(year: career.year, week: 2, club: club, expectedWeeks: 4, preseason: false,
                                  followUp: MedicalFollowUp(position: .wr, otherStarters: [receivers[1].id, receivers[2].id], adjustment: 0))
        career.injuriesByPlayer = [starter.id: [record]]
        let index = try XCTUnwrap(career.clubs[club].players.firstIndex { $0.id == starter.id })
        career.clubs[club].players[index].weeksOut = 4
        var game = GameRecord(homeID: club, awayID: opponent)
        var scrimmage = PlayerLine()
        scrimmage.snaps = 39
        scrimmage.specialSnaps = 7
        game.players[receivers[1].id] = scrimmage
        game.players[reserve.id] = scrimmage
        var kicking = PlayerLine()
        kicking.snaps = 9
        kicking.specialSnaps = 9
        game.players[receivers[4].id] = kicking
        career.observeMedicalAbsences(in: game)
        career.updateAvailability([:])
        career.updateAvailability([:]) // Bye.
        let follow = try XCTUnwrap(career.injuriesByPlayer?[starter.id]?.first?.followUp)
        XCTAssertEqual(follow.cover.mapValues(\.snaps), [reserve.id: 32])
        XCTAssertEqual(follow.games, 1)
        XCTAssertEqual(follow.elapsed, 2)
    }
}
