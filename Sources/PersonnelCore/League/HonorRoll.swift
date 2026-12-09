import Foundation

/// The roster spots on the All-Pro and Pro Bowl teams. Every spot is filled only from recorded production.
public enum HonorSlot: String, Codable, CaseIterable, Identifiable {
    case qb = "QB", rb = "RB", wr = "WR", te = "TE", ot = "OT", og = "OG", c = "C"
    case edge = "EDGE", dt = "DT", lb = "LB", cb = "CB", s = "S", k = "K", p = "P"
    case kickReturner = "Kick returner", puntReturner = "Punt returner", specialTeams = "Special teams"
    public var id: Self { self }

    /// First-team spots, as the All-Pro team lists them. The second team has the same count.
    public var allProSpots: Int {
        switch self {
        case .wr, .lb: return 3
        case .ot, .og, .edge, .dt, .cb, .s: return 2
        default: return 1
        }
    }

    /// Pro Bowl spots in each conference.
    public var proBowlSpots: Int {
        switch self {
        case .wr, .cb: return 4
        case .qb, .rb, .ot, .og, .edge, .dt, .lb, .s: return 3
        case .te, .c: return 2
        default: return 1
        }
    }

    var position: Position? { Position(rawValue: rawValue) }

    /// A scrimmage player must play this share of a full-time starter's snaps to qualify.
    var snapShare: Double {
        switch self {
        case .qb, .ot, .og, .c, .cb, .s: return 0.5
        case .wr, .edge, .lb: return 0.4
        case .te, .dt: return 0.35
        case .rb: return 0.3
        default: return 0
        }
    }

    var offense: Bool { [.qb, .rb, .wr, .te, .ot, .og, .c].contains(self) }
}

public enum HonorTeam: String, Codable, CaseIterable {
    case firstTeam = "First-team All-Pro", secondTeam = "Second-team All-Pro", proBowl = "Pro Bowl"
}

public struct HonorSelection: Codable, Equatable, Identifiable {
    public let player: Int
    public let name: String
    public let slot: HonorSlot
    public let club: Int
    /// The production score that earned the spot. It reads only the season's recorded line.
    public let score: Double
    public var id: String { "\(slot.rawValue)-\(player)" }
}

/// One season's All-Pro and Pro Bowl teams, chosen from saved season lines alone.
public struct SeasonHonorRoll: Codable, Equatable, Identifiable {
    public let year: Int
    public let firstTeam, secondTeam, proBowl: [HonorSelection]
    /// The lowest first-team score at each spot, used to scale career production for the Hall of Fame.
    let firstTeamBar: [String: Double]
    public var id: Int { year }

    public func team(_ team: HonorTeam) -> [HonorSelection] {
        switch team {
        case .firstTeam: return firstTeam
        case .secondTeam: return secondTeam
        case .proBowl: return proBowl
        }
    }

    public func selections(for player: Int) -> [(team: HonorTeam, slot: HonorSlot)] {
        HonorTeam.allCases.flatMap { team in self.team(team).filter { $0.player == player }.map { (team, $0.slot) } }
    }
}

/// What an honor voter may see about a player's season: who he is, where he played and what he recorded.
/// There is deliberately no rating here, true or scouted.
public struct HonorBallotLine: Equatable {
    public let player: Int
    public let name: String
    public let position: Position
    public let club: Int
    public let line: PlayerLine

    public init(player: Int, name: String, position: Position, club: Int, line: PlayerLine) {
        self.player = player
        self.name = name
        self.position = position
        self.club = club
        self.line = line
    }
}

