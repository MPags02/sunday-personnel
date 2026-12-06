import XCTest
@testable import PersonnelCore

final class PlayedSchemeFilmTests: XCTestCase {
    private let homePlan = StaffPlan(offense: .quick, defense: .quarters, aggression: 0.5)
    private let awayPlan = StaffPlan(offense: .spread, defense: .press, aggression: 0.5)

    func testInstalledSystemFollowsActualUnitsIncludingDefensiveScoreAndTwoPointTry() throws {
        var career = Career(seed: 15401)
        let receiver = try XCTUnwrap(career.clubs[0].depth(at: .wr).first)
        let defender = try XCTUnwrap(career.clubs[1].depth(at: .cb).first)
        let kicker = try XCTUnwrap(career.clubs[0].depth(at: .k).first)
        let backup = try XCTUnwrap(career.clubs[0].depth(at: .wr).last)
        var book = GameRecord(homeID: 0, awayID: 1)
        func event(_ id: Int, _ kind: PlayKind) -> PlayEvent {
            PlayEvent(id: id, quarter: 1, seconds: 500, offenseID: 0, down: 1, toGo: 10, spot: 30, kind: kind, yards: 0)
        }
        // An offensive audible and a defensive change of shell do not install a new playbook.
        var snap = event(1, .interception)
        snap.attack = .protected
        snap.coverage = .disguise
        snap.offensiveUnit = [receiver.id]
        snap.defensiveUnit = [defender.id]
        snap.scoringTeam = 1
        snap.points = 6
        snap.scrimmageTry = ScrimmageTry(offense: [defender.id], defense: [receiver.id],
            personnel: ScrimmagePersonnel(twoTightEnds: false, nickel: true), passerID: nil, finisherID: defender.id, interceptedBy: nil)
        book.append(snap)
        var kick = event(2, .punt)
        kick.offensiveUnit = [receiver.id, kicker.id]
        kick.defensiveUnit = [defender.id, backup.id]
        book.append(kick)
        book.append(event(3, .offensivePenalty)) // Dead ball; no participants.
        book.fileSchemeFilm(home: homePlan, away: awayPlan)
        career.statistics = book.players
        career.clubs[0].plan = homePlan
        career.clubs[1].plan = awayPlan
        XCTAssertEqual(career.matchingSchemeSnaps(for: receiver, observer: 0), 1)
        XCTAssertEqual(career.matchingSchemeSnaps(for: receiver, observer: 1), 0)
        XCTAssertEqual(career.matchingSchemeSnaps(for: defender, observer: 1), 1)
        XCTAssertEqual(career.matchingSchemeSnaps(for: defender, observer: 0), 0)
        XCTAssertEqual(career.matchingSchemeSnaps(for: backup, observer: 0), 0)
        XCTAssertEqual(career.matchingSchemeSnaps(for: kicker, observer: 0), 0)
        // Each played both sides, but only one snap in his listed position's unit.
        XCTAssertEqual(book.players[receiver.id]?.schemeSnaps?.values.reduce(0, +), 2)
        XCTAssertEqual(book.players[defender.id]?.schemeSnaps?.values.reduce(0, +), 2)
    }

