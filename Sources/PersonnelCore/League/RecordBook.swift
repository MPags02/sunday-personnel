import Foundation

public enum RecordCategory: String, CaseIterable, Identifiable {
    case passYards = "Passing yards", passTD = "Passing TD", rushYards = "Rushing yards", rushTD = "Rushing TD"
    case receptions = "Receptions", receivingYards = "Receiving yards", receivingTD = "Receiving TD"
    case scrimmageTD = "Scrimmage TD", sacks = "Sacks", interceptions = "Interceptions", tackles = "Tackles"
    case fieldGoals = "Field goals made", returnYards = "Return yards"
    public var id: Self { self }

    func value(_ line: PlayerLine) -> Double {
        switch self {
        case .passYards: return Double(line.passYards)
        case .passTD: return Double(line.passTD)
        case .rushYards: return Double(line.rushYards)
        case .rushTD: return Double(line.rushTD)
        case .receptions: return Double(line.catches)
        case .receivingYards: return Double(line.receivingYards)
        case .receivingTD: return Double(line.receivingTD)
        case .scrimmageTD: return Double(line.rushTD + line.receivingTD)
        case .sacks: return line.defensiveSacks
        case .interceptions: return Double(line.interceptionsMade ?? 0)
        case .tackles:
            let tackles = line.recordedTackles
            return Double((tackles?.solo ?? 0) + (tackles?.withAssist ?? 0) + (tackles?.assists ?? 0))
        case .fieldGoals: return Double(line.fieldGoals)
        case .returnYards: return Double((line.returnBreakdown?.kickoffs.yards ?? 0) + (line.returnBreakdown?.punts.yards ?? 0))
        }
    }

    /// Keys in the league's per-game counts. Passing, rushing and receiving touchdowns were added to them with the record book.
    var gameKeys: [String] {
        switch self {
        case .passYards: return [LeaderStat.passing.rawValue]
        case .passTD: return ["passTD"]
        case .rushYards: return [LeaderStat.rushing.rawValue]
        case .rushTD: return ["rushTD"]
        case .receptions: return ["catches"]
        case .receivingYards: return [LeaderStat.receiving.rawValue]
        case .receivingTD: return ["receivingTD"]
        case .scrimmageTD: return [LeaderStat.touchdowns.rawValue]
        case .sacks: return [LeaderStat.sacks.rawValue]
        case .interceptions: return [LeaderStat.defensiveInterceptions.rawValue]
        case .tackles: return ["soloStops", "primaryStopsWithHelp", "tackleAssists"]
        case .fieldGoals: return [LeaderStat.fieldGoals.rawValue]
        case .returnYards: return [LeaderStat.kickReturnYards.rawValue, LeaderStat.puntReturnYards.rawValue]
        }
    }

    public func format(_ value: Double) -> String {
        value == value.rounded() ? String(Int(value)) : String(format: "%.1f", value)
    }
}

public enum RecordSpan: String, CaseIterable, Identifiable {
    case game = "Single game", season = "Single season", career = "Career"
    public var id: Self { self }
}

public struct RecordEntry: Identifiable, Equatable {
    public let player: Int
    public let name: String
    public let position: Position?
    /// The club the record was set for, or -1 for a career spread over several clubs.
    public let club: Int
    public let year: Int?
    public let week: Int?
    public let value: Double
    public var id: String { "\(player)-\(year ?? 0)-\(week ?? 0)-\(club)" }
}

public struct TeamRecordEntry: Identifiable, Equatable {
    public let title: String
    public let club: Int
    public let year: Int
    public let detail: String
    public var id: String { "\(title)-\(club)-\(year)" }
}

public struct CoachRecord: Identifiable, Equatable {
    public let coach: Int
    public let name: String
    public var seasons = 0, wins = 0, losses = 0, ties = 0, playoffWins = 0, playoffLosses = 0, titles = 0
    public var clubs: [Int] = []
    public var id: Int { coach }
    public var record: String { ties == 0 ? "\(wins)–\(losses)" : "\(wins)–\(losses)–\(ties)" }
    public var summary: String {
        var parts = ["\(seasons) \(seasons == 1 ? "season" : "seasons")", "Regular season " + record]
        if playoffWins + playoffLosses > 0 { parts.append("Playoffs \(playoffWins)–\(playoffLosses)") }
        if titles > 0 { parts.append("\(titles) \(titles == 1 ? "title" : "titles")") }
        return parts.joined(separator: " · ")
    }
}

