import XCTest
@testable import PersonnelCore

/// The League wire (#497) shows filed moves, retired careers, the GM's career and coaching hires as tables.
final class LeagueWireTests: XCTestCase {
    private func managed(seed: UInt64 = 497) throws -> (Career, Int) {
        var game = Career(seed: seed)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        return (game, club)
    }

    func testFiledRetiredRowsMatchFullSeasonsAcrossPositions() throws {
        var (game, club) = try managed()
        let champion = (club + 1) % game.clubs.count
        let year = game.year - 1
        game.history = [SeasonFinish(year: year, champion: champion, runnerUp: club,
                                     standings: Standings.table(game.schedule))]
        game.honorRolls = [HonorBallot.vote(year: year, lines: [])]

        let totals: [(Position, Double?)] = [
            (.qb, 4_200), (.rb, 1_402), (.wr, 973), (.edge, 12.5),
            (.cb, 5), (.lb, 109), (.k, 38), (.te, nil)
        ]
        var line = PlayerLine()
        line.snaps = 866
        line.passYards = 4_200
        line.rushYards = 1_402
        line.receivingYards = 973
        line.defensiveSacks = 12.5
        line.interceptionsMade = 5
        line.recordedTackles = TackleLine(solo: 50, withAssist: 39, assists: 20)
        line.fieldGoals = 38

        var retirements: [RetiredPlayer] = []
        var seasons: [Int: [PlayerSeason]] = [:]
        var expected: [Int: Double?] = [:]
        for (position, total) in totals {
            let index = try XCTUnwrap(game.clubs[club].players.firstIndex { $0.position == position })
            let player = game.clubs[club].players.remove(at: index)
            var seasonLine = line
            if total == nil { seasonLine.snaps = 0 }
            retirements.append(RetiredPlayer(athlete: player, clubID: club, year: game.year))
            seasons[player.id] = [PlayerSeason(year: year, club: club, line: seasonLine, name: player.name,
                                                position: position, splits: [champion: seasonLine, club: PlayerLine()])]
            expected.updateValue(total, forKey: player.id)
        }
        game.retirees = retirements
        game.playerHistory = seasons
        let decoded = game.retiredCareers()
        XCTAssertEqual(decoded.count, totals.count)
        for row in decoded {
            let total = try XCTUnwrap(expected[row.player])
            XCTAssertEqual(row.stat, total, row.position.rawValue)
            XCTAssertEqual(row.championships, 1, row.name)
        }

        game.fileRetiredPlayerHistories()
        XCTAssertEqual(game.historyArchive.filed.count, totals.count)
        XCTAssertEqual(game.retiredCareers(), decoded)
    }

