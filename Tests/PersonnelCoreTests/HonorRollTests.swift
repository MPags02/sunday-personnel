import XCTest
@testable import PersonnelCore

final class HonorRollTests: XCTestCase {
    private static var playedLeague: Career?

    /// A league that has closed one full season, so every club has season lines on file.
    private func league() throws -> Career {
        if let league = Self.playedLeague { return league }
        let league = try Career.firstAppointment(seed: 27_001)
        Self.playedLeague = league
        return league
    }

    func testHonorsIgnoreEveryRatingWithSeasonLinesHeldFixed() throws {
        var game = try league()
        let season = try XCTUnwrap(game.history.last?.year)
        let filed = try XCTUnwrap(game.honorRolls?.first { $0.year == season })
        XCTAssertEqual(game.honorRoll(year: season), filed)
        XCTAssertEqual(game.honorBallots(years: [season])[season], game.honorBallot(year: season))
        let resumeBefore = Dictionary(filed.firstTeam.map { ($0.player, game.hallOfFameResume(for: $0.player)) }, uniquingKeysWith: { first, _ in first })

        // Hand every rostered player another player's skills and erase every filed grade. Box scores stay as they were.
        var skills = game.clubs.flatMap { $0.players.map(\.skills) }
        skills.append(skills.removeFirst())
        var next = 0
        for club in game.clubs.indices {
            for index in game.clubs[club].players.indices {
                game.clubs[club].players[index].skills = skills[next]
                next += 1
            }
        }
        for id in Array((game.playerHistory ?? [:]).keys) {
            for index in game.playerHistory![id]!.indices {
                game.playerHistory![id]![index].grade = 99
                game.playerHistory![id]![index].abilityOnFilm = 1
            }
        }
        game.honorRolls = nil
        XCTAssertEqual(game.honorRoll(year: season), filed)
        XCTAssertEqual(HonorBallot.vote(year: season, lines: game.honorBallot(year: season)), filed)
        for (player, resume) in resumeBefore { XCTAssertEqual(game.hallOfFameResume(for: player), resume) }
    }

    func testHonorLinksMatchSavedAndLegacyBallots() throws {
        var game = Career(seed: 404)
        let standings = Standings.table(game.schedule)
        game.history = (2021...2026).map { SeasonFinish(year: $0, champion: 3, runnerUp: 4, standings: standings) }
        let active = try XCTUnwrap(game.clubs[0].players.first)
        let retired = game.clubs[1].players.removeLast()
        game.retirees = [RetiredPlayer(athlete: retired, clubID: 1, year: 2024)]
        game.honorRolls = [HonorBallot.vote(year: 2026, lines: [])]
        func row(_ year: Int, _ position: Position? = nil, name: String? = nil) -> PlayerSeason {
            PlayerSeason(year: year, club: 0, line: PlayerLine(), name: name, position: position)
        }
        game.playerHistory = [
            active.id: [row(2024, .qb, name: "Recorded Name")],
            retired.id: [row(2023)],
            900_001: [row(2020, .qb), row(2021, .qb), row(2022), row(2025, .qb), row(2025)]
        ]

        func verify(_ career: Career) {
            XCTAssertEqual(career.honorSeasons, [2026, 2024, 2023, 2021])
            for year in 2020...2027 {
                XCTAssertEqual(career.hasSeasonHonors(year: year), career.honorRoll(year: year) != nil, "Year \(year)")
            }
        }
        verify(game)

        for id in [retired.id, 900_001] {
            let rows = try XCTUnwrap(game.filedSeasons(for: id))
            game.historyArchive.active?[id] = nil
            game.historyArchive.filed[id] = try XCTUnwrap(FiledPlayerSeasons(rows))
        }
        verify(game)

        // Each legacy lookup should stop after starting a filed history read.
        func assertStops(after limit: Int = 3, _ read: (() throws -> Void) throws -> Void,
                         file: StaticString = #filePath, line: UInt = #line) {
            var checks = 0
            XCTAssertThrowsError(try read {
                checks += 1
                if checks == limit { throw CancellationError() }
            }, file: file, line: line) { error in
                XCTAssertTrue(error is CancellationError, file: file, line: line)
            }
            XCTAssertEqual(checks, limit, file: file, line: line)
        }
        assertStops { _ = try game.honorSeasons(checkingCancellation: $0) }
        assertStops { _ = try game.hasSeasonHonors(year: 2023, checkingCancellation: $0) }
        assertStops { _ = try game.honorRoll(year: 2023, checkingCancellation: $0) }
        assertStops(after: 5) { _ = try game.awardHistory(for: retired.id, checkingCancellation: $0) }

        XCTAssertEqual(game.honorSeasons(checkingCancellation: {}), [2026, 2024, 2023, 2021])
        XCTAssertTrue(game.hasSeasonHonors(year: 2023, checkingCancellation: {}))
        let rebuilt = try XCTUnwrap(game.honorRoll(year: 2023))
        XCTAssertEqual(game.honorRoll(year: 2023, checkingCancellation: {}), rebuilt)
        let legacy = try XCTUnwrap(game.honorBallot(year: 2023).first)
        XCTAssertEqual(legacy.name, retired.name)
        XCTAssertEqual(legacy.position, retired.position)
        let named = try XCTUnwrap(game.honorBallot(year: 2024).first)
        XCTAssertEqual(named.name, "Recorded Name")
        XCTAssertEqual(named.position, .qb)
        XCTAssertTrue(game.honorBallot(year: 2025).isEmpty)
        // One reading of the archive gives every season the ballot it gets when asked for alone (#577).
        let together = game.honorBallots(years: Set(2019...2027))
        XCTAssertEqual(Set(together.keys), Set(2019...2027))
        for year in 2019...2027 { XCTAssertEqual(together[year], game.honorBallot(year: year), "Year \(year)") }
        XCTAssertEqual(game.honorRoll(year: 2026, checkingCancellation: {}), game.honorRolls?.first)
        XCTAssertEqual(game.awardHistory(for: retired.id, checkingCancellation: {}), game.awardHistory(for: retired.id))
    }