public enum HonorBallot {
    /// Chooses a season's honors. The result depends only on the ballot lines.
    public static func vote(year: Int, lines: [HonorBallotLine]) -> SeasonHonorRoll {
        let scored = scores(lines)
        var first: [HonorSelection] = [], second: [HonorSelection] = [], bowl: [HonorSelection] = []
        var bars: [String: Double] = [:]
        for slot in HonorSlot.allCases {
            let ranked = scored[slot] ?? []
            let spots = slot.allProSpots
            first += ranked.prefix(spots)
            second += ranked.dropFirst(spots).prefix(spots)
            if let bar = ranked.prefix(spots).last?.score { bars[slot.rawValue] = bar }
            for conference in 0..<2 {
                bowl += ranked.filter { $0.club / 16 == conference }.prefix(slot.proBowlSpots)
            }
        }
        return SeasonHonorRoll(year: year, firstTeam: first, secondTeam: second, proBowl: bowl, firstTeamBar: bars)
    }

    /// Every qualified player's production score at each spot, best first. Ties go to the lower player id.
    static func scores(_ lines: [HonorBallotLine]) -> [HonorSlot: [HonorSelection]] {
        let context = LeagueContext(lines)
        var bySlot: [HonorSlot: [HonorSelection]] = [:]
        for entry in lines where entry.club >= 0 {
            var slots: [HonorSlot] = []
            if let slot = HonorSlot(rawValue: entry.position.rawValue) { slots.append(slot) }
            slots += [.kickReturner, .puntReturner, .specialTeams]
            for slot in slots {
                guard context.qualifies(entry, at: slot), let value = score(entry.line, at: slot, context: context) else { continue }
                bySlot[slot, default: []].append(HonorSelection(player: entry.player, name: entry.name, slot: slot,
                                                                club: entry.club, score: (value * 10).rounded() / 10))
            }
        }
        return bySlot.mapValues { picks in
            picks.sorted { $0.score == $1.score ? $0.player < $1.player : $0.score > $1.score }
        }
    }

    /// League rates that set what an average season looks like. Taken from the same season's lines.
    struct LeagueContext {
        var offenseFullTime = 0.0, defenseFullTime = 0.0
        var linePressureRate = 0.07

        init(_ lines: [HonorBallotLine]) {
            func fullTime(_ offense: Bool) -> Double {
                let snaps = lines.filter { (HonorSlot(rawValue: $0.position.rawValue)?.offense ?? false) == offense
                    && ![.k, .p].contains($0.position) }
                    .map { Double($0.line.positionSnaps(at: $0.position)) }.filter { $0 > 0 }.sorted()
                guard !snaps.isEmpty else { return 0 }
                return snaps[min(snaps.count - 1, snaps.count * 9 / 10)]
            }
            offenseFullTime = fullTime(true)
            defenseFullTime = fullTime(false)
            var sets = 0, pressures = 0
            for entry in lines where [.ot, .og, .c].contains(entry.position) {
                guard let film = entry.line.film else { continue }
                sets += film.sackProtection?.sets ?? film.passBlocks
                pressures += film.pressuresAllowed
            }
            if sets > 500 { linePressureRate = Double(pressures) / Double(sets) }
        }

        func qualifies(_ entry: HonorBallotLine, at slot: HonorSlot) -> Bool {
            let line = entry.line
            switch slot {
            case .k: return line.fieldGoalAttempts >= 15
            case .p: return (line.punting?.punts ?? 0) >= 30
            case .kickReturner: return (line.returnBreakdown?.kickoffs.attempts ?? 0) >= 15
            case .puntReturner: return (line.returnBreakdown?.punts.attempts ?? 0) >= 15
            case .specialTeams:
                return ![.k, .p].contains(entry.position) && (line.specialSnaps ?? 0) >= 150
            default:
                let reference = slot.offense ? offenseFullTime : defenseFullTime
                return reference > 0 && Double(line.positionSnaps(at: entry.position)) >= slot.snapShare * reference
            }
        }
    }

