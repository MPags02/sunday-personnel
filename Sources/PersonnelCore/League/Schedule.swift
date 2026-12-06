import Foundation

public struct Fixture: Codable, Equatable, Identifiable {
    public let id: Int
    public let week, home, away: Int
    public var homeScore: Int?
    public var awayScore: Int?
    public var played: Bool { homeScore != nil }
    public var winner: Int? {
        guard let h = homeScore, let a = awayScore, h != a else { return nil }
        return h > a ? home : away
    }
    public func includes(_ team: Int) -> Bool { home == team || away == team }
}

public enum CalendarMaker {
    /// IDs are grouped into two conferences, four divisions each, four clubs per division.
    /// Use last year's division finish to draw the three standing-based opponents.
    public static func regularSeason(year: Int, finish: [Int], gamesPerClub: Int = LeagueRules.standardGameCount) -> [Fixture] {
        precondition(finish.count == 32 && Set(finish) == Set(0..<32))
        precondition(LeagueRules.scheduleRange.contains(gamesPerClub))
        var rounds = Array(repeating: [(Int, Int)](), count: LeagueRules.standardGameCount)
        let rotation = year % 3 + 1
        let other = [1,2,3].filter { $0 != rotation }
        for conf in 0..<2 {
            for div in 0..<4 {
                let base = conf * 16 + div * 4
                for shift in 1...3 {
                    for slot in 0..<4 where slot < (slot ^ shift) {
                        let first = base + slot, second = base + (slot ^ shift)
                        rounds[shift - 1].append((first, second))
                        rounds[shift + 13].append((second, first))
                    }
                }
                let paired = div ^ rotation
                if div < paired {
                    for offset in 0..<4 {
                        for slot in 0..<4 {
                            let first = base + slot
                            let second = conf * 16 + paired * 4 + (slot + offset) % 4
                            rounds[3 + offset].append(offset.isMultiple(of: 2) ? (first, second) : (second, first))
                        }
                    }
                }
            }
            // The two other division pairings form a four-division cycle, one home and one away.
            let cycle = [0, other[0], other[0] ^ other[1], other[1]]
            for i in 0..<4 {
                let div = cycle[i], visiting = cycle[(i + 1) % 4]
                for rank in 0..<4 {
                    rounds[11 + i % 2].append((finish[conf * 16 + div * 4 + rank],
                                                finish[conf * 16 + visiting * 4 + rank]))
                }
            }
        }
        for div in 0..<4 {
            for slot in 0..<4 {
                for offset in 0..<4 {
                    let first = div * 4 + slot
                    let second = 16 + ((div + year) % 4) * 4 + (slot + offset) % 4
                    rounds[7 + offset].append(offset.isMultiple(of: 2) ? (first, second) : (second, first))
                }
                let first = finish[div * 4 + slot]
                let second = finish[16 + ((div + year + 1) % 4) * 4 + slot]
                rounds[13].append(year.isMultiple(of: 2) ? (first, second) : (second, first))
            }
        }
        if gamesPerClub != LeagueRules.standardGameCount {
            return compactSeason(rounds: rounds, gamesPerClub: gamesPerClub)
        }
        var fixtures: [Fixture] = []
        for (round, games) in rounds.enumerated() {
            // Leave Week 9 open for games moved from other clubs' bye weeks.
            let week = round + (round >= 8 ? 2 : 1)
            for game in games {
                fixtures.append(Fixture(id: fixtures.count, week: week, home: game.0, away: game.1))
            }
        }
        let withByes = ByeWeeks.spread(in: fixtures, year: year, divisionFinish: finish)
        return RivalryCalendar.arrange(withByes, year: year, divisionFinish: finish)
    }

