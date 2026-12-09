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

private typealias RecordPerson = (name: String, position: Position?)
typealias CategorizedRecords = [RecordCategory: [RecordEntry]]

private struct CareerRecordTotals {
    var values: [Double]
    var club: Int
}

private struct RecordCandidate {
    let player, club: Int
    let year, week: Int?
    let value: Double

    static func ranksBefore(_ left: Self, _ right: Self) -> Bool {
        if left.value != right.value { return left.value > right.value }
        return (left.year ?? 0, left.week ?? 0, left.player) < (right.year ?? 0, right.week ?? 0, right.player)
    }

    func entry(for person: RecordPerson?) -> RecordEntry {
        RecordEntry(player: player, name: person?.name ?? "Player \(player)", position: person?.position,
                    club: club, year: year, week: week, value: value)
    }
}

/// Keep a bounded pool while streaming history. A stable sort retains the first row for exact ties.
private struct RankedRecords {
    let limit: Int
    private var candidates: [RecordCandidate] = []
    private var cutoff: RecordCandidate?

    init(limit: Int) { self.limit = limit }

    mutating func consider(_ candidate: RecordCandidate) {
        if let cutoff, !RecordCandidate.ranksBefore(candidate, cutoff) { return }
        candidates.append(candidate)
        // Re-rank only after a full batch of new contenders. Subtraction avoids overflowing a large limit.
        if candidates.count - limit >= limit {
            candidates.sort(by: RecordCandidate.ranksBefore)
            candidates.removeLast(candidates.count - limit)
            cutoff = candidates.last
        }
    }

    func leaders() -> [RecordCandidate] {
        Array(candidates.sorted(by: RecordCandidate.ranksBefore).prefix(limit))
    }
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


/// The archived fields consumed by the record categories, including club splits.
private struct RecordBookSeason: Decodable {
    private struct Figures: Decodable {
        let passYards, passTD, rushYards, rushTD, catches, receivingYards, receivingTD, fieldGoals: Int
        let defensiveSacks: Double
        let interceptionsMade: Int?
        let recordedTackles: TackleLine?
        let returnBreakdown: ReturnBreakdown?

        var line: PlayerLine {
            var result = PlayerLine()
            result.passYards = passYards
            result.passTD = passTD
            result.rushYards = rushYards
            result.rushTD = rushTD
            result.catches = catches
            result.receivingYards = receivingYards
            result.receivingTD = receivingTD
            result.fieldGoals = fieldGoals
            result.defensiveSacks = defensiveSacks
            result.interceptionsMade = interceptionsMade
            result.recordedTackles = recordedTackles
            result.returnBreakdown = returnBreakdown
            return result
        }
    }

    let year, club: Int
    private let line: Figures
    private let splits: [Int: Figures]?

    private var season: PlayerSeason {
        PlayerSeason(year: year, club: club, line: line.line, splits: splits?.mapValues(\.line))
    }

    static func read(_ file: FiledPlayerSeasons) -> [PlayerSeason]? {
        file.read([Self].self)?.map(\.season) ?? file.read()
    }
}

public extension Career {
    /// Resolve the displayed record holders using their latest known identity.
    private func recordPeople(for players: Set<Int>, checkingCancellation: () throws -> Void)
        rethrows -> [Int: RecordPerson] {
        guard !players.isEmpty else { return [:] }
        try checkingCancellation()
        var people: [Int: RecordPerson] = [:]
        for id in players {
            try checkingCancellation()
            if let entry = historyArchive.filed[id], let name = entry.lastName {
                people[id] = (name, entry.lastNamedPosition)
            } else if let last = historyArchive.active?[id]?.last(where: { $0.name != nil }) {
                people[id] = (last.name ?? "", last.position)
            }
        }
        for retired in retirees ?? [] where players.contains(retired.id) {
            try checkingCancellation()
            people[retired.id] = (retired.athlete.name, retired.athlete.position)
        }
        try checkingCancellation()
        let current = currentPersonnel()
        for id in players {
            try checkingCancellation()
            if let player = current[id]?.player { people[id] = (player.name, player.position) }
        }
        return people
    }

    /// The league's in-progress season, when its lines are not archived yet.
    internal var liveSeasonLines: [Int: PlayerLine] {
        history.last?.year == year ? [:] : statistics
    }

