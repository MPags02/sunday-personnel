import XCTest
@testable import PersonnelCore

final class ProStaffGradeTests: XCTestCase {
    func testAnOutsideClubNarrowsItsRangeWithCurrentSnapsAndRepeatedOlderFilm() throws {
        var career = Career(seed: 41827)
        let observer = career.openings[0]
        try career.acceptJob(observer)
        let player = try XCTUnwrap(career.market?.freeAgents.first { $0.position == .wr && (55...85).contains($0.grade) })
        func width() -> Int {
            let report = career.proScoutingReport(for: player, observer: observer, quality: 65)
            XCTAssertEqual(report.gradeLabel, "Scout range")
            return report.high - report.low
        }
        let widths = [0, 80, 300, 900].map { snaps in
            var line = PlayerLine()
            line.snaps = snaps
            career.statistics[player.id] = line
            return width()
        }
        XCTAssertEqual(widths, widths.sorted(by: >))
        XCTAssertEqual(Set(widths).count, widths.count)
        XCTAssertGreaterThan(widths.last!, 0)

        career.statistics.removeValue(forKey: player.id)
        var historic = PlayerLine()
        historic.snaps = 900
        let other = (observer + 1) % career.clubs.count
        let archived = (2...7).map { age in
            PlayerSeason(year: career.personnelYear - age, club: other, line: historic, position: .wr)
        }
        career.playerHistory = [player.id: [archived[0]]]
        let oneSeason = width()
        career.playerHistory = [player.id: Array(archived.reversed())]
        XCTAssertLessThan(width(), oneSeason)
        XCTAssertGreaterThan(width(), widths.last!)
    }