    static func score(_ line: PlayerLine, at slot: HonorSlot, context: LeagueContext) -> Double? {
        let lost = Double(line.contactFumbles?.lost ?? 0)
        let tackles = line.recordedTackles
        let made = Double((tackles?.solo ?? 0) + (tackles?.withAssist ?? 0))
        let assisted = Double(tackles?.assists ?? 0)
        let lossTackles = Double(line.lossTackles.map { $0.rushes + $0.catches } ?? 0)
        let breakups = Double(line.passBreakups ?? 0)
        let picks = Double(line.interceptionsMade ?? 0)
        let otherTakeaways = max(0, Double(line.takeaways) - picks)
        let forced = Double(line.contactFumbles?.forced ?? 0)
        let stops = Double(line.runContacts?.stops ?? 0)
        let pickSixes = Double(line.returnBreakdown?.interceptions.touchdowns ?? 0)
        let targeted = Double(line.film?.timesTargeted ?? 0), allowed = Double(line.film?.catchesAllowed ?? 0)
        let rushing = Double(line.rushYards) - 4 * Double(line.rushes) + 20 * Double(line.rushTD)
        switch slot {
        case .qb:
            let sacks = Double(line.sackLoss?.count ?? line.sacksTaken)
            let sackYards = Double(line.sackLoss?.yards ?? line.sacksTaken * 6)
            let adjusted = Double(line.passYards) + 20 * Double(line.passTD) - 45 * Double(line.interceptions) - sackYards
            return adjusted - 5 * (Double(line.attempts) + sacks) + rushing - 40 * lost
        case .rb:
            return Double(line.rushYards + line.receivingYards) + 20 * Double(line.rushTD + line.receivingTD)
                - 2.5 * Double(line.rushes) - 3 * Double(line.targets) - 40 * lost
        case .wr, .te:
            let drops = Double(line.film?.drops ?? 0)
            return Double(line.receivingYards) + 20 * Double(line.receivingTD) - 3.5 * Double(line.targets)
                - 10 * drops - 40 * lost + max(0, rushing)
        case .ot, .og, .c:
            guard let film = line.film else { return nil }
            let sets = Double(film.sackProtection?.sets ?? film.passBlocks)
            let prevented = context.linePressureRate * sets - Double(film.pressuresAllowed)
            return 6 * prevented - 8 * Double(line.sacksAllowed ?? 0) + 0.02 * Double(line.positionSnaps(at: slot.position ?? .ot))
        case .edge, .dt:
            return 25 * line.defensiveSacks + 4 * Double(line.pressures) + 8 * lossTackles + 3 * stops
                + 15 * forced + 20 * (picks + otherTakeaways) + 6 * breakups + made
        case .lb:
            return 2 * made + assisted + 8 * lossTackles + 20 * line.defensiveSacks + 3 * Double(line.pressures)
                + 8 * breakups + 30 * picks + 15 * (forced + otherTakeaways) + 2 * stops + 3 * (targeted - allowed) - allowed
        case .cb:
            return 10 * breakups + 30 * picks + 20 * pickSixes + 2 * (targeted - allowed) - 2 * allowed
                + 15 * (forced + otherTakeaways) + 0.5 * made
        case .s:
            return 10 * breakups + 30 * picks + 20 * pickSixes + 2 * (targeted - allowed) - 2 * allowed
                + 15 * (forced + otherTakeaways) + 1.5 * made + 2 * stops + 15 * line.defensiveSacks + 6 * lossTackles
        case .k:
            let kicks = line.kickScoring
            let extraPoints = Double(kicks?.extraPoints ?? 0) - 0.94 * Double(kicks?.extraPointAttempts ?? 0)
            let long = (kicks?.longestFieldGoal ?? 0) >= 50 ? 2.0 : 0
            return 3 * Double(line.fieldGoals) - 2.55 * Double(line.fieldGoalAttempts) + extraPoints + long
        case .p:
            guard let punting = line.punting, punting.punts > 0 else { return nil }
            let expected = punting.expectedNet > 0 ? Double(punting.expectedNet) : 41 * Double(punting.punts)
            return Double(punting.net) - expected + Double(punting.insideTwenty)
        case .kickReturner:
            guard let returns = line.returnBreakdown?.kickoffs else { return nil }
            return Double(returns.yards) - 22 * Double(returns.attempts) + 40 * Double(returns.touchdowns)
        case .puntReturner:
            guard let returns = line.returnBreakdown?.punts else { return nil }
            let muffs = Double(line.puntMuffs?.lost ?? 0)
            return Double(returns.yards) - 8 * Double(returns.attempts) + 40 * Double(returns.touchdowns) - 30 * muffs
        case .specialTeams:
            let coverage = Double(tackles?.puntReturnStops ?? 0)
            return 5 * coverage + 3 * Double(line.puntsDowned ?? 0) + 2 * Double(line.puntStops ?? 0)
                + 8 * Double(line.onsideRecoveries ?? 0) + 0.02 * Double(line.specialSnaps ?? 0)
        }
    }
}