    /// Season lines for one club: the club's own split when a player played for more than one.
    private func forEachSeasonLine(club: Int?, checkingCancellation: () throws -> Void,
                                   _ visit: (Int, Int, Int, PlayerLine) -> Void) rethrows {
        try historyArchive.visit(in: nil, while: {
            try checkingCancellation()
            return true
        }, readingFiled: RecordBookSeason.read) { id, seasons in
            for season in seasons {
                if let club {
                    if let part = season.splits?[club] { visit(id, season.year, club, part) }
                    else if season.splits == nil, season.club == club { visit(id, season.year, club, season.line) }
                } else {
                    visit(id, season.year, season.club, season.line)
                }
            }
        }
        if history.last?.year != year {
            if let club {
                for (id, line) in teamStatistics?[club] ?? [:] {
                    try checkingCancellation()
                    visit(id, year, club, line)
                }
            } else {
                let people = currentPersonnel()
                for (id, line) in statistics {
                    try checkingCancellation()
                    let parts = teamStatistics?.compactMapValues { $0[id] } ?? [:]
                    let team = parts.max { $0.value.snaps == $1.value.snaps ? $0.key > $1.key : $0.value.snaps < $1.value.snaps }?.key
                    visit(id, year, team ?? people[id]?.club ?? -1, line)
                }
            }
        }
    }

    /// League or club leaders in one category. Ties keep the earlier year, then the lower player id.
    func recordBook(_ category: RecordCategory, span: RecordSpan, club: Int? = nil, limit: Int = 10) -> [RecordEntry] {
        recordBook(category, span: span, club: club, limit: limit, checkingCancellation: {})
    }

    func recordBook(_ category: RecordCategory, span: RecordSpan, club: Int? = nil, limit: Int = 10,
                    checkingCancellation: () throws -> Void) rethrows -> [RecordEntry] {
        guard limit > 0 else { return [] }
        try checkingCancellation()
        var records = RankedRecords(limit: limit)
        switch span {
        case .season:
            try forEachSeasonLine(club: club, checkingCancellation: checkingCancellation) { player, year, team, line in
                let value = category.value(line)
                if value > 0 {
                    records.consider(RecordCandidate(player: player, club: team, year: year, week: nil, value: value))
                }
            }
        case .career:
            var totals: [Int: Double] = [:], teams: [Int: Set<Int>] = [:]
            try forEachSeasonLine(club: club, checkingCancellation: checkingCancellation) { player, _, team, line in
                totals[player, default: 0] += category.value(line)
                teams[player, default: []].insert(team)
            }
            for (id, value) in totals {
                try checkingCancellation()
                guard value > 0 else { continue }
                let only = teams[id]?.count == 1 ? teams[id]?.first : nil
                records.consider(RecordCandidate(player: id, club: club ?? only ?? -1, year: nil, week: nil, value: value))
            }
        case .game:
            let keys = category.gameKeys
            try forEachGameLogPage(checkingCancellation: checkingCancellation) { games in
                for game in games {
                    try checkingCancellation()
                    for (id, team, value) in game.values(for: keys) where value > 0 {
                        guard club == nil || club == team else { continue }
                        records.consider(RecordCandidate(player: id, club: team, year: game.year, week: game.week, value: value))
                    }
                }
            }
        }
        try checkingCancellation()
        let ranked = records.leaders()
        let people = try recordPeople(for: Set(ranked.map(\.player)), checkingCancellation: checkingCancellation)
        return ranked.map { $0.entry(for: people[$0.player]) }
    }

    /// Prepare all season and career categories together while each player history is available.
    internal func seasonAndCareerRecords(club: Int?, limit: Int = 10,
                                         checkingCancellation: () throws -> Void) rethrows -> [RecordSpan: CategorizedRecords] {
        guard limit > 0 else { return [:] }
        try checkingCancellation()
        let categories = RecordCategory.allCases
        var season = categories.map { _ in RankedRecords(limit: limit) }
        var career = categories.map { _ in RankedRecords(limit: limit) }
        var totals: [Int: CareerRecordTotals] = [:]
        let empty = Array(repeating: 0.0, count: categories.count)
        try forEachSeasonLine(club: club, checkingCancellation: checkingCancellation) { player, year, team, line in
            var total = totals.removeValue(forKey: player) ?? CareerRecordTotals(values: empty, club: team)
            if total.club != team { total.club = -1 }
            for index in categories.indices {
                let value = categories[index].value(line)
                total.values[index] += value
                if value > 0 {
                    season[index].consider(RecordCandidate(player: player, club: team, year: year, week: nil, value: value))
                }
            }
            totals[player] = total
        }
        for (player, total) in totals {
            try checkingCancellation()
            for (index, value) in total.values.enumerated() where value > 0 {
                career[index].consider(RecordCandidate(player: player, club: club ?? total.club, year: nil, week: nil, value: value))
            }
        }
        return try recordGroups([.season: season, .career: career], categories: categories,
                                checkingCancellation: checkingCancellation)
    }

    /// Decode each eligible game's counts once for all single-game categories.
    internal func categorizedGameRecords(club: Int?, limit: Int = 10,
                                         checkingCancellation: () throws -> Void) rethrows -> CategorizedRecords {
        guard limit > 0 else { return [:] }
        try checkingCancellation()
        let categories = RecordCategory.allCases
        let keys = categories.map(\.gameKeys)
        var records = categories.map { _ in RankedRecords(limit: limit) }
        try forEachGameLogPage(checkingCancellation: checkingCancellation) { games in
            for game in games {
                try checkingCancellation()
                if let club, club != game.home && club != game.away { continue }
                guard let counts = game.readCounts() else { continue }
                for index in categories.indices {
                    let values = game.values(for: keys[index], counts: counts)
                    for (player, team, value) in values where value > 0 && (club == nil || club == team) {
                        records[index].consider(RecordCandidate(player: player, club: team, year: game.year,
                                                                 week: game.week, value: value))
                    }
                }
            }
        }
        let groups = try recordGroups([.game: records], categories: categories,
                                      checkingCancellation: checkingCancellation)
        return groups[.game] ?? [:]
    }