    func testEachFiledSentenceReadsAsItsKindWithItsClubsAndFigures() throws {
        let (game, _) = try managed()
        let names = game.clubs.map(\.name)
        let a = 3, b = 17
        func read(_ text: String, clubs: [Int] = [a]) -> WireSentence { WireSentence.read(text, names: names, clubs: clubs) }

        let signing = read("Sam Poe chose \(names[a]) for 4 years at $12.50M per year. He liked the role.")
        XCTAssertEqual(signing.kind, .signed)
        XCTAssertEqual(signing.to, a)
        XCTAssertEqual(signing.years, 4)
        XCTAssertEqual(signing.annual, 12_500)

        let oneYear = read("Sam Poe chose \(names[a]) for one year at $1.10M per year. He liked the role.")
        XCTAssertEqual(oneYear.years, 1)
        XCTAssertEqual(oneYear.annual, 1_100)

        let midseason = read("Sam Poe chose \(names[a]) for $612,000 for 9 salary weeks · $1,224,000/yr. He liked the role.")
        XCTAssertEqual(midseason.kind, .signed)
        XCTAssertEqual(midseason.annual, 1_224)
        XCTAssertEqual(midseason.weeks, 9)
        XCTAssertNil(midseason.years)

        let retained = read("\(names[a]) retained Sam Poe · 3 years at $8.00M per year, $11.25M guaranteed.")
        XCTAssertEqual(retained.kind, .extended)
        XCTAssertEqual([retained.to, retained.years, retained.annual, retained.guaranteed], [a, 3, 8_000, 11_250])

        let extended = read("Sam Poe agreed to a 5-year extension with \(names[a]).")
        XCTAssertEqual(extended.kind, .extended)
        XCTAssertEqual([extended.to, extended.years], [a, 5])

        let release = read("\(names[a]) released Sam Poe.")
        XCTAssertEqual(release.kind, .released)
        XCTAssertEqual(release.from, a)
        XCTAssertNil(release.to)
        XCTAssertEqual(read("\(names[a]) released Sam Poe from its practice squad.").kind, .released)

        let claim = read("\(names[b]) claimed Sam Poe on waivers from \(names[a]).", clubs: [a, b])
        XCTAssertEqual(claim.kind, .claimed)
        XCTAssertEqual([claim.from, claim.to], [a, b])

        let pick = read("Pick 37: \(names[b]) selected Sam Poe, WR.", clubs: [b])
        XCTAssertEqual(pick.kind, .drafted)
        XCTAssertEqual([pick.pick, pick.to], [37, b])

        let reserve = read("\(names[a]) moved Sam Poe to injured reserve with 8 weeks projected recovery.")
        XCTAssertEqual(reserve.kind, .injured)
        XCTAssertEqual(reserve.weeks, 8)
        XCTAssertEqual(read("\(names[a]) activated Sam Poe.").kind, .activated)
        XCTAssertEqual(read("Sam Poe joined the \(names[a]) practice squad.").kind, .practice)
        XCTAssertEqual(read("Sam Poe joined the \(names[a]) practice squad.").to, a)

        let tag = read("\(names[a]) used its franchise tag on Sam Poe for $31.20M fully guaranteed.")
        XCTAssertEqual(tag.kind, .tagged)
        XCTAssertEqual([tag.years, tag.annual, tag.guaranteed], [1, 31_200, 31_200])
        XCTAssertEqual(read("\(names[a]) used its franchise tag on Sam Poe.").kind, .tagged)

        let option = read("\(names[a]) exercised Sam Poe's $14,250,000 fifth-year option.")
        XCTAssertEqual(option.kind, .option)
        XCTAssertEqual(option.annual, 14_250)
        XCTAssertNil(read("\(names[a]) declined Sam Poe's fifth-year option.").annual)

        let restructure = read("\(names[a]) restructured Sam Poe's contract. $9,000,000 converted to a bonus and $6,750,000 in cap room created.")
        XCTAssertEqual(restructure.kind, .restructured)
        XCTAssertEqual(restructure.annual, 6_750)

        XCTAssertEqual(read("Sam Poe is holding out of \(names[a])'s camp for a new contract.").kind, .holdout)
        let back = read("Sam Poe ended his holdout with \(names[a]) · 3 years at $20.00M per year, $30.00M guaranteed.")
        XCTAssertEqual(back.kind, .holdout)
        XCTAssertEqual([back.years, back.annual, back.guaranteed], [3, 20_000, 30_000])

        XCTAssertEqual(read("\(names[a]) hired Lou Pagel as offensive coordinator.").kind, .staff)
        XCTAssertEqual(read("Sam Poe cleared waivers.").kind, .note)

        let trade = read("\(names[a]) traded Sam Poe, 2031 R3 (\(names[a])) to \(names[b]) for Al Roe Jr., 2031 R2 · #40 (\(names[b])). A reason.",
                         clubs: [a, b])
        XCTAssertEqual(trade.kind, .traded)
        XCTAssertEqual([trade.from, trade.to], [a, b])
        XCTAssertEqual(trade.give, "Sam Poe, 2031 R3 (\(names[a]))")
        XCTAssertTrue(trade.get?.hasPrefix("Al Roe Jr., 2031 R2 · #40 (\(names[b])).") == true)
    }