/// The season awards, chosen from the All-Pro ballot's production scores alone. No rating enters them.
struct AwardBallot {
    let mostValuable, defender, offensiveRookie, defensiveRookie: HonorSelection?

    /// Each player's score at his position against that position's lowest first-team score, so a dominant corner and
    /// a dominant pass rusher compare on the same footing.
    static func dominance(_ pick: HonorSelection, scored: [HonorSlot: [HonorSelection]]) -> Double? {
        guard let bar = scored[pick.slot]?.prefix(pick.slot.allProSpots).last?.score, bar > 0 else { return nil }
        return pick.score / bar
    }

    /// Every skill player's most valuable player measure, best first, as `init` weighs it. Ties go to the lower id.
    static func mostValuableRanking(lines: [HonorBallotLine], standings: [TeamStanding]) -> [(pick: HonorSelection, value: Double)] {
        let scored = HonorBallot.scores(lines)
        let record = Dictionary(uniqueKeysWithValues: standings.map { row -> (Int, Double) in
            let games = row.wins + row.losses + row.ties
            return (row.id, games == 0 ? 0.5 : (Double(row.wins) + 0.5 * Double(row.ties)) / Double(games))
        })
        var ranked: [(pick: HonorSelection, value: Double)] = []
        for slot in [HonorSlot.qb, .rb, .wr, .te] {
            for pick in scored[slot] ?? [] {
                guard pick.score > 0, let bar = scored[slot]?.prefix(2 * slot.allProSpots).last?.score, bar > 0 else { continue }
                ranked.append((pick, pick.score * (pick.score / bar) * (record[pick.club] ?? 0.5)))
            }
        }
        return ranked.sorted { $0.value != $1.value ? $0.value > $1.value : $0.pick.player < $1.pick.player }
    }

    init(lines: [HonorBallotLine], standings: [TeamStanding], rookies: Set<Int>) {
        let scored = HonorBallot.scores(lines)
        let record = Dictionary(uniqueKeysWithValues: standings.map { row -> (Int, Double) in
            let games = row.wins + row.losses + row.ties
            return (row.id, games == 0 ? 0.5 : (Double(row.wins) + 0.5 * Double(row.ties)) / Double(games))
        })
        func best(_ slots: [HonorSlot], value: (HonorSelection) -> Double?) -> HonorSelection? {
            var leader: (pick: HonorSelection, value: Double)?
            for slot in slots {
                for pick in scored[slot] ?? [] {
                    guard let measure = value(pick) else { continue }
                    if let current = leader, current.value > measure || (current.value == measure && current.pick.player < pick.player) {
                        continue
                    }
                    leader = (pick, measure)
                }
            }
            return leader?.pick
        }
        // Offensive scores are all yards of value over a routine play, so they compare directly. The most valuable
        // player's production is weighed by how far it stood above the rest of his position (against its last
        // second-team All-Pro), so a historic season at any position can win, and by what his club won with it.
        mostValuable = best([.qb, .rb, .wr, .te]) { pick in
            guard pick.score > 0, let bar = scored[pick.slot]?.prefix(2 * pick.slot.allProSpots).last?.score, bar > 0 else { return nil }
            return pick.score * (pick.score / bar) * (record[pick.club] ?? 0.5)
        }
        defender = best([.edge, .dt, .lb, .cb, .s]) { Self.dominance($0, scored: scored) }
        // As with the NFL's rookie awards, linemen on offense are honored on the All-Pro ballot, not here.
        offensiveRookie = best([.qb, .rb, .wr, .te]) { pick in
            rookies.contains(pick.player) ? Self.dominance(pick, scored: scored) : nil
        }
        defensiveRookie = best([.edge, .dt, .lb, .cb, .s]) { pick in
            rookies.contains(pick.player) ? Self.dominance(pick, scored: scored) : nil
        }
    }
}