    func testSeasonAwardsComeFromTheProductionBallotAndTheClubsRecord() throws {
        let game = try league()
        let closed = try XCTUnwrap(game.history.last)
        let awards = try XCTUnwrap(game.honors?.first { $0.year == closed.year })
        let scored = HonorBallot.scores(game.honorBallot(year: closed.year))
        let record = Dictionary(uniqueKeysWithValues: closed.standings.map {
            ($0.id, Double($0.wins) + 0.5 * Double($0.ties))
        })
        func picks(_ slots: [HonorSlot]) -> [HonorSelection] { slots.flatMap { scored[$0] ?? [] } }
        // No offensive player out-produced the most valuable player, stood further above his own position and won at
        // least as much with it.
        let offense = picks([.qb, .rb, .wr, .te])
        let mvp = try XCTUnwrap(offense.first { $0.player == awards.mvp })
        func margin(_ pick: HonorSelection) -> Double {
            pick.score / scored[pick.slot]!.prefix(2 * pick.slot.allProSpots).last!.score
        }
        XCTAssertFalse(offense.contains {
            $0.player != mvp.player && $0.score > mvp.score && margin($0) > margin(mvp) && record[$0.club]! >= record[mvp.club]!
        })
        // The defender of the year led his position by the widest margin over its first-team bar.
        let defense = picks([.edge, .dt, .lb, .cb, .s])
        let defender = try XCTUnwrap(defense.first { $0.player == awards.defender })
        let margin = try XCTUnwrap(AwardBallot.dominance(defender, scored: scored))
        XCTAssertFalse(defense.contains { (AwardBallot.dominance($0, scored: scored) ?? 0) > margin })
        // The rookie awards go to first-year skill players and defenders, never to a lineman on offense or a specialist.
        if awards.rookie >= 0 {
            let rookie = try XCTUnwrap(picks([.qb, .rb, .wr, .te]).first { $0.player == awards.rookie })
            XCTAssertEqual(game.priorSeasons(rookie.player).count, 1)
        }
        let defensiveRookie = try XCTUnwrap(awards.defensiveRookie)
        if defensiveRookie >= 0 {
            let rookie = try XCTUnwrap(defense.first { $0.player == defensiveRookie })
            XCTAssertEqual(game.priorSeasons(rookie.player).count, 1)
        }
        XCTAssertEqual(awards.recipients.map(\.award).last, "Defensive rookie of the year")
    }