    func testOnlyTheClubThatSawHealthyPracticeAddsItToItsFilmEstimate() throws {
        var game = Career(seed: 74123)
        let club = game.openings[0], rival = (club + 1) % game.clubs.count
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .cb })
        let before = game.proScoutingReport(for: player, observer: club)
        let otherBefore = game.proScoutingReport(for: player, observer: rival)
        var attendance = TrainingAttendance(year: game.year)
        var injured = player
        injured.weeksOut = 2
        attendance.recordPractices(for: game.clubs[club], practiceSquad: [injured])
        game.market?.trainingThisSeason = attendance
        XCTAssertNil(game.proScoutingReport(for: player, observer: club).privatePractice)
        XCTAssertNil(game.scoutingPracticeNote(for: player, observer: club, limitedFilmOnly: false))
        for _ in 0..<14 { attendance.recordPractices(for: game.clubs[club], practiceSquad: [player]) }
        game.market?.trainingThisSeason = attendance
        let practiced = game.proScoutingReport(for: player, observer: club)
        XCTAssertEqual(practiced.film, "No position snaps recorded · Your practices · 14 wk this season")
        XCTAssertEqual(practiced.practiceWithLimitedFilm, practiced.privatePractice)
        XCTAssertEqual(game.scoutingPracticeNote(for: player, observer: club, limitedFilmOnly: true), practiced.practiceWithLimitedFilm)
        var established = game
        established.market?.lastSeason[player.id, default: PlayerLine()].snaps = 99
        XCTAssertEqual(established.scoutingPracticeNote(for: player, observer: club, limitedFilmOnly: true), practiced.privatePractice)
        established.statistics[player.id, default: PlayerLine()].snaps = 1
        let withGameFilm = established.proScoutingReport(for: player, observer: club)
        XCTAssertNotNil(withGameFilm.privatePractice)
        XCTAssertNil(withGameFilm.practiceWithLimitedFilm)
        XCTAssertNil(established.scoutingPracticeNote(for: player, observer: club, limitedFilmOnly: true))
        XCTAssertEqual(established.scoutingPracticeNote(for: player, observer: club, limitedFilmOnly: false), withGameFilm.privatePractice)
        XCTAssertFalse(withGameFilm.film.contains("Your practices"))
        XCTAssertLessThan(practiced.high - practiced.low, before.high - before.low)
        XCTAssertEqual(game.proScoutingReport(for: player, observer: rival).range, otherBefore.range)
        XCTAssertNil(game.proScoutingReport(for: player, observer: rival).privatePractice)
        XCTAssertNil(game.scoutingPracticeNote(for: player, observer: rival, limitedFilmOnly: false))
        game.market?.trainingThisSeason = nil
        game.market?.lastTrainingSeason = attendance
        let following = game.proScoutingReport(for: player, observer: club)
        XCTAssertEqual(following.privatePractice, "Your practices · 14 wk last season")
        XCTAssertEqual(game.scoutingPracticeNote(for: player, observer: club, limitedFilmOnly: true), following.privatePractice)
        XCTAssertGreaterThanOrEqual(following.high - following.low, practiced.high - practiced.low)
    }

    func testSpringScoutNamesTheCoachPreferredIncumbentWithoutMovingTheDepthChart() throws {
        var game = Career(seed: 41827)
        let club = game.openings[0]
        try game.acceptJob(club)
        let style = try XCTUnwrap(game.clubs[club].depth(at: .c).first).style
        func center(_ id: Int, _ name: String, _ skill: Double) -> Athlete {
            Athlete(id: id, name: name, position: .c, age: 28,
                    skills: Skills(power: skill, speed: skill, technique: skill, awareness: skill,
                                   hands: skill, stamina: skill), style: style)
        }
        let first = center(900_001, "Current starter", 43)
        let second = center(900_002, "Returning reserve", 94)
        let candidate = center(900_003, "Incoming center", 72)
        game.clubs[club].players.removeAll { $0.position == .c }
        game.clubs[club].players += [first, second]
        game.market?.phase = .freeAgency
        game.market?.freeAgents.append(candidate)
        let price = game.evaluation(of: candidate, for: club)
        let card = game.scoutedContractValue(of: candidate, for: club)
        XCTAssertEqual(price.job, "Starter workload")
        XCTAssertEqual(card.job, "Competing to start")
        XCTAssertEqual(card.coachPrefers, second.name)
        XCTAssertEqual(card.estimate, price.estimate)
        XCTAssertEqual(card.expectedRole, price.expectedRole)
        XCTAssertEqual(game.clubs[club].depth(at: .c).map(\.id), [first.id, second.id])
        XCTAssertEqual(game.scoutedContractValue(of: candidate, for: club, releasing: second.id).job, price.job)
        XCTAssertNil(game.scoutedContractValue(of: candidate, for: club, extensionMarket: game.market).coachPrefers)
        let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.id == second.id })
        game.clubs[club].players[index].weeksOut = 50
        XCTAssertNil(game.scoutedContractValue(of: candidate, for: club).coachPrefers)
    }

    func testCoachPreferenceNamesTheIncumbentWithTheObservingClubsScoutedOverall() throws {
        var game = Career(seed: 41827)
        let club = game.openings[0]
        try game.acceptJob(club)
        let style = try XCTUnwrap(game.clubs[club].depth(at: .c).first).style
        func center(_ id: Int, _ name: String, _ skill: Double) -> Athlete {
            Athlete(id: id, name: name, position: .c, age: 28,
                    skills: Skills(power: skill, speed: skill, technique: skill, awareness: skill,
                                   hands: skill, stamina: skill), style: style)
        }
        let first = center(900_001, "Current starter", 43)
        let second = center(900_002, "Returning reserve", 94)
        let candidate = center(900_003, "Incoming center", 72)
        game.clubs[club].players.removeAll { $0.position == .c }
        game.clubs[club].players += [first, second]
        game.market?.phase = .freeAgency
        game.market?.freeAgents.append(candidate)
        let price = game.evaluation(of: candidate, for: club)
        let card = game.scoutedContractValue(of: candidate, for: club)

        // The line carries the observing club's overall. The reserve is on its roster now, so it knows him (#239).
        let report = game.proScoutingReport(for: second, observer: club)
        XCTAssertFalse(report.lastSeasonTeammate)
        let line = try XCTUnwrap(game.coachPreferenceLine(card, observer: club))
        XCTAssertEqual(line, "Coach leans toward \(second.name) · \(report.range) OVR")
        XCTAssertEqual(line, "Coach leans toward " + game.nameWithOverall(second, observer: club))
        XCTAssertEqual(report.range, String(second.grade))
        // Another club only has its scouting range of him.
        XCTAssertTrue(game.proScoutingReport(for: second, observer: (club + 1) % game.clubs.count).range.contains("–"))
        XCTAssertNil(game.coachPreferenceLine(price, observer: club))

        // Decisions still read only whether a preference exists.
        XCTAssertEqual(card.preferredIncumbent?.id, second.id)
        XCTAssertEqual(card.coachPrefers, second.name)
        XCTAssertEqual(card.job, "Competing to start")
        XCTAssertEqual(card.estimate, price.estimate)
        XCTAssertEqual(card.expectedRole, price.expectedRole)
        XCTAssertEqual(card.projectedGrade, price.projectedGrade)
        XCTAssertEqual(game.clubs[club].depth(at: .c).map(\.id), [first.id, second.id])
    }

    func testMarketUsesTheObservingDirectorAndAvailablePositionFilm() throws {
        var game = Career(seed: 67304)
        let club = game.openings[0]
        try game.acceptJob(club)
        let receivers = try XCTUnwrap(game.market?.freeAgents.filter { $0.position == .wr })
        XCTAssertGreaterThan(receivers.count, 1)
        let receiver = receivers[0]
        let scout = try XCTUnwrap(game.staffOffice?.staffs[club].firstIndex { $0.role == .scouting })
        game.staffOffice?.staffs[club][scout].evaluation = 90
        game.staffOffice?.staffs[club][scout].specialty = .wr
        var prior = PlayerLine()
        prior.snaps = 200
        prior.specialSnaps = 40
        var current = PlayerLine()
        current.snaps = 75
        current.specialSnaps = 15
        game.market?.lastSeason[receiver.id] = prior
        game.statistics[receiver.id] = current
        XCTAssertEqual(game.staffGrade(of: receiver, for: club),
                       Evaluation.grade(receiver, observer: club, evidence: 220, scoutQuality: 98))

        let byGrade = game.freeAgentsByStaffGrade(for: club, at: .wr)
        XCTAssertEqual(Set(byGrade.map(\.id)), Set(receivers.map(\.id)))
        let expected = receivers.sorted { a, b in
            let x = game.proScoutingReport(for: a, observer: club), y = game.proScoutingReport(for: b, observer: club)
            return (x.low + x.high, x.low, -a.id) > (y.low + y.high, y.low, -b.id)
        }
        XCTAssertEqual(byGrade.map(\.id), expected.map(\.id))

        let specialist = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .p || $0.position == .k })
        game.market?.lastSeason[specialist.id] = prior
        game.statistics[specialist.id] = current
        XCTAssertEqual(game.staffGrade(of: specialist, for: club),
                       Evaluation.grade(specialist, observer: club, evidence: 55, scoutQuality: 90))
        game.staffOffice = nil
        XCTAssertEqual(game.staffGrade(of: receiver, for: club),
                       Evaluation.grade(receiver, observer: club, evidence: 220, scoutQuality: 65))
    }

    func testDatedFilmKeepsItsSeasonAndDoesNotBorrowAnotherScoutsGrade() throws {
        var game = Career(seed: 41827)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .wr })
        let state = game.random
        let lastYear = game.personnelYear - 1
        func report() -> ProScoutingReport { game.proScoutingReport(for: player, observer: club) }
        let empty = report()
        XCTAssertEqual(empty.film, "No position snaps recorded")
        var line = PlayerLine()
        line.snaps = 1_050
        line.specialSnaps = 50
        var prior = PlayerSeason(year: lastYear - 1, club: club, line: line, position: .wr, grade: 99)
        game.playerHistory = [player.id: [prior]]
        let dated = report()
        XCTAssertEqual(dated.film, "1000 position snaps in \(lastYear - 1)")
        XCTAssertLessThan(dated.high - dated.low, empty.high - empty.low)
        prior.grade = 30
        game.playerHistory?[player.id] = [prior]
        XCTAssertEqual(report().range, dated.range)
        prior.abilityOnFilm = player.grade - 12
        game.playerHistory?[player.id] = [prior]
        XCTAssertLessThan(report().assessment, dated.assessment)
        XCTAssertGreaterThan(report().high - report().low, dated.high - dated.low)

        // Last season also exists in the archive after an offseason. Count it once.
        game.market?.lastSeason[player.id] = line
        game.playerHistory?[player.id] = [PlayerSeason(year: lastYear, club: club, line: line, position: .wr)]
        let recent = report()
        XCTAssertEqual(recent.film, "On your roster last season · 1000 recent position snaps")
        XCTAssertEqual(recent.range, String(player.grade))
        let outside = game.proScoutingReport(for: player, observer: (club + 1) % game.clubs.count)
        XCTAssertEqual(outside.film, "1000 recent position snaps")
        XCTAssertLessThan(outside.low, outside.high)
        XCTAssertNil(recent.olderYear)
        XCTAssertLessThan(recent.high - recent.low, dated.high - dated.low)
        XCTAssertEqual(game.random, state)
    }

    func testOnlyRecordedPositionWorkImprovesTheFreeAgentEstimate() throws {
        var game = Career(seed: 74123)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .cb })
        var returns = PlayerLine()
        returns.snaps = 85
        returns.specialSnaps = 85
        game.preseasonStatistics = [player.id: returns]
        game.playerHistory = [player.id: [PlayerSeason(year: game.year - 3, club: club, line: returns, position: .cb)]]
        let unknown = game.proScoutingReport(for: player, observer: club)
        XCTAssertEqual(unknown.film, "No position snaps recorded")
        returns.specialSnaps = 5
        game.preseasonStatistics?[player.id] = returns
        let observed = game.proScoutingReport(for: player, observer: club)
        XCTAssertEqual(observed.film, "80 preseason snaps")
        XCTAssertEqual(game.displayedProGrade(player, observer: club, onMarket: true).grade, observed.range)
        let deal = try Deal(annual: 1200, years: 1, guaranteed: 900, shape: .even)
        game.market?.signings = [player.id: SigningReport(year: game.year, week: game.week, club: club,
                                 bidders: 1, terms: deal, reason: "Playing opportunity")]
        XCTAssertEqual(game.displayedProGrade(player, observer: club).grade, observed.range)
    }

    func testSigningToPracticeAndPromotingPreserveEachObserversScoutRange() throws {
        var game = Career(seed: 74123)
        let club = game.openings[0], rival = (club + 1) % game.clubs.count
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.practiceRecruitment(for: club).available.first)
        let observers = [club, rival]
        let ranges = observers.map { game.displayedProGrade(player, observer: $0, onMarket: true).grade }
        // The signing club knows him the instant he joins (#239). Every other club keeps its own range.
        func checkFile(_ career: Career) {
            for (observer, range) in zip(observers, ranges) {
                let file = career.displayedProGrade(player, observer: observer)
                XCTAssertEqual(file.grade, observer == club ? String(player.grade) : range)
                XCTAssertEqual(file.label, observer == club ? "Known OVR" : "Scout range")
            }
        }
        try game.signPracticePlayer(player.id)
        checkFile(game)
        var legacy = game
        legacy.market?.contracts[player.id] = try Deal(annual: 750, years: 1, guaranteed: 0, shape: .even)
        checkFile(legacy)
        let opening = try XCTUnwrap(game.clubs[club].players.last)
        try game.release(opening.id, from: club)
        try game.activateReserve(player.id)
        XCTAssertTrue(game.clubs[club].players.contains { $0.id == player.id })
        checkFile(game)
    }

    func testUnchartedVeteranAndProvenStarterKeepTheirOwnClubRangesOnEitherSideOfAnAcquisition() throws {
        var game = Career(seed: 74123)
        let team = game.openings[0], rival = (team + 1) % game.clubs.count
        try game.acceptJob(team)
        let room = game.clubs[team].depth(at: .qb)
        let starter = try XCTUnwrap(room.first), reserve = try XCTUnwrap(room.last)
        var fullYear = PlayerLine()
        fullYear.snaps = 920
        game.market?.lastSeason[starter.id] = fullYear
        // The club knows its own quarterbacks (#239); only the rival reads them, by the film it has.
        for player in [starter, reserve] {
            XCTAssertEqual(game.displayedProGrade(player, observer: team).grade, String(player.grade))
            XCTAssertEqual(game.displayedProGrade(player, observer: team).label, "Known OVR")
        }
        for observer in [rival] {
            let strongFilm = game.proScoutingReport(for: starter, observer: observer)
            let limited = game.proScoutingReport(for: reserve, observer: observer)
            XCTAssertLessThan(strongFilm.high - strongFilm.low, limited.high - limited.low)
            for (player, assessment) in [(starter, strongFilm), (reserve, limited)] {
                XCTAssertEqual(game.displayedProGrade(player, observer: observer).grade, assessment.range)
                XCTAssertEqual(game.displayedProGrade(player, observer: observer, onMarket: true).grade, assessment.range)
                XCTAssertEqual(game.displayedProGrade(player, observer: observer).label, "Scout range")
            }
        }
    }

    func testReturnerReportNamesTheRecordedAssignmentAndKeepsThePositionRange() throws {
        var game = Career(seed: 74123)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .cb })
        let original = game.proScoutingReport(for: player, observer: club).range
        let previous = game.personnelYear - 1
        var earlier = PlayerLine()
        earlier.snaps = 40
        earlier.specialSnaps = 40
        var split = ReturnBreakdown()
        split.punts = ReturnLine(attempts: 12, yards: 165, touchdowns: 1)
        split.kickoffs = ReturnLine(attempts: 2, yards: 44, touchdowns: 0)
        earlier.returnBreakdown = split
        game.playerHistory = [player.id: [PlayerSeason(year: previous - 1, club: club, line: earlier, position: .cb)]]
        var recent = PlayerLine()
        recent.returns = 7
        recent.returnYards = 102
        game.market?.lastSeason[player.id] = recent
        XCTAssertEqual(game.proAssignmentFilm(for: player), "\(previous - 1) film · Punt returns · 12 for 165 yd · 1 TD")
        XCTAssertEqual(game.proScoutingReport(for: player, observer: club).range, original)
        recent.returnBreakdown = ReturnBreakdown()
        recent.returnBreakdown?.interceptions = ReturnLine(attempts: 7, yards: 102, touchdowns: 1)
        game.market?.lastSeason[player.id] = recent
        XCTAssertEqual(game.proAssignmentFilm(for: player), "\(previous - 1) film · Punt returns · 12 for 165 yd · 1 TD")
        recent.snaps = 500
        var defense = FilmCounts()
        defense.coverageReads = 40
        defense.openWindowsAllowed = 8
        recent.film = defense
        recent.returnBreakdown?.kickoffs = ReturnLine(attempts: 2, yards: 35, touchdowns: 0)
        game.market?.lastSeason[player.id] = recent
        XCTAssertEqual(game.proAssignmentFilm(for: player), "\(previous) film · 8/40 first-read windows allowed")
    }

    func testFirstReadFilmKeepsOneCoveredWindowAndUnknownOlderFilmDistinct() {
        var line = PlayerLine()
        XCTAssertNil(line.film?.firstReadWindowSummary)
        var film = FilmCounts()
        film.coverageReads = 0
        line.film = film
        XCTAssertNil(line.film?.firstReadWindowSummary)
        film.coverageReads = 1
        line.film = film
        XCTAssertEqual(line.film?.firstReadWindowSummary, "1 charted first read · window stayed closed")
        film.openWindowsAllowed = 1
        line.film = film
        XCTAssertEqual(line.film?.firstReadWindowSummary, "1 charted first read · receiver got open")
        XCTAssertEqual(DevelopmentWork.assignment(.cb, line).description, "charted coverage assignment")
    }

    func testOnlyExhibitionFilmNamesTheAssignmentAndKeepsItsOriginalSeason() throws {
        var game = Career(seed: 93629)
        let club = game.openings[0]
        try game.acceptJob(club)
        let player = try XCTUnwrap(game.clubs[club].depth(at: .p).first)
        var line = PlayerLine()
        line.snaps = 17
        line.specialSnaps = 17
        line.punting = PuntingLine(punts: 14, yards: 610, net: 575, insideTwenty: 3)
        game.preseasonStatistics = [player.id: line]
        game.market?.phase = .camp
        let expected = "2027 preseason · 14 punts · 41.1 net avg · 3 inside the 20"
        XCTAssertEqual(game.exhibitionWorkIfOnlyGameFilm(for: player), expected)
        let rival = (club + 1) % game.clubs.count
        let rivalReport = game.proScoutingReport(for: player, observer: rival)
        XCTAssertEqual(rivalReport.film, expected)
        XCTAssertFalse(rivalReport.known)
        XCTAssertEqual(game.marketLine(for: player, observer: rival).range, rivalReport.range)
        XCTAssertEqual(game.marketLine(for: player, observer: club).range, String(player.grade))
        game.year += 1
        game.market?.phase = .season
        XCTAssertEqual(game.exhibitionWorkIfOnlyGameFilm(for: player), expected)
        game.market?.phase = .review
        XCTAssertEqual(game.exhibitionWorkIfOnlyGameFilm(for: player), expected)
        var pro = PlayerLine()
        pro.punting = PuntingLine(punts: 1, net: 43)
        game.market?.lastSeason[player.id] = pro
        XCTAssertNil(game.exhibitionWorkIfOnlyGameFilm(for: player), "A legacy pro punt survives even without a snap count.")
        game.market?.lastSeason[player.id] = nil
        game.playerHistory = [player.id: [PlayerSeason(year: 2024, club: club, line: pro, position: .p)]]
        XCTAssertNil(game.exhibitionWorkIfOnlyGameFilm(for: player))
        XCTAssertEqual(game.marketLine(for: player, observer: rival).range,
                       game.proScoutingReport(for: player, observer: rival).range)
        game.playerHistory = [:]
        game.market?.phase = .retention
        XCTAssertNil(game.exhibitionWorkIfOnlyGameFilm(for: player), "An undated old camp cannot become next year's sample.")
        game.market?.phase = .review
        game.fileExhibitionWorkBeforeRetention()
        game.preseasonStatistics = [:]
        game.market?.phase = .retention
        XCTAssertEqual(game.exhibitionWorkIfOnlyGameFilm(for: player), expected)
        game.market?.phase = .freeAgency
        let retained = try PropertyListEncoder().encode(game.lastExhibitionWork)
        game.lastExhibitionWork = try PropertyListDecoder().decode([Int: ExhibitionFile].self, from: retained)
        XCTAssertEqual(game.proScoutingReport(for: player, observer: club).film, "On your roster · " + expected)
        XCTAssertEqual(game.proScoutingReport(for: player, observer: (club + 1) % 32).film, expected)
        game.statistics[player.id] = pro
        XCTAssertNil(game.exhibitionWorkIfOnlyGameFilm(for: player))
        game.fileExhibitionWorkBeforeRetention()
        XCTAssertNil(game.lastExhibitionWork?[player.id])
    }

    func testExhibitionSpecialTeamsWorkDoesNotBecomeDefensiveFilm() throws {
        var game = Career(seed: 93617)
        let club = game.openings[0]
        try game.acceptJob(club)
        let corner = try XCTUnwrap(game.clubs[club].depth(at: .cb).last)
        var line = PlayerLine()
        line.snaps = 12
        line.specialSnaps = 12
        line.coverageCharted = true
        game.preseasonStatistics = [corner.id: line]
        XCTAssertNil(game.exhibitionWorkIfOnlyGameFilm(for: corner))
        var returns = ReturnBreakdown()
        returns.punts = ReturnLine(attempts: 2, yards: 26, touchdowns: 0)
        line.returnBreakdown = returns
        line.returns = 2
        line.returnYards = 26
        game.preseasonStatistics?[corner.id] = line
        let note = try XCTUnwrap(game.exhibitionWorkIfOnlyGameFilm(for: corner))
        XCTAssertTrue(note.contains("2026 preseason"))
        XCTAssertTrue(note.contains("26 yd"))
        XCTAssertFalse(note.contains("PD"))
        var regular = PlayerLine()
        regular.snaps = 1
        game.statistics[corner.id] = regular
        XCTAssertNil(game.exhibitionWorkIfOnlyGameFilm(for: corner))
    }

    func testMarketShowsDocumentedReturnWorkAlongsideLimitedPositionFilm() throws {
        var game = Career(seed: 74123)
        let club = game.openings[0]
        try game.acceptJob(club)
        let corner = try XCTUnwrap(game.market?.freeAgents.first { $0.position == .cb })
        let year = game.personnelYear - 1
        var line = PlayerLine()
        line.snaps = 256
        line.specialSnaps = 195
        line.puntStops = 2
        var film = FilmCounts()
        film.coverageReads = 7
        film.openWindowsAllowed = 4
        line.film = film
        game.market?.lastSeason[corner.id] = line
        let range = game.proScoutingReport(for: corner, observer: club).range
        let cover = "\(year) film · 4/7 first-read windows allowed"
        XCTAssertEqual(game.proAssignmentFilm(for: corner), cover)
        var split = ReturnBreakdown()
        split.punts = ReturnLine(attempts: 25, yards: 239, touchdowns: 0)
        split.kickoffs = ReturnLine(attempts: 6, yards: 153, touchdowns: 0)
        split.interceptions = ReturnLine(attempts: 2, yards: 60, touchdowns: 1)
        let returns = "Kick returns · 6 for 153 yd · Punt returns · 25 for 239 yd"
        line.returnBreakdown = split
        game.market?.lastSeason[corner.id] = line
        XCTAssertEqual(game.proAssignmentFilm(for: corner), cover + "\n\(year) · " + returns)
        XCTAssertEqual(game.proScoutingReport(for: corner, observer: club).range, range)
        XCTAssertEqual(line.specialTeamsFile(at: .cb, market: true), "Special teams · 195 snaps · 2 punt coverage stops under 10 yards")
        XCTAssertEqual(line.specialTeamsFile(at: .cb, market: false), "Special teams · 195 snaps · " + returns + " · 2 punt coverage stops under 10 yards")
        line.snaps = 410
        game.market?.lastSeason[corner.id] = line
        XCTAssertEqual(game.proAssignmentFilm(for: corner), cover)
        XCTAssertTrue(try XCTUnwrap(line.specialTeamsFile(at: .cb, market: true)).contains(returns))
        line.snaps = 256
        film.coverageReads = 45
        line.film = film
        game.market?.lastSeason[corner.id] = line
        XCTAssertEqual(game.proAssignmentFilm(for: corner), "\(year) film · 4/45 first-read windows allowed")
        XCTAssertTrue(try XCTUnwrap(line.specialTeamsFile(at: .cb, market: true)).contains(returns))
        film.coverageReads = 7
        line.film = film
        split.kickoffs = ReturnLine()
        split.punts = ReturnLine(attempts: 1, yards: 6, touchdowns: 0)
        line.returnBreakdown = split
        game.market?.lastSeason[corner.id] = line
        XCTAssertEqual(game.proAssignmentFilm(for: corner), cover)
    }

    func testBiddingFileKeepsOnlyTheSubmittingClubsDatedOpinion() throws {
        var game = Career(seed: 21184)
        let club = game.openings[0], other = (club + 1) % 32
        try game.acceptJob(club)
        let athlete = try XCTUnwrap(game.market?.freeAgents.first)
        let signed = try Deal(annual: 1200, years: 2, guaranteed: 900, shape: .even)
        let signing = SigningReport(year: game.year, week: 23, club: club, bidders: 1, terms: signed, reason: "Playing time")
        var ledger = try XCTUnwrap(game.market)
        ledger.signings = [athlete.id: signing]
        let round = SpringBiddingRound.capture(ledger, year: game.year + 1, user: club, agents: [athlete.id: athlete],
                                               signed: [athlete.id], outcomes: [:]) { _ in "70–78" }
        let restored = try JSONDecoder().decode(SpringBiddingRound.self, from: JSONEncoder().encode(round))
        let entry = try XCTUnwrap(restored.entries.first)
        let filed = entry.marketLine(in: game, observer: club)
        XCTAssertEqual(filed, MarketLine(position: athlete.position, name: athlete.name, range: "70–78"))
        XCTAssertEqual(entry.card(in: game, year: round.year, observer: club, showBid: true).grade, filed.range)

        let otherRead = game.marketLine(for: athlete, observer: other)
        XCTAssertEqual(entry.marketLine(in: game, observer: other), otherRead)
        XCTAssertEqual(entry.card(in: game, year: round.year, observer: other, showBid: false).grade, otherRead.range)

        var legacy = entry
        legacy.filedRange = nil
        legacy.rangeObserver = nil
        XCTAssertEqual(legacy.marketLine(in: game, observer: club), game.marketLine(for: athlete, observer: club))
    }
}
