import XCTest
@testable import PersonnelCore

final class UnsignedSeasonTests: XCTestCase {
    func testClosingSeasonFilesOnlyPlayersWhoSpentWeeksBetweenTeams() throws {
        var game = Career(seed: 471)
        try game.acceptJob(game.openings[0])
        let free = try XCTUnwrap(game.market?.freeAgents.first)
        // The youngest rostered player stays in the league through the review.
        let signed = try XCTUnwrap(game.clubs[0].players.min { $0.age < $1.age })
        game.week = 23
        game.market?.phase = .review
        game.market?.trainingThisSeason = TrainingAttendance(year: game.year, observedWeeks: 18, unsignedWeeks: [free.id: 18])
        try game.openRetention()
        let files = try XCTUnwrap(game.unsignedSeasons)
        XCTAssertEqual(files.weeksObserved, [game.year: 18])
        XCTAssertEqual(files.players, [free.id: [UnsignedSeason(year: game.year, weeksBetweenTeams: 18, weeksObserved: 18)]])
        let away = try XCTUnwrap(game.careerYears(for: free.id).first?.status)
        XCTAssertTrue(away.hasPrefix("Between teams at all 18 weekly checks"), away)
        let season = try XCTUnwrap(game.careerYears(for: signed.id).first)
        XCTAssertEqual(season.season?.line.snaps, 0)
        XCTAssertEqual(season.status, "Signed at all 18 weekly checks · No game snaps")

        // Later seasons add to the file, partial calendars keep their own count, and a filed year is never rewritten.
        var later = files
        later.file(TrainingAttendance(year: game.year + 1, observedWeeks: 9, unsignedWeeks: [free.id: 4, signed.id: 0]))
        later.file(TrainingAttendance(year: game.year + 1, observedWeeks: 18, unsignedWeeks: [free.id: 18]))
        XCTAssertEqual(later.weeksObserved, [game.year: 18, game.year + 1: 9])
        XCTAssertEqual(later.players[free.id]?.last, UnsignedSeason(year: game.year + 1, weeksBetweenTeams: 4, weeksObserved: 9))
        XCTAssertNil(later.players[signed.id])
    }

    func testCareerYearsSeparateTimeBetweenTeamsFromBackupPracticeAndInjuredSeasons() throws {
        var game = Career(seed: 741)
        let club = game.openings[0]
        try game.acceptJob(club)
        let players = game.clubs[club].players
        let (career, partial, reviewed, injured) = (players[0], players[1], players[2], players[3])
        let last = game.year - 1
        func season(_ year: Int, snaps: Int, review: DevelopmentReview? = nil) -> PlayerSeason {
            var line = PlayerLine()
            line.snaps = snaps
            return PlayerSeason(year: year, club: club, line: line, position: career.position, development: review)
        }
        func review(practice: Bool) -> DevelopmentReview {
            DevelopmentReview(club: club, coach: "Coach", role: "Role", practiceSquad: practice, recovering: false,
                              gain: nil, loss: nil, clubReps: 0)
        }
        game.playerHistory = [
            career.id: [season(last - 4, snaps: 500), season(last - 1, snaps: 0, review: review(practice: true)),
                        season(last, snaps: 0)],
            partial.id: [season(last, snaps: 120)],
            reviewed.id: [season(last, snaps: 0, review: review(practice: false))],
            injured.id: [season(last, snaps: 0)]
        ]
        game.injuriesByPlayer = [injured.id: [InjuryRecord(year: last, week: 2, club: club, expectedWeeks: 10, preseason: false)]]
        var files = UnsignedSeasonArchive()
        files.file(TrainingAttendance(year: last - 2, observedWeeks: 18, unsignedWeeks: [career.id: 18]))
        files.file(TrainingAttendance(year: last, observedWeeks: 18, unsignedWeeks: [partial.id: 6, reviewed.id: 18]))
        game.unsignedSeasons = files

        let years = game.careerYears(for: career.id)
        XCTAssertEqual(years.map(\.year), Array((last - 4)...last))
        XCTAssertEqual(years.map(\.status), [nil, "No club record", "Between teams at all 18 weekly checks",
                                             "Practice squad · No game snaps", "Signed at all 18 weekly checks · No game snaps"])
        XCTAssertEqual(game.careerYearLines(years[1], at: career.position, observer: club), ["\(last - 3) · No club record"])
        XCTAssertEqual(game.careerYearLines(years[2], at: career.position, observer: club),
                       ["\(last - 2) · Between teams at all 18 weekly checks"])
        XCTAssertEqual(game.careerYearLines(years[4], at: career.position, observer: club)[2],
                       "Signed at all 18 weekly checks · No game snaps")
        XCTAssertEqual(game.careerYears(for: partial.id).map(\.status), ["Between teams at 6 of 18 weekly checks"])
        XCTAssertEqual(game.careerYears(for: reviewed.id).map(\.status),
                       ["Between teams at all 18 weekly checks · Reviewed by \(game.clubs[club].name) staff"])
        XCTAssertEqual(game.careerYears(for: injured.id).map(\.status), ["Injury on file · No game snaps"])
    }