    func testMostValuableVoteLeadsWithTheWinnerAndClubLeadersRankInTheLeague() throws {
        let game = try league()
        let season = try XCTUnwrap(game.history.last?.year)
        let awards = try XCTUnwrap(game.honors?.first { $0.year == season })
        let vote = game.mostValuableVote(year: season)
        XCTAssertEqual(vote.first?.player, awards.mvp)
        XCTAssertEqual(vote.first?.share, 100)
        XCTAssertEqual(vote.map(\.share), vote.map(\.share).sorted(by: >))
        XCTAssertLessThanOrEqual(vote.count, 5)
        XCTAssertTrue(game.mostValuableVote(year: season + 40).isEmpty)

        // Each club leader played his last game of the season for the club, and nobody from it ranks above him.
        for club in [0, game.clubs.count - 1] {
            let leaders = game.clubStatLeaders(club: club, year: season)
            XCTAssertFalse(leaders.isEmpty)
            for leader in leaders {
                XCTAssertEqual(leader.row.clubs.last, club)
                let group = try XCTUnwrap(StatGroup.allCases.first { $0.columns.contains(leader.column) })
                let ranked = game.seasonStatTable(group, season: season).sorted(by: leader.column, ascending: false)
                XCTAssertEqual(ranked[leader.rank - 1].id, leader.row.id)
                XCTAssertFalse(ranked.prefix(leader.rank - 1).contains { $0.clubs.last == club })
            }
            // A move needs two filed seasons with the club, and only its own roster is read.
            let roster = Set(game.clubs[club].players.map(\.id))
            for move in game.ratingMoves(club: club, year: season) {
                XCTAssertTrue(roster.contains(move.player))
                XCTAssertNotEqual(move.before, move.after)
            }
        }
    }

    func testRecapLeadersUseLeagueTotalsAndTheLastRecordedClub() throws {
        var game = Career(seed: 404)
        let season = game.year - 1

        func rushing(yards: Int, snaps: Int) -> PlayerLine {
            var line = PlayerLine()
            line.snaps = snaps
            line.rushes = 25
            line.rushYards = yards
            return line
        }

        game.playerHistory = [
            900_001: [PlayerSeason(year: season, club: 0, line: rushing(yards: 900, snaps: 80), name: "Traded leader", position: .rb,
                                 splits: [0: rushing(yards: 500, snaps: 40), 1: rushing(yards: 400, snaps: 40)])],
            900_002: [PlayerSeason(year: season, club: 0, line: rushing(yards: 800, snaps: 60), name: "Lower volume", position: .rb)],
            900_003: [PlayerSeason(year: season, club: 0, line: rushing(yards: 800, snaps: 70), name: "Higher volume", position: .rb)],
            900_004: [PlayerSeason(year: season, club: 0, line: rushing(yards: 800, snaps: 70), name: "Later player ID", position: .rb)]
        ]

        let firstClub = game.clubStatLeaders(club: 0, year: season)
        XCTAssertEqual(firstClub.map(\.column), [.rushYards])
        let first = try XCTUnwrap(firstClub.first)
        XCTAssertEqual(first.row.id, 900_003)
        XCTAssertEqual(first.rank, 2)

        let secondClub = game.clubStatLeaders(club: 1, year: season)
        XCTAssertEqual(secondClub.map(\.column), [.rushYards])
        let second = try XCTUnwrap(secondClub.first)
        XCTAssertEqual(second.row.id, 900_001)
        XCTAssertEqual(second.row.clubs, [0, 1])
        XCTAssertEqual(second.row.line.rushYards, 900)
        XCTAssertEqual(second.rank, 1)
        XCTAssertTrue(game.clubStatLeaders(club: 2, year: season).isEmpty)
    }