    /// Nonstandard lengths reuse whole matchup rounds and play one round per week.
    private static func compactSeason(rounds: [[(Int, Int)]], gamesPerClub: Int) -> [Fixture] {
        // Keep the first division meeting in short seasons and mix in other divisions and conferences.
        let order = [0, 1, 2, 3, 7, 4, 8, 11, 5, 9, 12, 6, 10, 13, 14, 15, 16]
        let games = (0..<gamesPerClub).flatMap { rounds[order[$0 % order.count]] }
        var edges = games
        // Adding one temporary edge per club in odd seasons lets each closed walk balance its venues.
        if gamesPerClub % 2 != 0 {
            edges += stride(from: 0, to: 32, by: 2).map { ($0, $0 + 1) }
        }
        var incident = Array(repeating: [Int](), count: 32)
        for (index, game) in edges.enumerated() {
            incident[game.0].append(index)
            incident[game.1].append(index)
        }
        var venues = edges
        var placed = Array(repeating: false, count: edges.count)
        for start in incident.indices {
            var home = start
            while let index = incident[home].popLast() {
                guard !placed[index] else { continue }
                let game = edges[index]
                let away = game.0 == home ? game.1 : game.0
                venues[index] = (home, away)
                placed[index] = true
                home = away
            }
        }
        return games.indices.map { index in
            Fixture(id: index, week: index / 16 + 1, home: venues[index].0, away: venues[index].1)
        }
    }
}

public struct TeamStanding: Codable, Equatable, Identifiable {
    public let id: Int
    public var wins = 0, losses = 0, ties = 0, pointsFor = 0, pointsAgainst = 0
    public var against: [Int: OpponentRecord]?
    var percentage: Double { Double(recordPoints) / Double(max(1, 2 * (wins + losses + ties))) }
    var recordPoints: Int { 2 * wins + ties }
    var differential: Int { pointsFor - pointsAgainst }
    public var label: String { ties == 0 ? "\(wins)–\(losses)" : "\(wins)–\(losses)–\(ties)" }
}

public struct OpponentRecord: Codable, Equatable {
    public var games = 0, points = 0
}

public enum Standings {
    public static func table(_ games: [Fixture], through finalRegularWeek: Int = LeagueRules.standardSeasonWeeks) -> [TeamStanding] {
        var table = (0..<32).map { TeamStanding(id: $0) }
        for game in games where game.week <= finalRegularWeek {
            guard let home = game.homeScore, let away = game.awayScore else { continue }
            table[game.home].pointsFor += home
            table[game.home].pointsAgainst += away
            table[game.away].pointsFor += away
            table[game.away].pointsAgainst += home
            for (id, rival, points) in [(game.home,game.away,home == away ? 1 : (home > away ? 2 : 0)),
                                        (game.away,game.home,away == home ? 1 : (away > home ? 2 : 0))] {
                var records = table[id].against ?? [:]
                records[rival, default: OpponentRecord()].games += 1
                records[rival, default: OpponentRecord()].points += points
                table[id].against = records
            }
            if home == away {
                table[game.home].ties += 1
                table[game.away].ties += 1
            } else {
                table[home > away ? game.home : game.away].wins += 1
                table[home > away ? game.away : game.home].losses += 1
            }
        }
        return table
    }

    static func comparableHeadToHead(_ tied: [TeamStanding]) -> [Int: Int]? {
        let members = Set(tied.map(\.id))
        let headToHead = tied.map { row -> (id: Int, games: Int, points: Int) in
            let matches = (row.against ?? [:]).filter { members.contains($0.key) }
            return (row.id, matches.values.reduce(0) { $0 + $1.games }, matches.values.reduce(0) { $0 + $1.points })
        }
        guard let games = headToHead.first?.games, games > 0, headToHead.allSatisfy({ $0.games == games }) else { return nil }
        return Dictionary(uniqueKeysWithValues: headToHead.map { ($0.id, $0.points) })
    }

    /// Orders clubs by record. Ties inside one division or one conference follow the NFL
    /// division and wild-card procedures; `table` supplies the opponents' records for strength
    /// of victory and schedule. Standings saved without opponent records skip the steps that
    /// need them, and a league-wide group keeps head-to-head, then points.
    public static func ranked(_ group: [TeamStanding], table: [TeamStanding]? = nil) -> [TeamStanding] {
        rankedWithReasons(group, table: table).map(\.standing)
    }