    func testRegularSeasonFilmSurvivesSchemeChangeAndDiskReload() throws {
        var career = Career(seed: 15401)
        let club = career.openings[0]
        try career.acceptJob(club)
        let old = career.clubs[club].plan
        try career.advanceWeek()
        let book = try XCTUnwrap(career.latestGame)
        let passer = try XCTUnwrap(career.clubs[club].depth(at: .qb).max {
            (book.players[$0.id]?.attempts ?? 0) < (book.players[$1.id]?.attempts ?? 0)
        })
        let first = try XCTUnwrap(book.players[passer.id])
        let oldCount = first.positionSnaps(at: .qb)
        XCTAssertGreaterThan(oldCount, 10)
        for line in book.players.values {
            XCTAssertEqual(line.schemeSnaps?.values.reduce(0, +) ?? 0, line.snaps - (line.specialSnaps ?? 0))
        }
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), oldCount)
        let observer = (club + 1) % career.clubs.count
        career.clubs[observer].plan = old
        career.clubs[club].plan.offense = old.offense == .quick ? .zone : .quick
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), 0)
        try career.advanceWeek()
        let second = try XCTUnwrap(career.latestGame?.players[passer.id])
        XCTAssertGreaterThan(second.positionSnaps(at: .qb), 10)
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), second.positionSnaps(at: .qb))
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: observer), oldCount)
        let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        defer { try? FileManager.default.removeItem(at: directory) }
        let disk = CareerDisk(directory: directory)
        try disk.save(career)
        let reopened = try CareerDisk(directory: directory).load(career.id)
        XCTAssertEqual(reopened.matchingSchemeSnaps(for: passer, observer: club), second.positionSnaps(at: .qb))
        XCTAssertEqual(reopened.matchingSchemeSnaps(for: passer, observer: observer), oldCount)
        XCTAssertEqual(reopened.matchingSchemeSnaps(for: passer, observer: -1), 0)
    }

    func testPreparedFilmKeepsEachClubsSchemeAndArchivedRosterRead() throws {
        var career = Career(seed: 26123)
        let club = career.openings[0]
        try career.acceptJob(club)
        try career.advanceWeek()
        let passer = try XCTUnwrap(career.clubs[club].depth(at: .qb).first {
            (career.statistics[$0.id]?.attempts ?? 0) > 0
        })
        let scheme = career.clubs[club].plan.offense
        let matching = (club + 1) % career.clubs.count
        let different = (club + 2) % career.clubs.count
        career.clubs[matching].plan.offense = scheme
        career.clubs[different].plan.offense = scheme == .quick ? .zone : .quick
        let snaps = career.matchingSchemeSnaps(for: passer, observer: matching)
        XCTAssertGreaterThan(snaps, 0)

        career.archiveStatistics()
        career.market?.phase = .retention
        career.market?.lastSeason.removeValue(forKey: passer.id)
        career.market?.lastRosterSeason = nil
        career.market?.priorPracticeReceipts = nil
        career.market?.trainingThisSeason = nil
        career.market?.lastTrainingSeason = nil
        career.statistics = [:]
        let history = try XCTUnwrap(career.filedSeasons(for: passer.id))
        career.historyArchive.active?[passer.id] = nil
        career.historyArchive.filed[passer.id] = try XCTUnwrap(FiledPlayerSeasons(history))
        let film = career.proScoutingFilm(for: passer)
        XCTAssertEqual(film.rosterSeason.season?.year, career.year)
        XCTAssertEqual(career.rosterKnowledge(of: passer.id, club: club, archivedSeason: film.rosterSeason), .lastSeason)
        XCTAssertNil(career.rosterKnowledge(of: passer.id, club: matching, archivedSeason: film.rosterSeason))
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: matching, film: film.playedSchemes), snaps)
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: different, film: film.playedSchemes), 0)
        for observer in [club, matching, different, nil] {
            XCTAssertEqual(career.overallRead(of: passer, by: observer, film: film),
                           career.overallRead(of: passer, by: observer))
        }
    }

    func testOldLinesStayUnknownAndClosedSeasonIsCountedOnce() throws {
        var career = Career(seed: 26123)
        let club = career.openings[0]
        try career.acceptJob(club)
        try career.advanceWeek()
        let book = try XCTUnwrap(career.latestGame)
        let passer = try XCTUnwrap(career.clubs[club].depth(at: .qb).first { (book.players[$0.id]?.attempts ?? 0) > 0 })
        let filed = try XCTUnwrap(career.statistics[passer.id])
        let count = career.matchingSchemeSnaps(for: passer, observer: club)
        XCTAssertGreaterThan(count, 0)
        // Pre-feature saves carry the full official workload, with no scheme attribution.
        let encoder = PropertyListEncoder()
        var oldFields = try XCTUnwrap(PropertyListSerialization.propertyList(from: encoder.encode(filed), format: nil) as? [String: Any])
        oldFields.removeValue(forKey: "schemeSnaps")
        let oldData = try PropertyListSerialization.data(fromPropertyList: oldFields, format: .binary, options: 0)
        let old = try PropertyListDecoder().decode(PlayerLine.self, from: oldData)
        XCTAssertEqual(old.snaps, filed.snaps)
        var combined = old
        combined.add(filed)
        combined.add(old)
        career.statistics[passer.id] = combined
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), count)

        career.archiveStatistics()
        career.market?.phase = .retention
        career.market?.lastSeason[passer.id] = combined
        career.statistics = [:]
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), count)
        career.market?.lastSeason.removeValue(forKey: passer.id)
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), count)
        career.year += 2
        career.market?.phase = .season
        career.market?.lastSeason[passer.id] = old
        career.statistics[passer.id] = old
        XCTAssertEqual(career.matchingSchemeSnaps(for: passer, observer: club), 0)
    }
}