    func testAllProTeamsFillEverySpotWithQualifiedStarters() throws {
        let game = try league()
        let season = try XCTUnwrap(game.history.last?.year)
        let roll = try XCTUnwrap(game.honorRoll(year: season))
        let spots = HonorSlot.allCases.reduce(0) { $0 + $1.allProSpots }
        XCTAssertEqual(roll.firstTeam.count, spots)
        XCTAssertEqual(roll.secondTeam.count, spots)
        // About one first-team All-Pro per club, driven by production.
        XCTAssertEqual(Double(roll.firstTeam.count) / Double(game.clubs.count), 1, accuracy: 0.25)
        for slot in HonorSlot.allCases {
            let first = roll.firstTeam.filter { $0.slot == slot }, second = roll.secondTeam.filter { $0.slot == slot }
            XCTAssertEqual(Set((first + second).map(\.player)).count, first.count + second.count, slot.rawValue)
            XCTAssertGreaterThanOrEqual(first.map(\.score).min() ?? 0, second.map(\.score).max() ?? 0, slot.rawValue)
            for conference in 0..<2 {
                XCTAssertEqual(roll.proBowl.filter { $0.slot == slot && $0.club / 16 == conference }.count, slot.proBowlSpots, slot.rawValue)
            }
        }
        let ballot = Dictionary(game.honorBallot(year: season).map { ($0.player, $0) }, uniquingKeysWith: { first, _ in first })
        let context = HonorBallot.LeagueContext(Array(ballot.values))
        for pick in roll.firstTeam + roll.secondTeam + roll.proBowl {
            let line = try XCTUnwrap(ballot[pick.player])
            XCTAssertTrue(context.qualifies(line, at: pick.slot), "\(pick.name) at \(pick.slot.rawValue)")
            if let position = pick.slot.position { XCTAssertEqual(line.position, position) }
        }
        // Part-time players cannot win a scrimmage spot.
        let quarterbacks = roll.firstTeam.filter { $0.slot == .qb }.compactMap { ballot[$0.player] }
        let starts = game.honorBallot(year: season).filter { $0.position == .qb }.map { $0.line.positionSnaps(at: .qb) }.sorted()
        for qb in quarterbacks { XCTAssertGreaterThan(qb.line.positionSnaps(at: .qb), starts[starts.count / 2]) }
        XCTAssertFalse(game.awardHistory(for: roll.firstTeam[0].player).filter { $0.contains("First-team All-Pro") }.isEmpty)
    }

    func testRecordBooksReadClubSplitsAndCareerTotals() throws {
        var game = Career(seed: 404)
        game.history = [2026, 2027].map { SeasonFinish(year: $0, champion: 3, runnerUp: 4, standings: Standings.table(game.schedule)) }
        func line(_ yards: Int) -> PlayerLine { var line = PlayerLine(); line.passYards = yards; line.snaps = 60; return line }
        game.playerHistory = [
            900_001: [PlayerSeason(year: 2026, club: 0, line: line(4_100), name: "Ray Holt", position: .qb),
                PlayerSeason(year: 2027, club: 1, line: line(5_000), name: "Ray Holt", position: .qb, splits: [0: line(1_000), 1: line(4_000)])],
            900_002: [PlayerSeason(year: 2027, club: 0, line: line(4_500), name: "Sam Pike", position: .qb)]
        ]
        game.statistics = [:]
        let season = game.recordBook(.passYards, span: .season)
        XCTAssertEqual(season.map(\.value), [5_000, 4_500, 4_100])
        XCTAssertEqual(season.first?.name, "Ray Holt")
        XCTAssertEqual(game.recordBook(.passYards, span: .career).map(\.value), [9_100, 4_500])
        XCTAssertEqual(game.recordBook(.passYards, span: .career).first?.club, -1)
        let club = game.recordBook(.passYards, span: .season, club: 0)
        XCTAssertEqual(club.map(\.value), [4_500, 4_100, 1_000])
        XCTAssertEqual(game.recordBook(.passYards, span: .career, club: 0).map(\.value), [5_100, 4_500])
        XCTAssertEqual(game.recordBook(.passYards, span: .career, club: 1).map(\.value), [4_000])

        var current = PlayerLine()
        current.rushYards = 106
        current.passYards = 600
        game.year = 2028
        game.teamStatistics = [0: [900_002: current]]
        let categories: [RecordCategory] = [.passYards, .rushYards, .sacks]
        let clubLeaders = game.clubCareerLeaders(categories, club: 0)
        for category in categories {
            XCTAssertEqual(clubLeaders[category], game.recordBook(category, span: .career, club: 0, limit: 1).first)
        }
        XCTAssertEqual(clubLeaders[.passYards]?.player, 900_001)
        XCTAssertEqual(clubLeaders[.rushYards]?.player, 900_002)
        XCTAssertNil(clubLeaders[.sacks])

        let filed = try XCTUnwrap(game.playerHistory?[900_001])
        game.historyArchive.active?[900_001] = nil
        game.historyArchive.filed[900_001] = try XCTUnwrap(FiledPlayerSeasons(filed))
        var checks = 0
        func stopAtTheFiledPlayer() throws {
            checks += 1
            if checks == 3 { throw CancellationError() }
        }
        XCTAssertThrowsError(try game.recordBook(.passYards, span: .career, club: 0,
                                                checkingCancellation: stopAtTheFiledPlayer)) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertEqual(checks, 3)
        checks = 0
        XCTAssertThrowsError(try game.clubCareerLeaders(categories, club: 0,
                                                       checkingCancellation: stopAtTheFiledPlayer)) {
            XCTAssertTrue($0 is CancellationError)
        }
        XCTAssertEqual(checks, 3)
        XCTAssertEqual(game.clubCareerLeaders(categories, club: 0), clubLeaders)
        let archivedLeader = try XCTUnwrap(game.recordBook(.passYards, span: .career, club: 0, limit: 1).first)
        XCTAssertEqual(archivedLeader.name, "Ray Holt")
        XCTAssertEqual(archivedLeader.position, .qb)
    }