public extension Career {
    /// The season's ballot, read from archived season lines. A season without a recorded position is left off.
    func honorBallot(year season: Int) -> [HonorBallotLine] {
        honorBallot(year: season, checkingCancellation: {})
    }

    internal func honorBallot(year season: Int, checkingCancellation: () throws -> Void) rethrows -> [HonorBallotLine] {
        var fallback: [Int: (name: String, position: Position)]?
        func legacyIdentity(for id: Int) -> (name: String, position: Position)? {
            if fallback == nil {
                var people: [Int: (name: String, position: Position)] = [:]
                for retired in retirees ?? [] { people[retired.id] = (retired.athlete.name, retired.athlete.position) }
                for (player, entry) in currentPersonnel() { people[player] = (entry.player.name, entry.player.position) }
                fallback = people
            }
            return fallback?[id]
        }
        var lines: [HonorBallotLine] = []
        try historyArchive.visit(in: season, while: {
            try checkingCancellation()
            return true
        }) { id, seasons in
            guard let row = seasons.last(where: { $0.year == season }) else { return }
            let identity = row.name == nil || row.position == nil ? legacyIdentity(for: id) : nil
            guard let position = row.position ?? identity?.position else { return }
            let name = row.name ?? identity?.name ?? "Player \(id)"
            lines.append(HonorBallotLine(player: id, name: name, position: position, club: row.club, line: row.line))
        }
        return lines.sorted { $0.player < $1.player }
    }

    /// Every requested season's ballot from one reading of the archive, each the same as `honorBallot(year:)`.
    /// A retired player's seasons are filed as one page, so reading season by season decodes his career once for
    /// every year he played (#577).
    internal func honorBallots(years wanted: Set<Int>) -> [Int: [HonorBallotLine]] {
        var ballots = Dictionary(uniqueKeysWithValues: wanted.map { ($0, [HonorBallotLine]()) })
        guard !wanted.isEmpty else { return ballots }
        var fallback: [Int: (name: String, position: Position)]?
        func legacyIdentity(for id: Int) -> (name: String, position: Position)? {
            if fallback == nil {
                var people: [Int: (name: String, position: Position)] = [:]
                for retired in retirees ?? [] { people[retired.id] = (retired.athlete.name, retired.athlete.position) }
                for (player, entry) in currentPersonnel() { people[player] = (entry.player.name, entry.player.position) }
                fallback = people
            }
            return fallback?[id]
        }
        forEachPlayerHistory { id, seasons in
            // As in the single-season ballot, a player's last row for a year is the one that counts.
            var counted = Set<Int>()
            for row in seasons.reversed() where wanted.contains(row.year) && counted.insert(row.year).inserted {
                let identity = row.name == nil || row.position == nil ? legacyIdentity(for: id) : nil
                guard let position = row.position ?? identity?.position else { continue }
                let name = row.name ?? identity?.name ?? "Player \(id)"
                ballots[row.year]?.append(HonorBallotLine(player: id, name: name, position: position, club: row.club, line: row.line))
            }
        }
        return ballots.mapValues { lines in lines.sorted { $0.player < $1.player } }
    }

