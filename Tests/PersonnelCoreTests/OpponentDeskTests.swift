import XCTest
@testable import PersonnelCore

/// The figures behind the matchup brief, club report, schedule and advance sheet (#495).
final class OpponentDeskTests: XCTestCase {
    private func quietCareer(seed: UInt64) throws -> (career: Career, club: Int) {
        var game = Career(seed: seed)
        let club = game.openings[0]
        try game.acceptJob(club)
        var prefs = AdvancePreferences()
        prefs.starterInjury = false
        prefs.tradeCalls = false
        prefs.scoutingUpdates = false
        game.advancePreferences = prefs
        return (game, club)
    }

    func testTeamFiguresReconcileWithTheScheduleAndTeamLinesAndThePreviewMatchesTheAdvance() throws {
        var (game, club) = try quietCareer(seed: 4951)
        XCTAssertTrue(game.teamComparison(club, against: (club + 1) % 32).isEmpty, "No figures before a game is played")

        // The preview says where the calendar stops and how many of the GM's games are played on the way.
        let first = game.advancePreview(to: 23)
        XCTAssertEqual(first.stops, [.tradeDeadline(week: Career.tradeDeadlineWeek), .playoffField(week: 19)])
        let before = game.schedule.filter { $0.includes(club) && $0.played }.count
        let short = game.advancePreview(to: first.arrival)
        try game.advance(to: 23)
        XCTAssertEqual(game.week, first.arrival)
        XCTAssertEqual(game.schedule.filter { $0.includes(club) && $0.played }.count - before, short.games)
        XCTAssertEqual(short.stops, [], "Arriving at the deadline week is not a stop on the way to it")

        let figures = game.clubSeasonFigures()
        XCTAssertEqual(figures.count, 32)
        XCTAssertEqual(figures.map(\.pointsFor).reduce(0, +), figures.map(\.pointsAgainst).reduce(0, +))
        let table = Standings.table(game.schedule)
        for row in figures {
            let played = game.schedule.filter { $0.week <= 18 && $0.played && $0.includes(row.club) }
            XCTAssertEqual(row.games, played.count)
            XCTAssertEqual(row.pointsFor, table[row.club].pointsFor)
            XCTAssertEqual(row.pointsAgainst, table[row.club].pointsAgainst)
            let lines = Array((game.teamStatistics?[row.club] ?? [:]).values)
            XCTAssertEqual(row.passYards, lines.map(\.passYards).reduce(0, +))
            XCTAssertEqual(row.rushYards, lines.map(\.rushYards).reduce(0, +))
            XCTAssertEqual(row.sacksTaken, lines.map(\.sacksTaken).reduce(0, +))
            XCTAssertEqual(row.sacks, lines.map(\.defensiveSacks).reduce(0, +), accuracy: 0.001)
            XCTAssertGreaterThan(row.passYards, 0)
            let share = try XCTUnwrap(row.passShare)
            XCTAssertTrue((0.2...0.9).contains(share))
        }
        // One club's sacks are the sacks its opponents took: the league totals agree.
        XCTAssertEqual(figures.map(\.sacks).reduce(0, +), Double(figures.map(\.sacksTaken).reduce(0, +)), accuracy: 0.001)

        for figure in TeamFigure.allCases {
            let ranks = figures.map { Career.rank(of: $0.club, on: figure, in: figures)! }
            XCTAssertEqual(ranks.min(), 1)
            XCTAssertTrue(ranks.allSatisfy { (1...32).contains($0) })
            let values = figures.map { figure.perGame($0) }
            let best = figure.lowerIsBetter ? values.min()! : values.max()!
            for (index, value) in values.enumerated() where value == best { XCTAssertEqual(ranks[index], 1) }
            // A better figure never ranks behind a worse one.
            for a in figures.indices { for b in figures.indices where (figure.lowerIsBetter ? values[a] < values[b] : values[a] > values[b]) {
                XCTAssertLessThan(ranks[a], ranks[b])
            } }
        }

        let other = (club + 5) % 32
        let rows = game.teamComparison(club, against: other)
        XCTAssertEqual(rows.map(\.figure), TeamFigure.allCases)
        for row in rows {
            XCTAssertEqual(row.ours, row.figure.perGame(figures[club]))
            XCTAssertEqual(row.theirs, row.figure.perGame(figures[other]))
            if let better = row.oursBetter { XCTAssertEqual(better, row.ourRank < row.theirRank) }
            else { XCTAssertEqual(row.ourRank, row.theirRank) }
        }
        // The comparison reads the same from the other side.
        let mirrored = game.teamComparison(other, against: club)
        XCTAssertEqual(mirrored.map(\.ours), rows.map(\.theirs))
        XCTAssertEqual(mirrored.map(\.ourRank), rows.map(\.theirRank))

        // An older save without team lines compares points only.
        var old = game
        old.teamStatistics = nil
        XCTAssertEqual(old.teamComparison(club, against: other).map(\.figure), [.points, .pointsAllowed])

        // Schedule splits agree with the standings and the fixtures.
        for id in [club, other] {
            let splits = game.scheduleSplits(of: id)
            XCTAssertEqual(splits.overall.wins, table[id].wins)
            XCTAssertEqual(splits.overall.losses, table[id].losses)
            XCTAssertEqual(splits.home.wins + splits.away.wins, splits.overall.wins)
            XCTAssertEqual(splits.home.losses + splits.away.losses, splits.overall.losses)
            XCTAssertLessThanOrEqual(splits.division.wins + splits.division.losses + splits.division.ties, 6)
            let fixtures = game.regularSeason(of: id)
            XCTAssertEqual(fixtures.count, 17)
            XCTAssertEqual(splits.gamesLeft, fixtures.filter { !$0.played }.count)
            let share = try XCTUnwrap(splits.remainingOpponentShare)
            XCTAssertTrue((0...1).contains(share))
            let bye = try XCTUnwrap(game.byeWeek(of: id))
            XCTAssertFalse(fixtures.contains { $0.week == bye })
        }

        // From the deadline week the next stop is the playoff field.
        let second = game.advancePreview(to: 23)
        XCTAssertEqual(second.stops, [.playoffField(week: 19)])
        XCTAssertEqual(game.advancePreview(to: game.week + 2).stops, [])
        XCTAssertEqual(game.advancePreview(to: game.week + 2).arrival, game.week + 2)
    }