    func testRecordedPlayerHonorsMatchSavedAndRebuiltBallots() throws {
        var game = Career(seed: 404)
        let player = 900_004
        let standings = Standings.table(game.schedule)
        game.history = (2024...2026).map { SeasonFinish(year: $0, champion: 3, runnerUp: 4, standings: standings) }
        var line = PlayerLine()
        line.snaps = 950
        line.attempts = 500
        line.passYards = 4_200
        line.passTD = 37
        let seasons = [
            PlayerSeason(year: 2024, club: 4, line: line, name: "Archived passer", position: .qb,
                         splits: [3: line, 4: PlayerLine()]),
            PlayerSeason(year: 2025, club: 4, line: line, name: "Archived passer", position: .qb)
        ]
        game.historyArchive.filed[player] = try XCTUnwrap(FiledPlayerSeasons(seasons))
        let saved = HonorSelection(player: player, name: "Archived passer", slot: .qb, club: 4, score: 12)
        game.honorRolls = [
            SeasonHonorRoll(year: 2024, firstTeam: [saved], secondTeam: [], proBowl: [saved], firstTeamBar: [:]),
            SeasonHonorRoll(year: 2026, firstTeam: [], secondTeam: [saved], proBowl: [], firstTeamBar: [:])
        ]
        game.honors = [LeagueHonors(year: 2025, mvp: player, defender: -1, rookie: player,
                                   mvpName: "Archived passer", defenderName: "Unawarded", rookieName: "Archived passer")]

        let record = game.recordedPlayerHonors(for: player, checkingCancellation: {})
        let resume = game.hallOfFameResume(for: player)
        XCTAssertEqual(record.seasons, seasons)
        XCTAssertEqual(record.awards, game.awardHistory(for: player))
        XCTAssertTrue(record.awards.contains("2026 · Second-team All-Pro · QB"))
        XCTAssertTrue(record.awards.contains("2025 · First-team All-Pro · QB"))
        XCTAssertEqual(record.firstTeam, 2)
        // The saved 2026 selection appears in the list, while the tiles use the player's filed seasons.
        XCTAssertEqual(record.secondTeam, 0)
        XCTAssertEqual(record.proBowls, resume.proBowls)
        XCTAssertEqual(record.majorAwards, 1)
        XCTAssertEqual(record.championships, 1)

        var checks = 0
        XCTAssertThrowsError(try game.recordedPlayerHonors(for: player) {
            checks += 1
            if checks == 4 { throw CancellationError() }
        }) { XCTAssertTrue($0 is CancellationError) }
        XCTAssertEqual(checks, 4)
    }