    /// The season's All-Pro and Pro Bowl teams. Seasons closed before honors were kept are rebuilt from season lines.
    func honorRoll(year season: Int) -> SeasonHonorRoll? {
        honorRoll(year: season, checkingCancellation: {})
    }

    func honorRoll(year season: Int, checkingCancellation: () throws -> Void) rethrows -> SeasonHonorRoll? {
        try checkingCancellation()
        if let saved = honorRolls?.first(where: { $0.year == season }) { return saved }
        guard history.contains(where: { $0.year == season }) else { return nil }
        let ballot = try honorBallot(year: season, checkingCancellation: checkingCancellation)
        guard !ballot.isEmpty else { return nil }
        try checkingCancellation()
        return HonorBallot.vote(year: season, lines: ballot)
    }

    /// Seasons whose awards can be opened without building a ballot just to check whether one exists.
    var honorSeasons: [Int] {
        honorSeasons(checkingCancellation: {})
    }

    func honorSeasons(checkingCancellation: () throws -> Void) rethrows -> [Int] {
        try checkingCancellation()
        let completed = history.map(\.year)
        let saved = Set((honorRolls ?? []).map(\.year))
        let rebuilt = try archivedHonorYears(in: Set(completed).subtracting(saved), checkingCancellation: checkingCancellation)
        let recorded = saved.union(rebuilt)
        return completed.filter(recorded.contains).sorted(by: >)
    }

    func hasSeasonHonors(year season: Int) -> Bool {
        hasSeasonHonors(year: season, checkingCancellation: {})
    }

    func hasSeasonHonors(year season: Int, checkingCancellation: () throws -> Void) rethrows -> Bool {
        try checkingCancellation()
        if honorRolls?.contains(where: { $0.year == season }) == true { return true }
        guard history.contains(where: { $0.year == season }) else { return false }
        return try archivedHonorYears(in: [season], checkingCancellation: checkingCancellation).contains(season)
    }

    private func archivedHonorYears(in years: Set<Int>, checkingCancellation: () throws -> Void) rethrows -> Set<Int> {
        guard !years.isEmpty else { return [] }
        var found = Set<Int>()
        var people: Set<Int>?
        func visit(_ player: Int, _ seasons: [PlayerSeason]) {
            var checked = Set<Int>()
            for row in seasons.reversed() where years.contains(row.year) && !found.contains(row.year)
                && checked.insert(row.year).inserted {
                if row.position == nil {
                    // As in the ballot, older rows can take their position from an active or retired athlete.
                    if people == nil {
                        people = Set(currentPersonnel().keys).union((retirees ?? []).map(\.id))
                    }
                    guard people?.contains(player) == true else { continue }
                }
                found.insert(row.year)
            }
        }
        try historyArchive.visit(in: years.count == 1 ? years.first : nil, while: {
            try checkingCancellation()
            return found.count < years.count
        }, visit)
        return found
    }

    internal mutating func fileHonorRolls() {
        var rolls = honorRolls ?? []
        for season in history.map(\.year) where !rolls.contains(where: { $0.year == season }) {
            let ballot = honorBallot(year: season)
            guard !ballot.isEmpty else { continue }
            rolls.append(HonorBallot.vote(year: season, lines: ballot))
        }
        honorRolls = rolls.sorted { $0.year < $1.year }
    }

    /// Season-by-season honor lines for a player card, newest first.
    func positionHonors(for player: Int) -> [String] {
        positionHonors(for: player, checkingCancellation: {})
    }

    internal func positionHonors(for player: Int, checkingCancellation: () throws -> Void) rethrows -> [String] {
        guard player >= 0 else { return [] }
        return try history.map(\.year).sorted(by: >).flatMap { season -> [String] in
            guard let roll = try honorRoll(year: season, checkingCancellation: checkingCancellation) else { return [] }
            return roll.selections(for: player).map { "\(season) · \($0.team.rawValue) · \($0.slot.rawValue)" }
        }
    }
}