    func testOwnPlayersRankByTrueRatingAndOtherClubsByTheStaffRead() throws {
        let (game, club) = try quietCareer(seed: 4952)
        let other = (club + 7) % 32
        // The GM's club knows its own players exactly (#239).
        let own = game.bestPlayers(of: club, observer: club, limit: 53)
        XCTAssertEqual(own.count, min(53, game.clubs[club].players.count))
        for player in own {
            let report = game.proScoutingReport(for: player, observer: club)
            XCTAssertEqual(report.low, player.grade)
            XCTAssertEqual(report.high, player.grade)
        }
        XCTAssertEqual(own.map(\.grade), own.map(\.grade).sorted(by: >))
        // Another club's players are ordered by our read of them, whatever their true ratings are (#237).
        let theirs = game.bestPlayers(of: other, observer: club, limit: 53)
        let reads = theirs.map { player -> Int in
            let report = game.proScoutingReport(for: player, observer: club)
            return report.low + report.high
        }
        XCTAssertEqual(reads, reads.sorted(by: >))
        XCTAssertEqual(game.bestPlayers(of: other, observer: club).map(\.id), Array(theirs.prefix(5).map(\.id)))
        let byTruth = game.clubs[other].players.sorted { ($0.grade, -$0.id) > ($1.grade, -$1.id) }.map(\.id)
        XCTAssertEqual(Set(theirs.map(\.id)), Set(byTruth))

        let duels = game.keyDuels(for: club, against: other)
        XCTAssertEqual(duels.map { [$0.ours.position, $0.theirs.position] },
                       [[.ot, .edge], [.wr, .cb], [.cb, .wr], [.edge, .ot], [.qb, .qb]])
        for duel in duels {
            XCTAssertTrue(game.clubs[club].players.contains(duel.ours))
            XCTAssertTrue(game.clubs[other].players.contains(duel.theirs))
            XCTAssertEqual(duel.ours.weeksOut, 0)
            XCTAssertEqual(duel.theirs.weeksOut, 0)
        }
    }