    func testHallOfFameInductsDecoratedRetiredCareersAndRanksFinalists() throws {
        var game = Career(seed: 515)
        game.history = (2026...2040).map { SeasonFinish(year: $0, champion: 7, runnerUp: 8, standings: Standings.table(game.schedule)) }
        game.year = 2040
        let decorated = 900_001, journeyman = 900_002, recent = 900_003
        func season(_ year: Int, _ club: Int) -> PlayerSeason { PlayerSeason(year: year, club: club, line: PlayerLine(), name: "Name", position: .wr) }
        game.playerHistory = [
            decorated: (2026...2033).map { season($0, 7) },
            journeyman: (2026...2028).map { season($0, 2) },
            recent: (2030...2037).map { season($0, 7) }
        ]
        func pick(_ player: Int, _ club: Int) -> HonorSelection { HonorSelection(player: player, name: "Name", slot: .wr, club: club, score: 1) }
        game.honorRolls = (2026...2040).map { year in
            let first = (2026...2033).contains(year) ? [pick(decorated, 7)] : []
            let recentPick = (2030...2037).contains(year) ? [pick(recent, 7)] : []
            return SeasonHonorRoll(year: year, firstTeam: first + recentPick, secondTeam: [], proBowl: first + recentPick, firstTeamBar: [:])
        }
        var filed = game
        for id in [decorated, recent] {
            let rows = try XCTUnwrap(filed.historyArchive.active?.removeValue(forKey: id))
            filed.historyArchive.filed[id] = try XCTUnwrap(FiledPlayerSeasons(rows))
        }
        for year in 2037...2042 {
            let expected = HallOfFameVote.vote(year: year, eligible: game.hallOfFameEligible(in: year))
            let actual = HallOfFameVote.vote(year: year, eligible: filed.hallOfFameEligible(in: year))
            XCTAssertEqual(actual, expected, "Filed and inline archives disagree for the \(year) ballot")
        }
        XCTAssertTrue(filed.hallOfFameEligible(in: 2038).contains { $0.player == decorated })
        XCTAssertFalse(filed.hallOfFameEligible(in: 2037).contains { $0.player == decorated })

        game.voteHallOfFame()
        let vote = try XCTUnwrap(game.hallOfFame?.last)
        XCTAssertEqual(vote.year, 2040)
        XCTAssertEqual(vote.inductees.map(\.player), [decorated])
        XCTAssertEqual(vote.inductees.first?.club, 7)
        XCTAssertEqual(vote.inductees.first?.resume.championships, 8)
        XCTAssertFalse(vote.finalists.contains { $0.player == recent }, "Not yet five seasons removed")
        XCTAssertFalse(vote.finalists.contains { $0.player == journeyman })
        XCTAssertEqual(game.hallOfFameLine(for: decorated), "Hall of Fame · Class of 2040")
        XCTAssertEqual(game.clubHallOfFamers(7).map(\.player), [decorated])
        // A second vote in the same year changes nothing, and an inductee is never voted on again.
        game.voteHallOfFame()
        XCTAssertEqual(game.hallOfFame?.count, 1)
        game.year = 2041
        game.voteHallOfFame()
        XCTAssertFalse(game.hallOfFame?.last?.finalists.contains { $0.player == decorated } ?? true)
    }

    func testHallOfFameVoteCapsTheClassAndAddsOneSenior() {
        func candidate(_ id: Int, score firstTeams: Int, last: Int) -> HallOfFameCandidate {
            var resume = HallOfFameResume()
            resume.firstTeam = firstTeams
            return HallOfFameCandidate(player: id, name: "P\(id)", position: .qb, club: 0, lastSeason: last, resume: resume, voteRank: 0, senior: false)
        }
        let modern = (1...9).map { candidate($0, score: 7 + $0, last: 2030) }
        let senior = candidate(50, score: 5, last: 2010)
        let vote = HallOfFameVote.vote(year: 2035, eligible: modern + [senior])
        XCTAssertEqual(vote.inductees.filter { !$0.senior }.map(\.player), [9, 8, 7, 6, 5])
        XCTAssertEqual(vote.inductees.filter(\.senior).map(\.player), [50])
        XCTAssertEqual(vote.finalists.map(\.voteRank), Array(1...vote.finalists.count))
        XCTAssertEqual(vote.finalists.first?.player, 9)
    }