public extension Career {
    /// Names and positions for everyone in the league's records, current and retired.
    internal func recordPeople() -> [Int: (name: String, position: Position?)] {
        var people: [Int: (String, Position?)] = [:]
        for (id, seasons) in historyArchive.active ?? [:] {
            if let last = seasons.last(where: { $0.name != nil }) { people[id] = (last.name ?? "", last.position) }
        }
        for (id, entry) in historyArchive.filed {
            if let name = entry.lastName { people[id] = (name, entry.lastNamedPosition) }
        }
        for retired in retirees ?? [] { people[retired.id] = (retired.athlete.name, retired.athlete.position) }
        for (id, entry) in currentPersonnel() { people[id] = (entry.player.name, entry.player.position) }
        return people
    }

    /// The league's in-progress season, when its lines are not archived yet.
    internal var liveSeasonLines: [Int: PlayerLine] {
        history.last?.year == year ? [:] : statistics
    }

    /// Season lines for one club: the club's own split when a player played for more than one.
    internal func seasonLines(club: Int?) -> [(player: Int, year: Int, club: Int, line: PlayerLine)] {
        var rows: [(Int, Int, Int, PlayerLine)] = []
        forEachPlayerHistory { id, seasons in
            for season in seasons {
                if let club {
                    if let part = season.splits?[club] { rows.append((id, season.year, club, part)) }
                    else if season.splits == nil, season.club == club { rows.append((id, season.year, club, season.line)) }
                } else {
                    rows.append((id, season.year, season.club, season.line))
                }
            }
        }
        if history.last?.year != year {
            if let club {
                for (id, line) in teamStatistics?[club] ?? [:] { rows.append((id, year, club, line)) }
            } else {
                let people = currentPersonnel()
                for (id, line) in statistics {
                    let parts = teamStatistics?.compactMapValues { $0[id] } ?? [:]
                    let team = parts.max { $0.value.snaps == $1.value.snaps ? $0.key > $1.key : $0.value.snaps < $1.value.snaps }?.key
                    rows.append((id, year, team ?? people[id]?.club ?? -1, line))
                }
            }
        }
        return rows
    }

    /// Every regular-season game's per-player counts on file, newest seasons included.
    internal var recordedLeagueGames: [LeagueGameStats] {
        var games = leagueGameStats ?? []
        for (_, archive) in leagueGameSeasons ?? [:] { games += archive.read() ?? [] }
        return games
    }

    /// League or club leaders in one category. Ties keep the earlier year, then the lower player id.
    func recordBook(_ category: RecordCategory, span: RecordSpan, club: Int? = nil, limit: Int = 10) -> [RecordEntry] {
        let people = recordPeople()
        func entry(_ id: Int, club: Int, year: Int?, week: Int?, value: Double) -> RecordEntry {
            RecordEntry(player: id, name: people[id]?.name ?? "Player \(id)", position: people[id]?.position,
                        club: club, year: year, week: week, value: value)
        }
        var entries: [RecordEntry] = []
        switch span {
        case .season:
            entries = seasonLines(club: club).compactMap { row in
                let value = category.value(row.line)
                return value > 0 ? entry(row.player, club: row.club, year: row.year, week: nil, value: value) : nil
            }
        case .career:
            var totals: [Int: Double] = [:], teams: [Int: Set<Int>] = [:]
            for row in seasonLines(club: club) {
                totals[row.player, default: 0] += category.value(row.line)
                teams[row.player, default: []].insert(row.club)
            }
            entries = totals.compactMap { id, value in
                guard value > 0 else { return nil }
                let only = teams[id]?.count == 1 ? teams[id]?.first : nil
                return entry(id, club: club ?? only ?? -1, year: nil, week: nil, value: value)
            }
        case .game:
            for game in recordedLeagueGames {
                for (id, team, value) in game.values(for: category.gameKeys) where value > 0 {
                    guard club == nil || club == team else { continue }
                    entries.append(entry(id, club: team, year: game.year, week: game.week, value: value))
                }
            }
        }
        return Array(entries.sorted {
            if $0.value != $1.value { return $0.value > $1.value }
            if ($0.year ?? 0) != ($1.year ?? 0) { return ($0.year ?? 0) < ($1.year ?? 0) }
            if ($0.week ?? 0) != ($1.week ?? 0) { return ($0.week ?? 0) < ($1.week ?? 0) }
            return $0.player < $1.player
        }.prefix(limit))
    }