    func testCareerHistoryAvailabilityKeepsFiledAndUnsignedYears() throws {
        var game = Career(seed: 742)
        let club = game.openings[0]
        try game.acceptJob(club)
        let players = game.clubs[club].players
        let (active, retired, unsigned, reserve, practice, waived, withoutHistory) =
            (players[0], players[1], players[2], players[3], players[4], players[5], players[6])
        let free = try XCTUnwrap(game.market?.freeAgents.first)
        let last = game.year - 1
        let old = PlayerSeason(year: last - 2, club: club, line: PlayerLine())
        let waiverContract = try XCTUnwrap(game.market?.contracts[waived.id])
        var lists = ReserveLists()
        lists.injured[club] = [reserve]
        lists.practice[club] = [practice]
        lists.waivers = [WaiverPlayer(athlete: waived, formerClub: club, contract: waiverContract, claims: [])]
        game.market?.reserves = lists
        game.clubs[club].players.removeAll { [retired.id, reserve.id, practice.id, waived.id].contains($0.id) }
        game.retirees = [RetiredPlayer(athlete: retired, clubID: club, year: last - 1)]
        let unknown = Int.max
        game.playerHistory = Dictionary(uniqueKeysWithValues:
            [active.id, retired.id, reserve.id, practice.id, waived.id, free.id, unknown].map { ($0, [old]) })
        game.playerHistory?[withoutHistory.id] = []
        game.market?.lastTrainingSeason =
            TrainingAttendance(year: last, observedWeeks: 18, unsignedWeeks: [unsigned.id: 18])
        game.fileRetiredPlayerHistories()
        XCTAssertNotNil(game.historyArchive.filed[retired.id])
        for player in [active, reserve, practice, waived, free] {
            XCTAssertTrue(game.hasCareerYears(for: player.id))
            XCTAssertEqual(game.careerYears(for: player.id).map(\.year), [last - 2, last - 1, last])
        }
        XCTAssertTrue(game.hasCareerYears(for: retired.id))
        XCTAssertEqual(game.careerYears(for: retired.id).map(\.year), [last - 2, last - 1])
        XCTAssertTrue(game.hasCareerYears(for: unsigned.id))
        XCTAssertEqual(game.careerYears(for: unsigned.id).map(\.status), ["Between teams at all 18 weekly checks"])
        XCTAssertTrue(game.hasCareerYears(for: unknown))
        XCTAssertEqual(game.careerYears(for: unknown).map(\.year), [last - 2])
        XCTAssertFalse(game.hasCareerYears(for: withoutHistory.id))
        XCTAssertTrue(game.careerYears(for: withoutHistory.id).isEmpty)
    }

