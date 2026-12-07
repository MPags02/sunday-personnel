import Foundation

/// The field and the race use the same division-winner and wild-card ordering as the schedule.
public struct PlayoffPicture {
    public let seeds: [Int]
    public let order: [Int]
    public let conference: Int
    private let table: [TeamStanding]
    private let regularFinished: Bool
    private let postseason: [Fixture]
    private let remaining: [Int: Int]
    private let unplayed: [Fixture]

    public init(schedule: [Fixture], conference: Int) {
        self.conference = conference
        let table = Standings.table(schedule)
        self.table = table
        let seeds = Standings.seeds(table, conference: conference)
        self.seeds = seeds
        let divisionWinners = Set(seeds.prefix(4))
        let rest = table.filter { $0.id / 16 == conference && !divisionWinners.contains($0.id) }
        order = Array(seeds.prefix(4)) + Standings.ranked(rest, table: table).map(\.id)
        let regular = schedule.filter { $0.week <= 18 }
        regularFinished = !regular.isEmpty && regular.allSatisfy(\.played)
        unplayed = regular.filter { !$0.played }
        var remaining: [Int: Int] = [:]
        for game in unplayed {
            remaining[game.home, default: 0] += 1
            remaining[game.away, default: 0] += 1
        }
        self.remaining = remaining
        postseason = schedule.filter { $0.week > 18 }
    }

    public var conferenceName: String { conference == 0 ? "Continental" : "Federation" }
    public var title: String { regularFinished ? "Playoff field" : "Playoff race" }
    public var hasResults: Bool {
        table.contains { $0.id / 16 == conference && $0.wins + $0.losses + $0.ties > 0 }
    }
    public func record(for club: Int) -> String { table[club].label }
    public func seed(for club: Int) -> Int? { seeds.firstIndex(of: club).map { $0 + 1 } }

    public func cutLine(name: (Int) -> String) -> String? {
        guard hasResults, !regularFinished else { return nil }
        let inside = order[6], outside = order[7]
        return "#7 \(name(inside)) \(record(for: inside)) · First outside: \(name(outside)) \(record(for: outside))"
    }

    public func seededName(_ club: Int, name: (Int) -> String) -> String {
        guard regularFinished, let seed = seed(for: club) else { return name(club) }
        return "#\(seed) \(name(club))"
    }

    /// A possible tie can still affect a seed, unless the remaining games cannot reverse
    /// an applicable tiebreak. An unknown final scoring margin never establishes a clinch.
    enum Guarantee: String {
        case bye = "Clinched #1 seed and bye"
        case division = "Clinched division"
        case berth = "Clinched playoff berth"
        case out = "Eliminated from playoff race"
    }

    func guaranteed(_ club: Int) -> Guarantee? {
        let points = table[club].recordPoints
        let ceiling = points + 2 * remaining[club, default: 0]
        let rivals = table.filter { $0.id / 16 == conference && $0.id != club }
        let couldCatch = rivals.filter { $0.recordPoints + 2 * remaining[$0.id, default: 0] >= points }
        let cannotCatch = rivals.filter { $0.recordPoints > ceiling }
        if couldCatch.isEmpty { return .bye }
        let divisionRivals = couldCatch.filter { $0.id / 4 == club / 4 }
        if divisionRivals.isEmpty { return .division }
        if divisionRivals.count == 1, let rival = divisionRivals.first,
           rival.recordPoints + 2 * remaining[rival.id, default: 0] == points,
           let series = table[club].against?[rival.id] {
            let rematches = unplayed.filter { $0.includes(club) && $0.includes(rival.id) }.count
            // In a two-club series, points minus games is wins minus losses.
            if series.points - series.games > rematches { return .division }
        }
        // Each division removes one champion before awarding the three wild cards. If the
        // user's club does not win its division, that division also removes a rival champion.
        func wildCards(_ group: [TeamStanding]) -> Int {
            Dictionary(grouping: group, by: { $0.id / 4 }).values.reduce(0) { $0 + max(0, $1.count - 1) }
        }
        if wildCards(couldCatch) < 3 { return .berth }
        if cannotCatch.contains(where: { $0.id / 4 == club / 4 }) && wildCards(cannotCatch) >= 3 {
            return .out
        }
        return nil
    }

    /// True once every regular-season game has a result.
    public var isFinal: Bool { regularFinished }