    private func recordGroups(_ pools: [RecordSpan: [RankedRecords]], categories: [RecordCategory],
                              checkingCancellation: () throws -> Void) rethrows -> [RecordSpan: CategorizedRecords] {
        try checkingCancellation()
        let finalists = pools.mapValues { $0.map { $0.leaders() } }
        let ids = Set(finalists.values.joined().joined().map(\.player))
        let people = try recordPeople(for: ids, checkingCancellation: checkingCancellation)
        return finalists.mapValues { rankings in
            Dictionary(uniqueKeysWithValues: zip(categories, rankings).map { category, leaders in
                (category, leaders.map { $0.entry(for: people[$0.player]) })
            })
        }
    }

    /// Resolve several leaders from the same club's career lines in one pass through the archive.
    func clubCareerLeaders(_ categories: [RecordCategory], club: Int) -> [RecordCategory: RecordEntry] {
        clubCareerLeaders(categories, club: club, checkingCancellation: {})
    }

    func clubCareerLeaders(_ categories: [RecordCategory], club: Int,
                           checkingCancellation: () throws -> Void) rethrows -> [RecordCategory: RecordEntry] {
        guard !categories.isEmpty else { return [:] }
        try checkingCancellation()
        let empty = Array(repeating: 0.0, count: categories.count)
        var totals: [Int: [Double]] = [:]
        try forEachSeasonLine(club: club, checkingCancellation: checkingCancellation) { player, _, _, line in
            for (index, category) in categories.enumerated() {
                totals[player, default: empty][index] += category.value(line)
            }
        }
        var leaders: [RecordCategory: RecordCandidate] = [:]
        for (index, category) in categories.enumerated() {
            try checkingCancellation()
            guard let top = totals.max(by: { left, right in
                let lhs = left.value[index], rhs = right.value[index]
                return lhs == rhs ? left.key > right.key : lhs < rhs
            }), top.value[index] > 0 else { continue }
            leaders[category] = RecordCandidate(player: top.key, club: club, year: nil, week: nil, value: top.value[index])
        }
        let people = try recordPeople(for: Set(leaders.values.map(\.player)), checkingCancellation: checkingCancellation)
        return leaders.mapValues { $0.entry(for: people[$0.player]) }
    }

    /// Club records from closed seasons: wins, points and single-game scoring.
    func teamRecords(club: Int? = nil) -> [TeamRecordEntry] {
        teamRecords(club: club, checkingCancellation: {})
    }

    func teamRecords(club: Int? = nil, checkingCancellation: () throws -> Void) rethrows -> [TeamRecordEntry] {
        try checkingCancellation()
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
        var highest: (year: Int, week: Int, club: Int, opponent: Int, points: Int, allowed: Int)?
        func consider(_ game: LeagueGameStats, team: Int, opponent: Int, points: Int, allowed: Int) {
            guard club == nil || club == team else { return }
            if let highest {
                let earlier = (game.year, game.week, team) < (highest.year, highest.week, highest.club)
                guard points > highest.points || (points == highest.points && earlier) else { return }
            }
            highest = (game.year, game.week, team, opponent, points, allowed)
        }
        try forEachGameLogPage(checkingCancellation: checkingCancellation) { games in
            for game in games {
                try checkingCancellation()
                consider(game, team: game.home, opponent: game.away, points: game.homePoints, allowed: game.awayPoints)
                consider(game, team: game.away, opponent: game.home, points: game.awayPoints, allowed: game.homePoints)
            }
        }
        if let top = highest {
            rows.append(TeamRecordEntry(title: "Most points in a game", club: top.club, year: top.year,
                detail: "\(top.points)–\(top.allowed) vs \(clubs[top.opponent].name) · \(Career.weekName(top.week))"))
        }
        return rows
    }

    /// Head coaches' records from seasons that filed the coach at season's end.
    func coachRecords(club: Int? = nil) -> [CoachRecord] {
        coachRecords(club: club, checkingCancellation: {})
    }

    func coachRecords(club: Int? = nil, checkingCancellation: () throws -> Void) rethrows -> [CoachRecord] {
        var records: [Int: CoachRecord] = [:]
        for season in history {
            try checkingCancellation()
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
        return values(for: keys, counts: counts)
    }

    fileprivate func values(for keys: [String], counts: [String: [Int: Int]]) -> [(player: Int, club: Int, value: Double)] {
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
