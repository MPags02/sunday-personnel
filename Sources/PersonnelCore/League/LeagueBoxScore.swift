import Foundation

/// The result of a regular-season game the GM's club did not play (#504).
public struct LeagueGameResult: GameBookFixture, Equatable {
    public let year, week, fixture, home, away, homePoints, awayPoints: Int
}

public extension Career {
    /// A box score for any filed regular-season game, rebuilt from the figures the league leaderboards keep.
    /// It carries each player's passing, rushing, receiving, defensive and field goal counts. Snap counts,
    /// punt and return yardage, play-by-play and film were never kept for these games, so they stay unknown.
    func leagueBoxScore(year season: Int, fixture: Int) -> (result: LeagueGameResult, book: ArchivedGameBook)? {
        var found: LeagueGameStats?
        forEachGameLogPage(in: [season]) { games in
            if found == nil { found = games.first { $0.year == season && $0.fixture == fixture } }
        }
        guard let game = found, let counts = game.readCounts() else { return nil }
        let cast = currentPersonnel()

        func player(_ id: Int) -> GameBook.Player {
            func count(_ key: String) -> Int { counts[key]?[id] ?? 0 }
            var line = PlayerLine()
            line.attempts = count("passAttempts")
            line.completions = count("completions")
            line.passYards = count(LeaderStat.passing.rawValue)
            line.passTD = count("passTD")
            line.interceptions = count("interceptionsThrown")
            line.sacksTaken = count("measuredSacksTaken")
            if line.sacksTaken > 0 { line.sackLoss = SackLoss(count: line.sacksTaken, yards: count("sackYardsLost")) }
            line.rushes = count("carries")
            line.rushYards = count(LeaderStat.rushing.rawValue)
            line.rushTD = count("rushTD")
            line.targets = count("targets")
            line.catches = count("catches")
            line.receivingYards = count(LeaderStat.receiving.rawValue)
            line.receivingTD = count("receivingTD")
            line.defensiveSacks = counts["halfSackUnits"]?[id].map { Double($0) / 2 } ?? Double(count(LeaderStat.sacks.rawValue))
            line.pressures = count(LeaderStat.pressures.rawValue)
            line.takeaways = count(LeaderStat.takeaways.rawValue)
            let picks = count(LeaderStat.defensiveInterceptions.rawValue)
            let defended = count(LeaderStat.passesDefended.rawValue)
            if picks > 0 || defended > 0 {
                line.interceptionsMade = picks
                line.passBreakups = max(0, defended - picks)
            }
            let tackles = TackleLine(solo: count("soloStops"), withAssist: count("primaryStopsWithHelp"),
                                     assists: count("tackleAssists"), puntReturnStops: count("recordedPuntStops"))
            if tackles != TackleLine() { line.recordedTackles = tackles }
            line.fieldGoals = count(LeaderStat.fieldGoals.rawValue)
            line.fieldGoalAttempts = count("fgAttempts")
            let known = cast[id]?.player
            let last = known == nil ? priorSeasons(id).last : nil
            return GameBook.Player(id: id, name: known?.name ?? last?.name ?? "Player #\(id)",
                                   position: known?.position ?? last?.position, age: nil, line: line)
        }
        func side(_ ids: [Int]) -> [GameBook.Player] {
            ids.map(player).filter { $0.line != PlayerLine() }.sorted { lhs, rhs in
                let a = lhs.line.attempts, b = rhs.line.attempts
                return a == b ? lhs.id < rhs.id : a > b
            }
        }
        let away = side(game.awayPlayerIDs), home = side(game.homePlayerIDs)
        func total(_ stat: BoxStat, _ value: (PlayerLine) -> Int) -> GameBook.Total {
            GameBook.Total(label: stat.rawValue, away: away.reduce(0) { $0 + value($1.line) },
                           home: home.reduce(0) { $0 + value($1.line) })
        }
        let totals = [GameBook.Total(label: BoxStat.points.rawValue, away: game.awayPoints, home: game.homePoints),
                      total(.passing) { $0.passYards }, total(.rushing) { $0.rushYards }, total(.sacks) { $0.sacksTaken }]
        guard let book = ArchivedGameBook(GameBook(totals: totals, away: away, home: home, sackPlays: nil)) else { return nil }
        return (LeagueGameResult(year: game.year, week: game.week, fixture: game.fixture, home: game.home, away: game.away,
                                 homePoints: game.homePoints, awayPoints: game.awayPoints), book)
    }
}