    func testSaveWithoutTheFileLoadsAndLeavesGapsUnknown() throws {
        var game = Career(seed: 741)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.clubs[club].players.first)
        let last = game.year - 1
        var played = PlayerLine()
        played.snaps = 300
        var idle = PlayerLine()
        idle.snaps = 0
        game.playerHistory = [player.id: [PlayerSeason(year: last - 2, club: club, line: played),
                                          PlayerSeason(year: last, club: club, line: idle)]]
        var files = UnsignedSeasonArchive()
        files.file(TrainingAttendance(year: last - 1, observedWeeks: 18, unsignedWeeks: [player.id: 18]))
        files.file(TrainingAttendance(year: last, observedWeeks: 18, unsignedWeeks: [:]))
        game.unsignedSeasons = files
        let data = try PropertyListEncoder().encode(game)
        XCTAssertEqual(try PropertyListDecoder().decode(Career.self, from: data), game)

        var fields = try XCTUnwrap(PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any])
        XCTAssertNotNil(fields.removeValue(forKey: "unsignedSeasons"))
        let legacy = try PropertyListDecoder().decode(Career.self, from:
            PropertyListSerialization.data(fromPropertyList: fields, format: .binary, options: 0))
        XCTAssertNil(legacy.unsignedSeasons)
        // An older save cannot say whether the empty season was spent on a roster.
        XCTAssertEqual(legacy.careerYears(for: player.id).map(\.status), [nil, "No club record", nil])
        XCTAssertEqual(game.careerYears(for: player.id).map(\.status),
                       [nil, "Between teams at all 18 weekly checks", "Signed at all 18 weekly checks · No game snaps"])
    }

    func testEveryFreeAgentWhoRetiresLeavesARetirementRecordWithoutChangingWhoRetires() throws {
        var game = Career(seed: 471)
        try game.acceptJob(game.openings[0])
        let pool = try XCTUnwrap(game.market?.freeAgents)
        let club = try XCTUnwrap(game.userClub)
        // One veteran once had a club record. Everyone else in the opening pool has never been filed with a club.
        let veteran = try XCTUnwrap(pool.first)
        var played = PlayerLine()
        played.snaps = 300
        game.playerHistory = [veteran.id: [PlayerSeason(year: game.year - 1, club: club, line: played)]]
        game.market?.freeAgents = pool.map { var p = $0; if p.id == veteran.id { p.age = 45 }; return p }
        game.week = 23
        game.market?.phase = .review
        game.market?.trainingThisSeason = TrainingAttendance(year: game.year, observedWeeks: 18,
            unsignedWeeks: Dictionary(uniqueKeysWithValues: pool.map { ($0.id, 18) }))
        let year = game.year
        try game.openRetention()
        let remaining = Set((game.market?.freeAgents ?? []).map(\.id))
        let departed = Set(pool.map(\.id)).subtracting(remaining)
        let retired = Dictionary(uniqueKeysWithValues: (game.retirees ?? []).map { ($0.id, $0) })
        XCTAssertGreaterThan(departed.count, 1)
        // Nobody signs during retention. Each player who left the pool retired, and his file says so.
        for id in departed {
            let record = try XCTUnwrap(retired[id], "free agent \(id) left the league without a retirement")
            XCTAssertEqual(record.year, year)
            XCTAssertEqual(record.clubID, id == veteran.id ? club : -1)
            XCTAssertEqual(game.retirementClub(record), id == veteran.id ? game.clubs[club].name : "Club unrecorded")
        }
        XCTAssertTrue(departed.contains(veteran.id))
        XCTAssertTrue(remaining.allSatisfy { retired[$0] == nil })
        // His history runs through the season he spent between teams and then stops at the filed retirement.
        let quiet = try XCTUnwrap(departed.first { $0 != veteran.id })
        XCTAssertEqual(game.careerYears(for: quiet).map(\.year), [year])
        let affiliation = game.playerAffiliation(quiet)
        XCTAssertNil(affiliation.club)
        XCTAssertEqual(affiliation.status, "Retired \(year)")
        XCTAssertTrue(affiliation.retired)
    }
}