    func testClubHonorsReadFiledSplitsAndCanStopBetweenPlayerHistories() throws {
        var game = Career(seed: 515)
        let player = 900_001
        let other = 900_002
        let oldYear = game.year - 3
        let splitYear = oldYear + 1
        let latestYear = oldYear + 2
        let line = PlayerLine()
        let seasons = [
            PlayerSeason(year: oldYear, club: 7, line: line),
            PlayerSeason(year: splitYear, club: 9, line: line, splits: [7: line, 9: line]),
            PlayerSeason(year: latestYear, club: 7, line: line),
            PlayerSeason(year: latestYear, club: 9, line: line),
        ]
        game.historyArchive.filed[player] = try XCTUnwrap(FiledPlayerSeasons(seasons))
        game.historyArchive.filed[other] = try XCTUnwrap(FiledPlayerSeasons([
            PlayerSeason(year: oldYear, club: 9, line: line),
        ]))
        game.history = (oldYear...latestYear).map {
            SeasonFinish(year: $0, champion: 7, runnerUp: 9, standings: [])
        }
        game.honors = (oldYear...latestYear).map {
            LeagueHonors(year: $0, mvp: player, defender: other, rookie: -1,
                         mvpName: "Filed Winner", defenderName: "Other Inductee", rookieName: "Unawarded")
        }
        let firstTeam = HonorSelection(player: player, name: "Filed Winner", slot: .wr, club: 7, score: 1)
        game.honorRolls = [
            SeasonHonorRoll(year: splitYear, firstTeam: [firstTeam], secondTeam: [], proBowl: [], firstTeamBar: [:]),
        ]
        let members = [(player, "Filed Winner"), (other, "Other Inductee")].map { id, name in
            HallOfFameCandidate(player: id, name: name, position: .wr, club: 9, lastSeason: latestYear,
                                resume: HallOfFameResume(), voteRank: 1, senior: false)
        }
        game.hallOfFame = [HallOfFameClass(year: game.year, inductees: members, finalists: [])]

        let awards = game.clubAwardWinners(7, checkingCancellation: {})
        XCTAssertEqual(awards.map(\.year), [splitYear, splitYear, oldYear])
        XCTAssertEqual(awards.map(\.award), ["First-team All-Pro · WR", "Most valuable player", "Most valuable player"])
        XCTAssertTrue(awards.allSatisfy { $0.player == player })
        XCTAssertEqual(awards, game.clubAwardWinners(7))
        XCTAssertEqual(game.clubHallOfFamers(7, checkingCancellation: {}), [members[0]])
        XCTAssertEqual(game.clubHallOfFamers(7), [members[0]])

        func assertStops(_ read: (() throws -> Void) throws -> Void) {
            var checks = 0
            XCTAssertThrowsError(try read {
                checks += 1
                if checks == 3 { throw CancellationError() }
            }) { error in XCTAssertTrue(error is CancellationError) }
            XCTAssertEqual(checks, 3)
        }
        assertStops { _ = try game.clubAwardWinners(7, checkingCancellation: $0) }
        assertStops { _ = try game.clubHallOfFamers(7, checkingCancellation: $0) }
    }

    func testClubHistoryNamesEachSeasonsFinish() throws {
        let game = try league()
        for club in [game.history.last!.champion, game.history.last!.runnerUp] {
            let rows = game.clubSeasonHistory(club)
            XCTAssertEqual(rows.count, game.history.count)
            XCTAssertNotNil(rows.first?.seed)
            XCTAssertNotNil(rows.first?.coach)
        }
        XCTAssertEqual(game.clubSeasonHistory(game.history.last!.champion).first?.result, "Won the championship")
        XCTAssertEqual(game.clubChampionships(game.history.last!.champion), [game.history.last!.year])
        let missed = game.clubs.indices.filter { club in
            !(0..<2).flatMap { Standings.seeds(game.history.last!.standings, conference: $0) }.contains(club)
        }
        XCTAssertEqual(missed.count, 18)
        XCTAssertTrue(missed.allSatisfy { game.clubSeasonHistory($0).first?.result == "Missed the playoffs" })
        XCTAssertFalse(game.coachRecords().isEmpty)
        XCTAssertEqual(game.coachRecords().reduce(0) { $0 + $1.titles }, 1)
        XCTAssertFalse(game.recordBook(.passYards, span: .game).isEmpty)
        XCTAssertFalse(game.teamRecords().isEmpty)
    }
}