    /// The same order as `ranked`, with the step that placed each club ahead of the tied clubs
    /// still below it (nil when it was not tied, or was the last of its tie).
    public static func rankedWithReasons(_ group: [TeamStanding], table: [TeamStanding]? = nil) -> [(standing: TeamStanding, reason: Tiebreak?)] {
        let lookup = Dictionary((table ?? group).map { ($0.id, $0) }, uniquingKeysWith: { first, _ in first })
        let groups = Dictionary(grouping: group, by: \.percentage)
        return groups.keys.sorted(by: >).flatMap { percentage -> [(standing: TeamStanding, reason: Tiebreak?)] in
            var rest = groups[percentage]!
            guard rest.count > 1 else { return rest.map { ($0, nil) } }
            guard Set(rest.map { $0.id / 16 }).count == 1 else { return legacyOrder(rest).map { ($0, nil) } }
            var order: [(standing: TeamStanding, reason: Tiebreak?)] = []
            while rest.count > 1 {
                let (club, reason) = bestOfTie(rest, lookup: lookup)
                order.append((club, reason))
                rest.removeAll { $0.id == club.id }
            }
            return order + rest.map { ($0, nil) }
        }
    }

    /// The steps of the NFL tiebreaking procedures that the saved standings can answer.
    public enum Tiebreak: String {
        case headToHead = "head-to-head"
        case divisionRecord = "division record"
        case commonGames = "record in common games"
        case conferenceRecord = "conference record"
        case strengthOfVictory = "strength of victory"
        case strengthOfSchedule = "strength of schedule"
        case differential = "point differential"
        case pointsScored = "points scored"
        case clubOrder = "league club order"
    }

    static func legacyOrder(_ tied: [TeamStanding]) -> [TeamStanding] {
        let tiePoints = comparableHeadToHead(tied)
        return tied.sorted {
            if let tiePoints, tiePoints[$0.id] != tiePoints[$1.id] { return tiePoints[$0.id]! > tiePoints[$1.id]! }
            if $0.differential != $1.differential { return $0.differential > $1.differential }
            if $0.pointsFor != $1.pointsFor { return $0.pointsFor > $1.pointsFor }
            return $0.id < $1.id
        }
    }

    /// Picks the top club of a tie in one conference. Clubs from one division use the division
    /// procedure. Otherwise each division first keeps only its best club, then the wild-card
    /// procedure runs. Whenever a step separates some clubs but not one, the rest start over.
    static func bestOfTie(_ tied: [TeamStanding], lookup: [Int: TeamStanding]) -> (TeamStanding, Tiebreak?) {
        guard tied.count > 1 else { return (tied[0], nil) }
        let sameDivision = Set(tied.map { $0.id / 4 }).count == 1
        var pool = tied
        if !sameDivision {
            let divisions = Dictionary(grouping: tied, by: { $0.id / 4 })
            if divisions.values.contains(where: { $0.count > 1 }) {
                pool = divisions.keys.sorted().map { bestOfTie(divisions[$0]!, lookup: lookup).0 }
            }
        }
        let steps: [Tiebreak] = sameDivision
            ? [.headToHead, .divisionRecord, .commonGames, .conferenceRecord, .strengthOfVictory, .strengthOfSchedule, .differential, .pointsScored]
            : [.headToHead, .conferenceRecord, .commonGames, .strengthOfVictory, .strengthOfSchedule, .differential, .pointsScored]
        for step in steps {
            guard let values = tiebreakValues(step, pool, division: sameDivision, lookup: lookup) else { continue }
            let best = pool.map { values[$0.id]! }.max()!
            let leaders = pool.filter { values[$0.id]! == best }
            if leaders.count == 1 { return (leaders[0], step) }
            if leaders.count < pool.count { return (bestOfTie(leaders, lookup: lookup).0, step) }
        }
        return (pool.min { $0.id < $1.id }!, .clubOrder)
    }