    func testATradeRowListsWhatEachClubReceivedAndAReleaseKeepsItsDeadMoney() throws {
        var (game, club) = try managed()
        let partner = (club + 5) % 32
        let sent = try XCTUnwrap(game.clubs[club].players.first), back = try XCTUnwrap(game.clubs[partner].players.first)
        var market = try XCTUnwrap(game.market)
        market.newsYear = game.year
        market.newsWeek = 4
        let names = game.clubs.map(\.name)
        market.appendNews("\(names[club]) traded \(sent.name), 2031 R3 (\(names[club])) to \(names[partner]) for \(back.name), 2031 R2 · #40 (\(names[partner])).",
                          clubs: [club, partner], players: [sent.id, back.id])
        market.appendNews("Preseason 1 · \(names[0]) 17, \(names[1]) 10.")
        market.appendNews("\(names[club]) released \(sent.name).", clubs: [club], players: [sent.id],
                          figures: TransactionFigures(dead: 2_400))
        game.market = market

        let rows = game.wireMoves(in: game.year)
        let release = try XCTUnwrap(rows.first)
        XCTAssertEqual(release.kind, .released)
        XCTAssertEqual(release.dead, 2_400)
        XCTAssertEqual(release.player, sent.id)
        XCTAssertEqual(release.name, sent.name)
        XCTAssertEqual(release.position, sent.position)
        XCTAssertEqual(release.period, "Week 4")
        XCTAssertFalse(rows.contains { $0.summary.hasPrefix("Preseason") })

        let trade = try XCTUnwrap(rows.first { $0.kind == .traded })
        XCTAssertNil(trade.player)
        XCTAssertEqual(trade.sides.map(\.club), [club, partner])
        XCTAssertEqual(trade.sides[0].pieces.map(\.name), [back.name, "2031 R2 · #40 (\(names[partner]))"])
        XCTAssertEqual(trade.sides[0].pieces.map(\.player), [back.id, nil])
        XCTAssertEqual(trade.sides[1].pieces.map(\.name), [sent.name, "2031 R3 (\(names[club]))"])
        XCTAssertTrue(trade.involves(club) && trade.involves(partner))

        // A move filed before figures were kept still loads, and reads what its sentence states.
        let old = Data(#"{"phase":"Free agency","week":0,"summary":"Sam Poe chose \#(names[club]) for 2 years at $3.00M per year. Fit.","clubIDs":[\#(club)]}"#.utf8)
        let entry = try JSONDecoder().decode(LeagueTransaction.self, from: old)
        XCTAssertNil(entry.figures)
        let saved = try JSONDecoder().decode(LeagueTransaction.self, from: JSONEncoder().encode(
            LeagueTransaction(phase: .season, week: 2, summary: "x", figures: TransactionFigures(years: 2, annual: 3_000))))
        XCTAssertEqual(saved.figures?.annual, 3_000)
    }

    func testAnActualReleaseFilesItsDeadMoneyAndAContractHeadlineCarriesItsTerms() throws {
        var (game, club) = try managed()
        var market = try XCTUnwrap(game.market)
        market.newsYear = game.year
        market.newsWeek = 1
        game.market = market
        let player = try XCTUnwrap(game.clubs[club].players.first { (game.market?.releaseCharges(for: $0.id).reduce(0, +) ?? 0) > 0 })
        let owed = try XCTUnwrap(game.market?.releaseCharges(for: player.id).reduce(0, +))
        try game.release(player.id)
        let row = try XCTUnwrap(game.wireMoves(in: game.year).first { $0.kind == .released && $0.player == player.id })
        XCTAssertEqual(row.dead, owed)
        XCTAssertEqual(row.from, club)

        var ledger = try XCTUnwrap(game.market)
        let star = try XCTUnwrap(game.clubs[club].players.first)
        let deal = try Deal(annual: ledger.cap / 6, years: 4, guaranteed: ledger.cap / 4, shape: .even)
        ledger.appendNews("\(star.name) agreed to a 4-year extension with \(game.clubs[club].name).", clubs: [club],
                          players: [star.id], headline: .contract, figures: TransactionFigures(deal: deal))
        game.market = ledger
        let headline = try XCTUnwrap(game.leagueFeed.first { $0.kind == .contract && $0.playerID == star.id })
        XCTAssertEqual(headline.figure, Career.wireMoney(deal.originalAnnual))
        XCTAssertEqual(headline.caption, "4 yr · \(Career.wireMoney(deal.guaranteed)) gtd")
        XCTAssertEqual(headline.clubID, club)
    }

    func testTheGMCareerCountsSeasonsPlayoffsAndTitlesAndDatesItsEvents() throws {
        var career = Career(seed: 92)
        let a = career.openings[0], b = career.openings[1]
        try career.acceptJob(a)
        let one = career.clubs[a].name, two = career.clubs[b].name
        career.staffOffice?.jobs = ["2026 · Hired by \(two).", "2027 · Dismissed by \(two) after finishing 6–11.",
                                    "2028 · Hired by \(one)."]
        func season(_ year: Int, _ club: Int, _ wins: Int, champion: Int) -> SeasonFinish {
            var standings = (0..<32).map { TeamStanding(id: $0) }
            standings[club].wins = wins
            standings[club].losses = 17 - wins
            return SeasonFinish(year: year, champion: champion, runnerUp: champion == 31 ? 30 : 31, standings: standings)
        }
        let other = (0..<32).first { $0 != a && $0 != b && $0 != 30 && $0 != 31 } ?? 5
        career.history = [season(2026, b, 8, champion: other), season(2027, b, 6, champion: other),
                          season(2028, a, 12, champion: other), season(2029, a, 14, champion: a)]
        career.year = 2030
        career.schedule = [Fixture(id: 1, week: 1, home: a, away: b, homeScore: 20, awayScore: 17)]

        let history = career.gmHistory
        XCTAssertEqual(history.tenures.map(\.club), [a, b])
        XCTAssertEqual(history.tenures[0].seasons.map(\.year), [2029, 2028])
        XCTAssertEqual(history.tenures[1].seasons.map(\.year), [2027, 2026])
        XCTAssertEqual(history.tenures[0].live?.wins, 1)
        XCTAssertNil(history.tenures[1].live)
        XCTAssertEqual([history.wins, history.losses], [8 + 6 + 12 + 14 + 1, 9 + 11 + 5 + 3])
        XCTAssertEqual(history.titles, 1)
        XCTAssertEqual(history.seasonCount, 5)
        XCTAssertEqual(history.playoffSeasons, history.tenures.flatMap(\.seasons).filter { $0.seed != nil }.count)
        XCTAssertGreaterThanOrEqual(history.playoffSeasons, 2)

        let log = history.log
        XCTAssertEqual(log.map(\.year), log.map(\.year).sorted(by: >))
        XCTAssertEqual(log.first { $0.kind == .champion }?.year, 2029)
        XCTAssertEqual(log.first { $0.kind == .champion }?.record, "14–3")
        XCTAssertEqual(log.first { $0.kind == .dismissed }?.record, "6–11")
        XCTAssertEqual(log.first { $0.kind == .dismissed }?.club, b)
        XCTAssertEqual(log.filter { $0.kind == .hired }.map(\.club), [a, b])
        XCTAssertEqual(Set(log.map(\.id)).count, log.count)
    }

    func testCoachingTreesCountEachCoachHiredOffAMentorsStaffOnce() throws {
        var (game, _) = try managed()
        // Read before the assignment below, which holds the career for writing while it builds the list.
        let year = game.year
        func hire(_ person: Int, _ role: StaffRole, mentor: String?, acting: Bool? = nil) -> CoachAppointment {
            CoachAppointment(year: year, club: 1, previousClub: 2, person: person, name: "Coach \(person)", role: role,
                             mentor: mentor, acting: acting)
        }
        game.staffOffice?.appointments = [hire(1, .offense, mentor: "Hal Brandt"), hire(1, .head, mentor: "Hal Brandt"),
                                          hire(2, .defense, mentor: "Hal Brandt"), hire(3, .special, mentor: "Vic Mancuso"),
                                          hire(4, .head, mentor: nil), hire(5, .offense, mentor: "Vic Mancuso", acting: true)]
        XCTAssertEqual(game.coachingTrees, [
            CoachingTreeLine(mentor: "Hal Brandt", hired: 2, headCoaches: 1, coordinators: 2),
            CoachingTreeLine(mentor: "Vic Mancuso", hired: 1, headCoaches: 0, coordinators: 0)
        ])
    }
}