    func testAnInjuredStarterIsListedWithTheNextHealthyPlayerAndLeavesTheDuels() throws {
        var (game, club) = try quietCareer(seed: 4953)
        let other = (club + 3) % 32
        for i in game.clubs[other].players.indices { game.clubs[other].players[i].weeksOut = 0 }
        game.market?.reserves?.injured[other] = []
        XCTAssertTrue(game.unavailablePlayers(of: other).isEmpty)
        let starter = try XCTUnwrap(game.clubs[other].depth(at: .edge).first)
        let index = try XCTUnwrap(game.clubs[other].players.firstIndex { $0.id == starter.id })
        game.clubs[other].players[index].weeksOut = 4
        let out = game.unavailablePlayers(of: other)
        XCTAssertEqual(out.map(\.player.id), [starter.id])
        let next = try XCTUnwrap(out.first?.next)
        XCTAssertNotEqual(next.id, starter.id)
        XCTAssertEqual(next.position, .edge)
        XCTAssertEqual(next.weeksOut, 0)
        XCTAssertEqual(out.first?.onInjuredReserve, false)
        let duel = try XCTUnwrap(game.keyDuels(for: club, against: other).first { $0.theirs.position == .edge })
        XCTAssertEqual(duel.theirs.id, next.id)
        // The lineup still names him as the starter: the chart is the club's, the screen marks him out.
        XCTAssertTrue(game.lineup(of: other, unit: .defense).contains { $0.player.id == starter.id && $0.player.weeksOut == 4 })
    }

    func testLineupFollowsTheDepthChartAndContractsOnFile() throws {
        let (game, club) = try quietCareer(seed: 4954)
        let other = (club + 11) % 32
        let team = game.clubs[other]
        var seen = Set<Int>()
        for unit in LineupUnit.allCases {
            let rows = game.lineup(of: other, unit: unit)
            let jobs = unit.positions.map { min($0.startingJobs(in: team.plan), team.depth(at: $0).count) }.reduce(0, +)
            XCTAssertEqual(rows.count, jobs)
            for row in rows {
                XCTAssertTrue(unit.positions.contains(row.player.position))
                XCTAssertTrue(seen.insert(row.player.id).inserted)
                if game.market?.extensions[row.player.id] == nil {
                    XCTAssertEqual(row.yearsLeft, game.market?.contracts[row.player.id]?.years)
                }
            }
        }
        XCTAssertEqual(Set(LineupUnit.allCases.flatMap(\.positions)), Set(Position.allCases))
        let nearing = game.startersNearingFreeAgency(of: other)
        for player in nearing {
            XCTAssertLessThanOrEqual(game.market?.contracts[player.id]?.years ?? 0, 1)
            XCTAssertNil(game.market?.extensions[player.id])
        }
    }

    func testPicksShowWhatAClubHoldsAndWhatItTradedAway() throws {
        var (game, club) = try quietCareer(seed: 4955)
        let other = (club + 9) % 32
        XCTAssertEqual(game.pickYears(of: other).flatMap(\.held), game.pickYears(of: other).flatMap(\.held).sorted { ($0.year, $0.round) < ($1.year, $1.round) })
        XCTAssertEqual(Set(game.pickYears(of: other).flatMap(\.held).map(\.id)), Set(game.availablePicks(other).map(\.id)))
        XCTAssertTrue(game.pickYears(of: other).flatMap(\.tradedAway).allSatisfy { $0.original == other && $0.owner != other })
        let index = try XCTUnwrap(game.pickRights?.firstIndex { $0.owner == other && $0.original == other && $0.compensatory == nil })
        let moved = try XCTUnwrap(game.pickRights?[index])
        game.pickRights?[index].owner = club
        let theirs = try XCTUnwrap(game.pickYears(of: other).first { $0.year == moved.year })
        XCTAssertTrue(theirs.tradedAway.contains { $0.id == moved.id })
        XCTAssertFalse(theirs.held.contains { $0.id == moved.id })
        let ours = try XCTUnwrap(game.pickYears(of: club).first { $0.year == moved.year })
        XCTAssertTrue(ours.held.contains { $0.id == moved.id && $0.original == other })
    }