    /// Club records from closed seasons: wins, points and single-game scoring.
    func teamRecords(club: Int? = nil) -> [TeamRecordEntry] {
        var rows: [TeamRecordEntry] = []
        let seasons = history.flatMap { season in season.standings.filter { club == nil || $0.id == club }.map { (season.year, $0) } }
        func best(_ title: String, _ key: (TeamStanding) -> Int, lowest: Bool = false, detail: (TeamStanding) -> String) {
            let ordered = seasons.sorted { a, b in
                let left = key(a.1), right = key(b.1)
                if left != right { return lowest ? left < right : left > right }
                return a.0 == b.0 ? a.1.id < b.1.id : a.0 < b.0
            }
            if let top = ordered.first { rows.append(TeamRecordEntry(title: title, club: top.1.id, year: top.0, detail: detail(top.1))) }
        }
        best("Most wins in a season", { $0.wins }) { $0.label }
        best("Fewest wins in a season", { $0.wins }, lowest: true) { $0.label }
        best("Most points in a season", { $0.pointsFor }) { "\($0.pointsFor) points" }
        best("Fewest points allowed", { $0.pointsAgainst }, lowest: true) { "\($0.pointsAgainst) points allowed" }
        var games: [(year: Int, week: Int, club: Int, opponent: Int, points: Int, allowed: Int)] = []
        for game in recordedLeagueGames {
            games.append((game.year, game.week, game.home, game.away, game.homePoints, game.awayPoints))
            games.append((game.year, game.week, game.away, game.home, game.awayPoints, game.homePoints))
        }
        let scoring = games.filter { club == nil || $0.club == club }.sorted {
            if $0.points != $1.points { return $0.points > $1.points }
            return ($0.year, $0.week, $0.club) < ($1.year, $1.week, $1.club)
        }
        if let top = scoring.first {
            rows.append(TeamRecordEntry(title: "Most points in a game", club: top.club, year: top.year,
                detail: "\(top.points)–\(top.allowed) vs \(clubs[top.opponent].name) · \(Career.weekName(top.week))"))
        }
        return rows
    }

    /// Head coaches' records from seasons that filed the coach at season's end.
    func coachRecords(club: Int? = nil) -> [CoachRecord] {
        var records: [Int: CoachRecord] = [:]
        for season in history {
            guard let coaches = season.headCoaches else { continue }
            let playoffs = recordedPlayoffGames(in: season.year).map(\.result)
            for (team, coach) in coaches where club == nil || club == team {
                guard let standing = season.standings.first(where: { $0.id == team }) else { continue }
                var record = records[coach.id] ?? CoachRecord(coach: coach.id, name: coach.name)
                record.seasons += 1
                record.wins += standing.wins
                record.losses += standing.losses
                record.ties += standing.ties
                for game in playoffs where game.home == team || game.away == team {
                    let own = game.home == team ? game.homePoints : game.awayPoints
                    let other = game.home == team ? game.awayPoints : game.homePoints
                    if own > other { record.playoffWins += 1 } else if own < other { record.playoffLosses += 1 }
                }
                if season.champion == team { record.titles += 1 }
                if !record.clubs.contains(team) { record.clubs.append(team) }
                records[coach.id] = record
            }
        }
        return records.values.sorted {
            if $0.wins != $1.wins { return $0.wins > $1.wins }
            if $0.titles != $1.titles { return $0.titles > $1.titles }
            return $0.coach < $1.coach
        }
    }
}

extension LeagueGameStats {
    /// Each player's summed counts for the given keys, with the club he played for in this game.
    func values(for keys: [String]) -> [(player: Int, club: Int, value: Double)] {
        guard let counts = readCounts() else { return [] }
        var totals: [Int: Double] = [:]
        for key in keys {
            if key == LeaderStat.sacks.rawValue {
                for (id, halves) in counts["halfSackUnits"] ?? [:] { totals[id, default: 0] += Double(halves) / 2 }
            }
            for (id, value) in counts[key] ?? [:] { totals[id, default: 0] += Double(value) }
        }
        return totals.map { id, value in (id, homePlayerIDs.contains(id) ? home : away, value) }
    }
}