    /// Each club's value for one step, higher is better; nil when the step cannot apply.
    static func tiebreakValues(_ step: Tiebreak, _ pool: [TeamStanding], division: Bool, lookup: [Int: TeamStanding]) -> [Int: Double]? {
        func record(_ row: TeamStanding, _ include: (Int) -> Bool) -> (points: Int, games: Int) {
            (row.against ?? [:]).filter { include($0.key) }.values.reduce((0, 0)) { ($0.0 + $1.points, $0.1 + $1.games) }
        }
        // A club with no games in the group sits at .500 rather than below a club that lost them.
        func share(_ value: (points: Int, games: Int)) -> Double { value.games == 0 ? 0.5 : Double(value.points) / Double(2 * value.games) }
        guard pool.allSatisfy({ $0.against != nil }) || step == .differential || step == .pointsScored else { return nil }
        let members = Set(pool.map(\.id))
        switch step {
        case .headToHead:
            if division || pool.count == 2 {
                return comparableHeadToHead(pool).map { $0.mapValues(Double.init) }
            }
            // Three or more wild-card clubs: only a club that swept, or was swept by, every other counts.
            let values = Dictionary(uniqueKeysWithValues: pool.map { row -> (Int, Double) in
                let series = members.subtracting([row.id]).map { row.against?[$0] ?? OpponentRecord() }
                if series.allSatisfy({ $0.games > 0 && $0.points == 2 * $0.games }) { return (row.id, 1) }
                if series.allSatisfy({ $0.games > 0 && $0.points == 0 }) { return (row.id, -1) }
                return (row.id, 0)
            })
            return Set(values.values).count > 1 ? values : nil
        case .divisionRecord:
            return Dictionary(uniqueKeysWithValues: pool.map { row in (row.id, share(record(row) { $0 / 4 == row.id / 4 })) })
        case .conferenceRecord:
            return Dictionary(uniqueKeysWithValues: pool.map { row in (row.id, share(record(row) { $0 / 16 == row.id / 16 })) })
        case .commonGames:
            let common = pool.map { Set(($0.against ?? [:]).filter { $0.value.games > 0 }.keys) }
                .reduce(Set(0..<32)) { $0.intersection($1) }.subtracting(members)
            guard !common.isEmpty else { return nil }
            let records = pool.map { ($0.id, record($0) { common.contains($0) }) }
            if !division && records.contains(where: { $0.1.games < 4 }) { return nil }
            return Dictionary(uniqueKeysWithValues: records.map { ($0.0, share($0.1)) })
        case .strengthOfVictory, .strengthOfSchedule:
            var values: [Int: Double] = [:]
            for row in pool {
                var points = 0.0, games = 0.0
                for (opponent, series) in row.against ?? [:] {
                    guard let other = lookup[opponent] else { return nil }
                    // A win counts the beaten club's record once, a tie half.
                    let weight = step == .strengthOfVictory ? Double(series.points) / 2 : Double(series.games)
                    points += weight * Double(other.recordPoints)
                    games += weight * Double(2 * (other.wins + other.losses + other.ties))
                }
                values[row.id] = games > 0 ? points / games : 0
            }
            return values
        case .differential:
            return Dictionary(uniqueKeysWithValues: pool.map { ($0.id, Double($0.differential)) })
        case .pointsScored:
            return Dictionary(uniqueKeysWithValues: pool.map { ($0.id, Double($0.pointsFor)) })
        case .clubOrder:
            return nil
        }
    }

    public static func seeds(_ table: [TeamStanding], conference: Int) -> [Int] {
        let teams = table.filter { $0.id / 16 == conference }
        let winners = (0..<4).map { division in ranked(teams.filter { $0.id / 4 % 4 == division }, table: table)[0] }
        let leaders = Set(winners.map(\.id))
        return ranked(winners, table: table).map(\.id) + ranked(teams.filter { !leaders.contains($0.id) }, table: table).prefix(3).map(\.id)
    }
}