    func testMovesAreTheClubsFiledTransactionsNewestFirst() throws {
        let (game, club) = try quietCareer(seed: 4956)
        let market = try XCTUnwrap(game.market)
        let filed = market.transactionYears.sorted(by: >).flatMap { year in
            (market.transactions(in: year) ?? []).reversed().filter { $0.clubIDs?.contains(club) == true }
        }
        let moves = game.clubMoves(club, limit: 500)
        XCTAssertTrue(moves.count >= filed.count)
        XCTAssertEqual(Set(moves.map(\.id)).count, moves.count)
        let tagged = moves.filter { move in filed.contains { $0.summary == move.summary } }
        XCTAssertEqual(tagged.map(\.summary), filed.map(\.summary))
        XCTAssertEqual(game.clubMoves(club, limit: 3).map(\.id), Array(moves.prefix(3).map(\.id)))
        XCTAssertEqual(moves.map(\.year), moves.map(\.year).sorted(by: >))

        XCTAssertEqual(ClubMove.kind(of: "Otters traded G Sam Hill to the Forge"), .trade)
        XCTAssertEqual(ClubMove.kind(of: "Forge claimed LB Leo Ward"), .waiver)
        XCTAssertEqual(ClubMove.kind(of: "Forge released G Tom Varga"), .release)
        XCTAssertEqual(ClubMove.kind(of: "Forge signed WR Kai Voss"), .signing)
        XCTAssertEqual(ClubMove.kind(of: "Forge hired a coordinator"), .staff)
        XCTAssertEqual(ClubMove.kind(of: "Forge selected QB Al Roe"), .draft)
        XCTAssertEqual(ClubMove.kind(of: "Something else happened"), .move)
    }

    func testClubMovesRespectStructuredAffiliationAndLegacyTextInFiledYears() throws {
        var game = Career(seed: 4956)
        let club = try XCTUnwrap(game.openings.first)
        try game.acceptJob(club)
        var market = try XCTUnwrap(game.market)
        let older = game.year - 1
        let name = game.clubs[club].name
        let rival = (club + 1) % game.clubs.count
        let legacy = "\(name) signed a receiver."
        let structured = "The club changed its plans."
        let newest = "The club traded a draft pick."
        market.transactionSeasons = [
            older: [
                LeagueTransaction(phase: .season, week: 4, summary: legacy),
                LeagueTransaction(phase: .season, week: 5, summary: "\(name) took the field."),
                LeagueTransaction(phase: .season, week: 6, summary: "\(name) released a guard.", clubIDs: [rival]),
                LeagueTransaction(phase: .season, week: 7, summary: structured, clubIDs: [club]),
                LeagueTransaction(phase: .season, week: 8, summary: "\(name) hired a coach.", clubIDs: [])
            ],
            game.year: [LeagueTransaction(phase: .season, week: 1, summary: newest, clubIDs: [rival, club])]
        ]
        market.fileTransactions(before: game.year)
        game.market = market

        let moves = game.clubMoves(club)
        XCTAssertEqual(moves.map(\.summary), [newest, structured, legacy])
        XCTAssertEqual(moves.map(\.kind), [.trade, .move, .signing])
        XCTAssertEqual(moves.map(\.id), [game.year * 100_000, older * 100_000 + 3, older * 100_000])
        XCTAssertEqual(game.clubMoves(club, limit: 2), Array(moves.prefix(2)))
        XCTAssertEqual(game.clubMoves(club, limit: 0), [])
    }

    func testLeagueTendenciesSitInsideTheClubs() throws {
        let (game, club) = try quietCareer(seed: 4957)
        let all = game.clubs.indices.map { game.tendencies(of: $0) }
        let league = game.leagueTendencies()
        func inside(_ value: Double, _ values: [Double]) -> Bool { value >= values.min()! - 1e-9 && value <= values.max()! + 1e-9 }
        XCTAssertTrue(inside(league.pressureCalls, all.map(\.pressureCalls)))
        XCTAssertTrue(inside(league.extraProtection, all.map(\.extraProtection)))
        XCTAssertTrue(inside(league.nickel, all.map(\.nickel)))
        XCTAssertNil(league.passShare, "No pass share before a game")
        XCTAssertNil(all[club].passShare)
        XCTAssertEqual(all[club].attack, game.clubs[club].plan.offense)
        XCTAssertEqual(all[club].coverage, game.clubs[club].plan.defense)
        XCTAssertTrue(all.contains { $0.attack == league.attack })
        XCTAssertTrue(all.contains { $0.coverage == league.coverage })
    }
}