    func wins(of club: Int) -> Double { Double(table[club].recordPoints) / 2 }

    func raceLine(_ club: Int, index: Int) -> RaceLine {
        let row = table[club]
        func line(_ status: RaceStatus) -> RaceLine {
            RaceLine(club: club, place: index + 1, wins: row.wins, losses: row.losses, ties: row.ties,
                     gamesLeft: remaining[club, default: 0], status: status)
        }
        guard hasResults else { return line(.notStarted) }
        if regularFinished { return line(index < 7 ? .inField : .missed) }
        switch guaranteed(club) {
        case .bye: return line(.clinchedBye)
        case .division: return line(.clinchedDivision)
        case .berth: return line(.clinchedBerth)
        case .out: return line(.eliminated)
        case nil: break
        }
        // Half games between two clubs: the difference in wins plus the difference in losses.
        func margin(_ leader: Int, over trailer: Int) -> Int {
            (table[leader].wins - table[trailer].wins) + (table[trailer].losses - table[leader].losses)
        }
        guard order.count > 7 else { return line(.level) }
        let gap = index < 7 ? margin(club, over: order[7]) : margin(order[6], over: club)
        if gap <= 0 { return line(.level) }
        return line(index < 7 ? .ahead(halfGames: gap) : .behind(halfGames: gap))
    }

    public func status(for club: Int, entering week: Int, name: (Int) -> String) -> String {
        let seed = seed(for: club)
        if !regularFinished {
            guard table[club].wins + table[club].losses + table[club].ties > 0 else { return "Season opener upcoming" }
            let projected = seed.map { "Projected #\($0) \($0 <= 4 ? "division leader" : "wild card")" }
            if let guarantee = guaranteed(club) {
                if let seed, guarantee == .division || guarantee == .berth {
                    return "\(guarantee.rawValue) · projected #\(seed)"
                }
                return guarantee.rawValue
            }
            return projected ?? "Outside projected field"
        }
        guard let seed else { return "Missed playoffs · \(record(for: club))" }
        let clubGames = postseason.filter { $0.includes(club) && $0.week < week && $0.played }
        if let last = clubGames.max(by: { $0.week < $1.week }), let winner = last.winner,
           let homeScore = last.homeScore, let awayScore = last.awayScore {
            if winner != club {
                let own = club == last.home ? homeScore : awayScore
                let other = club == last.home ? awayScore : homeScore
                return "#\(seed) · Lost \(Career.weekName(last.week).lowercased()) \(own)–\(other) to \(name(winner))"
            }
            if last.week == 22 { return "#\(seed) · League champion" }
        }
        if week == 19 && seed == 1 { return "#1 seed · Wild-card bye · Hosts next round" }
        return "#\(seed) \(seed <= 4 ? "division champion" : "wild card")"
    }

    /// Describe ties within their actual seeding pool. An unrelated club tied elsewhere
    /// in the standings can change whether the league considers head-to-head comparable.
    public func tieNote(for club: Int, name: (Int) -> String) -> String? {
        guard table[club].wins + table[club].losses + table[club].ties > 0 else { return nil }
        let division = Standings.rankedWithReasons(table.filter { $0.id / 4 == club / 4 }, table: table)
        let winners = Set(seeds.prefix(4))
        let conferencePool = Standings.rankedWithReasons(table.filter { $0.id / 16 == conference && winners.contains($0.id) == winners.contains(club) }, table: table)
        var pools: [([(standing: TeamStanding, reason: Standings.Tiebreak?)], String)] = []
        if division.first?.standing.percentage == table[club].percentage { pools.append((division, "Division")) }
        pools.append((conferencePool, winners.contains(club) ? "Division champions" : "Wild cards"))
        for (pool, label) in pools {
            let tied = pool.filter { $0.standing.percentage == table[club].percentage }
            guard tied.count > 1, let index = tied.firstIndex(where: { $0.standing.id == club }) else { continue }
            let other = tied[index == 0 ? 1 : index - 1].standing
            let subject = index == 0 ? name(club) : name(other.id)
            let trailing = index == 0 ? name(other.id) : name(club)
            let step = tied[index == 0 ? 0 : index - 1].reason ?? .clubOrder
            let reason = step == .headToHead && tied.count > 2 ? "head-to-head among tied clubs" : step.rawValue
            return "\(label) · \(subject) ahead of \(trailing) on \(reason)."
        }
        return nil
    }
}
