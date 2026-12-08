import Foundation

/// Regular-season leaderboard contributions. Full play-by-play stays in featured game books.
struct LeagueGameStats: Codable, Equatable {
    let year, week, fixture, away, home, awayPoints, homePoints: Int
    private let awayPlayers, homePlayers: [Int]
    private var counts: Data
    private var statNames: [String]? = nil
    // The weekly review revisits the same games through the rest of this season.
    private var cachedQuarterbackWork: [QuarterbackOpponentWork]? = nil

    private enum CodingKeys: String, CodingKey {
        case year, week, fixture, away, home, awayPoints, homePoints, awayPlayers, homePlayers, counts
    }
    var id: Int { year * 1000 + fixture }

    init?(_ game: GameRecord, year: Int, fixture: Fixture, homeRoster: Set<Int>) {
        self.year = year
        self.week = fixture.week
        self.fixture = fixture.id
        away = game.awayID
        home = game.homeID
        awayPoints = game.awayPoints
        homePoints = game.homePoints
        let played = game.players.filter { $0.value.snaps > 0 }
        awayPlayers = played.keys.filter { !homeRoster.contains($0) }.sorted()
        homePlayers = played.keys.filter(homeRoster.contains).sorted()
        // An empty table still says the game filed its interceptions thrown; older games have no entry.
        var totals: [String: [Int: Int]] = ["interceptionsThrown": [:]]
        for (id, line) in played {
            for stat in LeaderStat.allCases {
                let value = stat.count(line)
                if stat == .sacks && value != value.rounded(.down) {
                    totals["halfSackUnits", default: [:]][id] = Int(value * 2)
                } else if value != 0 { totals[stat.rawValue, default: [:]][id] = Int(value) }
            }
            if let tackles = line.recordedTackles {
                for (key, count) in [("soloStops", tackles.solo), ("primaryStopsWithHelp", tackles.withAssist),
                                     ("tackleAssists", tackles.assists), ("recordedPuntStops", tackles.puntReturnStops),
                                     ("longPuntTackles", tackles.puntTacklesAtTenOrMore ?? 0)] where count > 0 {
                    totals[key, default: [:]][id] = count
                }
            }
            if let losses = line.lossTackles {
                totals["lossTackleChart", default: [:]][id] = 1
                if losses.rushes > 0 { totals["rushLossTackles", default: [:]][id] = losses.rushes }
                if losses.catches > 0 { totals["catchLossTackles", default: [:]][id] = losses.catches }
            }
            if let sets = line.film?.sackProtection?.sets, sets > 0 {
                totals["chartedPassBlocks", default: [:]][id] = sets
            }
            if let snaps = line.linePassSnaps, snaps > 0 {
                totals["linePassSnaps", default: [:]][id] = snaps
            }
            if let loss = line.sackLoss, loss.count > 0 {
                totals["measuredSacksTaken", default: [:]][id] = loss.count
                totals["sackYardsLost", default: [:]][id] = loss.yards
            }
            for (key, value) in [("passAttempts", line.attempts), ("completions", line.completions),
                                 ("carries", line.rushes), ("catches", line.catches), ("targets", line.targets),
                                 ("fgAttempts", line.fieldGoalAttempts), ("punts", line.punting?.punts ?? 0),
                                 ("passTD", line.passTD), ("rushTD", line.rushTD), ("receivingTD", line.receivingTD),
                                 ("interceptionsThrown", line.interceptions)] where value > 0 {
                totals[key, default: [:]][id] = value
            }
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(totals) else { return nil }
        counts = data
    }

    private func read() -> LeagueGameStatStream.Counts? {
        if let statNames {
            return LeagueGameStatStream.decode(counts, statNames: statNames, players: awayPlayers + homePlayers)
        }
        return try? PropertyListDecoder().decode(LeagueGameStatStream.Counts.self, from: counts)
    }

    fileprivate func withStatNames(_ names: [String]) -> Self {
        var game = self
        game.statNames = names
        return game
    }

    fileprivate func filingCounts(_ values: LeagueGameStatStream.Counts, statIndices: [String: Int]) -> Self? {
        let roster = awayPlayers + homePlayers
        var playerIndices: [Int: Int] = [:]
        for (index, player) in roster.enumerated() {
            guard playerIndices.updateValue(index, forKey: player) == nil else { return nil }
        }
        guard let bytes = LeagueGameStatStream.encode(values, statIndices: statIndices, playerIndices: playerIndices) else { return nil }
        var game = self
        game.counts = bytes
        game.statNames = nil
        return game
    }

    fileprivate func legacyCounts(with encoder: PropertyListEncoder) throws -> Self {
        guard statNames != nil else { return self }
        guard let values = read() else { throw CocoaError(.fileReadCorruptFile) }
        var game = self
        game.counts = try encoder.encode(values)
        game.statNames = nil
        return game
    }

    func readCounts() -> [String: [Int: Int]]? { read() }

    fileprivate func readCountsForFiling() -> LeagueGameStatStream.Counts? {
        LeagueGameStatStream.decodeLegacyCounts(counts) ?? read()
    }

    var homePlayerIDs: [Int] { homePlayers }
    var awayPlayerIDs: [Int] { awayPlayers }

    mutating func memoizedQuarterbackWork() -> [QuarterbackOpponentWork] {
        if let cachedQuarterbackWork { return cachedQuarterbackWork }
        let work = quarterbackWork()
        cachedQuarterbackWork = work
        return work
    }

    func quarterbackWork() -> [QuarterbackOpponentWork] {
        guard let counts = read() else { return [] }
        func offense(_ players: [Int], defenders: [Int], club: Int, opponent: Int) -> QuarterbackOpponentWork? {
            let passing = counts["passAttempts"] ?? [:], measured = counts["measuredSacksTaken"] ?? [:]
            let passers = players.filter { passing[$0, default: 0] > 0 || measured[$0, default: 0] > 0 }
            let attempts = passers.reduce(0) { $0 + passing[$1, default: 0] }
            guard attempts > 0 else { return nil }
            func sum(_ stat: String) -> Int { passers.reduce(0) { $0 + (counts[stat]?[$1] ?? 0) } }
            let sacks = defenders.reduce(0.0) { total, player in
                if let halves = counts["halfSackUnits"]?[player] { return total + Double(halves) / 2 }
                return total + Double(counts["sacks"]?[player] ?? 0)
            }
            // Filed sack losses replace the six-yard estimate. Older weeks keep the credited count and estimate.
            let loss = SackLoss(count: sum("measuredSacksTaken"), yards: sum("sackYardsLost"))
            let taken = max(sacks, Double(loss.count))
            let interceptions = defenders.reduce(0) { $0 + (counts["defensiveInterceptions"]?[$1] ?? 0) }
            return QuarterbackOpponentWork(club: club, opponent: opponent,
                plays: Double(attempts + sum("carries")) + taken,
                yards: Double(sum("passing") + sum("rushing") - 40 * interceptions) - loss.evaluationYards(sacks: taken))
        }
        return [offense(homePlayers, defenders: awayPlayers, club: home, opponent: away),
                offense(awayPlayers, defenders: homePlayers, club: away, opponent: home)].compactMap { $0 }
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.id == rhs.id && lhs.week == rhs.week && lhs.home == rhs.home && lhs.away == rhs.away
            && lhs.homePoints == rhs.homePoints && lhs.awayPoints == rhs.awayPoints
            && lhs.homePlayers == rhs.homePlayers && lhs.awayPlayers == rhs.awayPlayers
            && ((lhs.counts == rhs.counts && lhs.statNames == rhs.statNames) || lhs.read() == rhs.read())
    }

    func contribution(for player: Int, stat: LeaderStat?, position: Position?) -> LeaderGameLine? {
        let club: Int
        if homePlayers.contains(player) { club = home }
        else if awayPlayers.contains(player) { club = away }
        else { return nil }
        guard let totals = read() else { return nil }
        let sets = totals["chartedPassBlocks"]?[player]
        guard stat != .sacksAllowed || sets != nil else { return nil }
        guard stat != .tacklesForLoss || totals["lossTackleChart"]?[player] != nil else { return nil }
        func recorded(_ stat: LeaderStat) -> Double? {
            if stat == .sacks, let units = totals["halfSackUnits"]?[player] { return Double(units) / 2 }
            return totals[stat.rawValue]?[player].map(Double.init)
        }
        var game = LeaderGameLine(year: year, week: week, fixture: fixture, home: home, away: away, homePoints: homePoints,
                                  awayPoints: awayPoints, club: club, value: stat.flatMap(recorded) ?? 0, passBlocks: sets)
        game.linePassSnaps = totals["linePassSnaps"]?[player]
        func count(_ key: String) -> Int { totals[key]?[player] ?? 0 }
        var figures: [GameLogFigure: Double] = [
            .completions: Double(count("completions")), .attempts: Double(count("passAttempts")),
            .passYards: Double(count("passing")), .passTouchdowns: Double(count("passTD")),
            .rushes: Double(count("carries")), .rushYards: Double(count("rushing")), .rushTouchdowns: Double(count("rushTD")),
            .targets: Double(count("targets")), .receptions: Double(count("catches")),
            .receivingYards: Double(count("receiving")), .receivingTouchdowns: Double(count("receivingTD")),
            .tackles: Double(count("soloStops") + count("primaryStopsWithHelp") + count("tackleAssists")),
            .sacks: recorded(.sacks) ?? 0, .pressures: recorded(.pressures) ?? 0,
            .defensiveInterceptions: recorded(.defensiveInterceptions) ?? 0, .passesDefended: recorded(.passesDefended) ?? 0,
            .fieldGoals: Double(count("fieldGoals")), .fieldGoalAttempts: Double(count("fgAttempts")),
            .punts: Double(count("punts")), .puntsInsideTwenty: Double(count("puntsInside20")),
            .kickReturnYards: recorded(.kickReturnYards) ?? 0, .puntReturnYards: recorded(.puntReturnYards) ?? 0]
        // These were not filed for every game, so a missing entry stays unknown instead of reading as zero.
        if totals["interceptionsThrown"] != nil { figures[.interceptions] = Double(count("interceptionsThrown")) }
        if totals["lossTackleChart"]?[player] != nil { figures[.tacklesForLoss] = recorded(.tacklesForLoss) ?? 0 }
        if sets != nil { figures[.sacksAllowed] = recorded(.sacksAllowed) ?? 0 }
        if let snaps = game.linePassSnaps { figures[.passBlockSnaps] = Double(snaps) }
        game.figures = figures
        if count("passAttempts") > 0 { game.facts.append(("Passing", "\(count("completions"))/\(count("passAttempts")) for \(count("passing")) yd")) }
        if count("carries") > 0 { game.facts.append(("Rushing", "\(count("carries")) \(count("carries") == 1 ? "carry" : "carries") for \(count("rushing")) yd")) }
        if count("targets") > 0 { game.facts.append(("Receiving", "\(count("catches"))/\(count("targets")) for \(count("receiving")) yd")) }
        if count("fgAttempts") > 0 { game.facts.append(("Field goals", "\(count("fieldGoals"))/\(count("fgAttempts")) FG")) }
        if count("punts") > 0 { game.facts.append(("Punting", "\(count("punts")) \(count("punts") == 1 ? "punt" : "punts") · \(count("puntsInside20")) inside the 20")) }
        let tackles = TackleLine(solo: count("soloStops"), withAssist: count("primaryStopsWithHelp"),
                                 assists: count("tackleAssists"), puntReturnStops: count("recordedPuntStops"),
                                 puntTacklesAtTenOrMore: totals["longPuntTackles"]?[player])
        game.facts += tackles.statFacts
        let lossCount = count(LeaderStat.tacklesForLoss.rawValue)
        if lossCount > 0 {
            let runs = count("rushLossTackles"), catches = count("catchLossTackles")
            let losses = LossTackles(rushes: runs, catches: catches, sacks: lossCount - runs - catches)
            if let detail = losses.summary { game.facts.append(("Tackles for loss", detail)) }
        }
        if stat == nil, let position {
            game.boxHeadline = tackles.gameLogHeadline(at: position, sacks: recorded(.sacks) ?? 0,
                interceptions: count(LeaderStat.defensiveInterceptions.rawValue), passesDefended: count(LeaderStat.passesDefended.rawValue),
                takeaways: count(LeaderStat.takeaways.rawValue))
        }
        if stat == nil, let sets {
            let sacks = count(LeaderStat.sacksAllowed.rawValue)
            game.facts.append(("Pass protection", LeaderGameLine.protectionLine(sacks: sacks, sets: sets, snaps: game.linePassSnaps)))
        } else if stat == nil, let snaps = game.linePassSnaps {
            game.facts.append(("Pass protection", LeaderGameLine.passSnapLabel(snaps)))
        }
        for other in LeaderStat.allCases where other != stat && ![.passing, .rushing, .receiving, .fieldGoals, .puntsInside20].contains(other) {
            if other == .sacksAllowed && stat == nil && sets != nil { continue }
            if let recorded = recorded(other) { game.facts.append((other.label, recorded.formatted())) }
        }
        if let position {
            let first: String
            switch position {
            case .ot, .og, .c: first = "Pass protection"
            case .qb: first = "Passing"
            case .rb: first = "Rushing"
            case .wr, .te: first = "Receiving"
            case .dt, .edge: first = LeaderStat.sacks.label
            case .cb, .s, .lb: first = game.boxHeadline == nil ? LeaderStat.passesDefended.label : "Recorded tackles"
            case .k: first = "Field goals"
            case .p: first = "Punting"
            }
            if let index = game.facts.firstIndex(where: { $0.label == first }) {
                let preferred = game.facts.remove(at: index)
                game.facts.insert(preferred, at: 0)
            }
        }
        return game
    }
}

/// A completed season opens only when a GM inspects individual game lines from that year.
struct ArchivedLeagueGames: Codable, Equatable {
    let count: Int
    private let page: CareerArchivePage
    private let indexedChecksum: UInt64?

    private struct IndexedPage: Codable {
        let statNames: [String]
        let games: [LeagueGameStats]
    }

    private enum CodingKeys: String, CodingKey { case count, data, indexedChecksum }

    var hasIndexedCounts: Bool { indexedChecksum != nil }

    init?(_ games: [LeagueGameStats]) {
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(games.map({ try $0.legacyCounts(with: encoder) })) else { return nil }
        self.init(data, count: games.count, indexedChecksum: nil)
    }

    private init(_ data: Data, count: Int, indexedChecksum: UInt64?) {
        page = CareerArchivePage.storing(data)
        self.count = count
        self.indexedChecksum = indexedChecksum
    }

    init(from decoder: Decoder) throws {
        let fields = try decoder.container(keyedBy: CodingKeys.self)
        let count = try fields.decode(Int.self, forKey: .count)
        let data = try fields.decode(Data.self, forKey: .data)
        let checksum = try fields.decodeIfPresent(UInt64.self, forKey: .indexedChecksum)
        if let checksum {
            guard count > 0, data.starts(with: Data("bplist00".utf8)),
                  Self.signature(data, count: count) == checksum else { throw CocoaError(.fileReadCorruptFile) }
        }
        self.init(data, count: count, indexedChecksum: checksum)
    }

    func encode(to encoder: Encoder) throws {
        var fields = encoder.container(keyedBy: CodingKeys.self)
        try fields.encode(count, forKey: .count)
        try fields.encode(page.read(), forKey: .data)
        try fields.encodeIfPresent(indexedChecksum, forKey: .indexedChecksum)
    }

    /// Keep a legacy page if any game cannot be represented or the indexed page would be larger.
    func filingCounts() -> Self {
        guard !hasIndexedCounts, count > 0, let games = read(), games.count == count else { return self }
        let values = games.compactMap { $0.readCountsForFiling() }
        guard values.count == count else { return self }
        let names = Set(values.flatMap { $0.keys }).sorted()
        let statIndices = Dictionary(uniqueKeysWithValues: names.enumerated().map { ($1, $0) })
        var indexed: [LeagueGameStats] = []
        indexed.reserveCapacity(count)
        for (game, counts) in zip(games, values) {
            guard let filed = game.filingCounts(counts, statIndices: statIndices) else { return self }
            indexed.append(filed)
        }
        let encoder = PropertyListEncoder()
        encoder.outputFormat = .binary
        guard let data = try? encoder.encode(IndexedPage(statNames: names, games: indexed)),
              data.count < (page.expandedSize ?? page.bytes.count) else { return self }
        return Self(data, count: count, indexedChecksum: Self.signature(data, count: count))
    }

    static func filingCounts(in seasons: [Int: Self], matching previous: [Int: Self],
                             limit: Int, readFiled: () -> [Int: Self]) -> [Int: Self] {
        let reusable = Set(seasons.compactMap { year, season -> Int? in
            guard !season.hasIndexedCounts, let old = previous[year],
                  season.count == old.count, season.indexedChecksum == old.indexedChecksum,
                  season.page == old.page else { return nil }
            return year
        })
        let filed = reusable.isEmpty ? [:] : readFiled()
        var result = seasons
        for year in reusable {
            if let page = filed[year], page.hasIndexedCounts { result[year] = page }
        }
        let pending = result.keys.filter { result[$0]?.hasIndexedCounts == false }.sorted(by: >)
        for year in pending.prefix(limit) {
            result[year] = result[year]?.filingCounts()
        }
        return result
    }

    func read() -> [LeagueGameStats]? {
        let decoder = PropertyListDecoder()
        guard let data = try? page.read() else { return nil }
        guard hasIndexedCounts else { return try? decoder.decode([LeagueGameStats].self, from: data) }
        guard let indexed = try? decoder.decode(IndexedPage.self, from: data), indexed.games.count == count,
              indexed.statNames == Set(indexed.statNames).sorted() else { return nil }
        return indexed.games.map { $0.withStatNames(indexed.statNames) }
    }

    private static func signature(_ data: Data, count: Int) -> UInt64 {
        (CareerArchivePage.checksum(of: data) ^ UInt64(count)) &* 1_099_511_628_211
    }

    static func == (lhs: Self, rhs: Self) -> Bool {
        lhs.count == rhs.count && ((lhs.indexedChecksum == rhs.indexedChecksum && lhs.page == rhs.page) || lhs.read() == rhs.read())
    }
}

public struct LeaderGameLine: Identifiable {
    public var id: Int { year * 1000 + fixture }
    public let year, week, fixture, home, away, homePoints, awayPoints, club: Int
    public let value: Double
    public let passBlocks: Int?
    fileprivate var linePassSnaps: Int?
    fileprivate var facts: [(label: String, value: String)] = []
    fileprivate var boxHeadline: String?
    /// The game's numbers by column. A figure the game never filed is absent, not zero.
    public internal(set) var figures: [GameLogFigure: Double] = [:]

    public func gameFacts(for stat: LeaderStat?) -> [(label: String, value: String)] {
        guard let stat else { return facts.isEmpty ? [("Appearance", boxHeadline ?? "Played")] : facts }
        let included: [LeaderStat: String] = [.passing: "Passing", .rushing: "Rushing", .receiving: "Receiving",
                                             .fieldGoals: "Field goals", .puntsInside20: "Punting", .tacklesForLoss: "Tackles for loss"]
        if let label = included[stat], facts.contains(where: { $0.label == label }) { return facts }
        return [(stat.label, valueLabel(for: stat))] + facts
    }

    public func resultLabel(in game: Career) -> String {
        game.gameResult(for: club, home: home, away: away, homePoints: homePoints, awayPoints: awayPoints)
    }

    public func valueLabel(for stat: LeaderStat?) -> String {
        guard let stat else {
            if let boxHeadline { return boxHeadline }
            guard let first = facts.first else { return "Played" }
            return LeaderStat.allCases.contains(where: { $0.label == first.label })
                ? "\(first.label) · \(first.value)" : first.value
        }
        if stat == .sacksAllowed, let sets = passBlocks {
            return Self.protectionLine(sacks: Int(value), sets: sets, snaps: linePassSnaps)
        }
        return value.formatted()
    }

    fileprivate static func protectionLine(sacks: Int, sets: Int, snaps: Int?) -> String {
        let workload = snaps.map(passSnapLabel) ?? "\(sets) charted pass \(sets == 1 ? "block" : "blocks")"
        return "\(sacks) \(sacks == 1 ? "sack" : "sacks") allowed · \(workload)"
    }

    fileprivate static func passSnapLabel(_ count: Int) -> String {
        "\(count) pass-blocking \(count == 1 ? "snap" : "snaps")"
    }
}

public extension Career {
    internal mutating func archiveLeagueGames() {
        guard let records = leagueGameStats else { return }
        var remaining: [LeagueGameStats] = []
        for (year, games) in Dictionary(grouping: records, by: \.year) {
            if let archive = ArchivedLeagueGames(games) {
                if leagueGameSeasons == nil { leagueGameSeasons = [:] }
                leagueGameSeasons?[year] = archive
            } else { remaining += games }
        }
        leagueGameStats = remaining.isEmpty ? nil : remaining
    }

    func leaderGameCoverage(for player: LeagueLeader, season: Int?, games: [LeaderGameLine]) -> String? {
        let years = season.map { Set([$0]) } ?? Set(player.contributions.map(\.year) + games.map(\.year))
        return gameLogCoverage(years: years, games: games)
    }

    func playerGameLogHeading(for id: Int, season playedYear: Int) -> String {
        let period = "\(playedYear) regular season"
        let line: PlayerLine?
        if playedYear == year, let current = statistics[id] {
            line = current
        } else if let archived = priorSeasons(id).last(where: { $0.year == playedYear }) {
            line = archived.line
        } else {
            let lastYear = market?.phase.preparesNextSeason == true ? year : year - 1
            line = lastYear == playedYear ? market?.lastSeason[id] : nil
        }
        if let line, line.snaps == 0 { return period + " · 0 snaps" }
        guard let breakdown = line?.recordedTackles?.defensiveBreakdown else { return period }
        return period + " · Recorded tackles · " + breakdown
    }

    /// Visit the active game lines, then decode one archived season at a time.
    internal func forEachGameLogPage(in years: Set<Int>? = nil, _ visit: ([LeagueGameStats]) -> Void) {
        forEachGameLogPage(in: years, checkingCancellation: {}, visit)
    }

    internal func forEachGameLogPage(in years: Set<Int>? = nil, checkingCancellation: () throws -> Void,
                                     _ visit: ([LeagueGameStats]) throws -> Void) rethrows {
        if let current = leagueGameStats {
            try checkingCancellation()
            try visit(years.map { filter in current.filter { filter.contains($0.year) } } ?? current)
        }
        for (year, archive) in leagueGameSeasons ?? [:] where years?.contains(year) != false {
            try checkingCancellation()
            if let games = archive.read() { try visit(games) }
        }
    }

    func gameLogCoverage(years: Set<Int>, games: [LeaderGameLine]) -> String? {
        guard !games.isEmpty else { return "No individual games on file." }
        let counts = Dictionary((leagueGameStats ?? []).filter { years.contains($0.year) }.map { ($0.year, 1) },
                                uniquingKeysWith: +)
        let partial = years.contains { season in
            let expected = season == year ? schedule.filter { (1...18).contains($0.week) && $0.played }.count : 272
            return (counts[season] ?? 0) + (leagueGameSeasons?[season]?.count ?? 0) < expected
        }
        return partial ? "\(games.count) \(games.count == 1 ? "game" : "games") on file · Earlier weeks cover featured games only." : nil
    }

    func leaderGames(for player: Int, season: Int?, stat: LeaderStat) -> [LeaderGameLine] {
        leaderGames(for: player, season: season, stat: stat, checkingCancellation: {})
    }

    func leaderGames(for player: Int, season: Int?, stat: LeaderStat,
                     checkingCancellation: () throws -> Void) rethrows -> [LeaderGameLine] {
        try gameLog(for: player, season: season, stat: stat, position: nil, checkingCancellation: checkingCancellation)
    }

    func appearances(for player: Athlete, season: Int) -> [LeaderGameLine] {
        appearances(for: player, season: season, checkingCancellation: {})
    }

    func appearances(for player: Athlete, season: Int,
                     checkingCancellation: () throws -> Void) rethrows -> [LeaderGameLine] {
        try gameLog(for: player.id, season: season, stat: nil, position: player.position,
                    checkingCancellation: checkingCancellation)
    }

    private func gameLog(for player: Int, season: Int?, stat: LeaderStat?, position: Position?,
                         checkingCancellation: () throws -> Void) rethrows -> [LeaderGameLine] {
        try checkingCancellation()
        let years: Set<Int>?
        if let season { years = [season] }
        else if let played = filedSeasons(for: player) { years = Set(played.map(\.year) + [year]) }
        else if statistics[player] != nil { years = [year] }
        else { years = nil }
        var recorded = Set<Int>()
        var rows: [Int: LeaderGameLine] = [:]
        try forEachGameLogPage(in: years, checkingCancellation: checkingCancellation) { records in
            for record in records {
                try checkingCancellation()
                let id = record.id
                recorded.insert(id)
                if rows[id] == nil { rows[id] = record.contribution(for: player, stat: stat, position: position) }
            }
        }
        // The full game book has the position-specific box line, including special-teams-only appearances.
        for entry in filmArchive ?? [] where years?.contains(entry.year) != false
            && (1...18).contains(entry.week) && (!recorded.contains(entry.id) || (position != nil && rows[entry.id] != nil)) {
            try checkingCancellation()
            guard let book = entry.gameBook?.read() else { continue }
            let visitor = book.away.first { $0.id == player }
            guard let saved = visitor ?? book.home.first(where: { $0.id == player }), saved.line.snaps > 0 else { continue }
            let line = saved.line
            let sets = line.film?.sackProtection?.sets
            let value = stat?.count(line) ?? 0
            if let stat, value == 0 {
                switch stat {
                case .sacksAllowed where (sets ?? 0) == 0,
                     .tacklesForLoss where line.lossTackles == nil,
                     .passesDefended where line.passesDefended == nil,
                     .defensiveInterceptions where line.coverageCharted != true && line.interceptionsMade == nil,
                     .puntsInside20 where line.punting == nil,
                     .kickReturnYards where line.returnBreakdown == nil && (line.returns ?? 0) > 0,
                     .puntReturnYards where line.returnBreakdown == nil && (line.returns ?? 0) > 0: continue
                default: break
                }
            }
            var appearance = LeaderGameLine(year: entry.year, week: entry.week, fixture: entry.fixture, home: entry.home,
                                        away: entry.away, homePoints: entry.homePoints, awayPoints: entry.awayPoints,
                                        club: visitor == nil ? entry.home : entry.away, value: value, passBlocks: sets)
            appearance.linePassSnaps = line.linePassSnaps
            appearance.figures = line.gameLogFigures
            if let position {
                let role = saved.position ?? position
                if [.ot, .og, .c].contains(role), let snaps = line.linePassSnaps, let sets, let sacks = line.sacksAllowed {
                    appearance.boxHeadline = LeaderGameLine.protectionLine(sacks: sacks, sets: sets, snaps: snaps)
                } else {
                    let tackles = line.recordedTackles?.gameLogHeadline(at: role, sacks: line.defensiveSacks,
                        interceptions: line.interceptionsMade ?? 0, passesDefended: line.passesDefended ?? line.passBreakups ?? 0,
                        takeaways: line.takeaways)
                    appearance.boxHeadline = tackles ?? line.headline(at: role)
                }
            }
            rows[entry.id] = appearance
        }
        try checkingCancellation()
        return rows.values.sorted { ($0.year, $0.week, $0.fixture) > ($1.year, $1.week, $1.fixture) }
    }
}


private extension TackleLine {
    /// A positive defensive stop belongs in the player’s game log even when he
    /// had no interception, deflection or sack. The drill-down retains each fact.
    func gameLogHeadline(at position: Position, sacks: Double, interceptions: Int, passesDefended: Int, takeaways: Int) -> String? {
        let total = solo + withAssist + assists
        guard [.lb, .s, .cb].contains(position), total > 0, sacks == 0, interceptions == 0,
              passesDefended == 0, takeaways == 0 else { return nil }
        var parts = ["\(total) recorded \(total == 1 ? "tackle" : "tackles")"]
        if withAssist > 0 { parts.append("\(withAssist) with help") }
        if assists > 0 { parts.append("\(assists) \(assists == 1 ? "assist" : "assists")") }
        return parts.joined(separator: " · ")
    }
}

extension PlayerLine {
    /// A full box line as game log columns.
    var gameLogFigures: [GameLogFigure: Double] {
        var figures: [GameLogFigure: Double] = [
            .completions: Double(completions), .attempts: Double(attempts), .passYards: Double(passYards),
            .passTouchdowns: Double(passTD), .interceptions: Double(interceptions),
            .rushes: Double(rushes), .rushYards: Double(rushYards), .rushTouchdowns: Double(rushTD),
            .targets: Double(targets), .receptions: Double(catches), .receivingYards: Double(receivingYards),
            .receivingTouchdowns: Double(receivingTD),
            .tackles: Double(tackleCount), .sacks: defensiveSacks, .pressures: Double(pressures),
            .defensiveInterceptions: Double(interceptionsMade ?? 0), .passesDefended: LeaderStat.passesDefended.count(self),
            .fieldGoals: Double(fieldGoals), .fieldGoalAttempts: Double(fieldGoalAttempts),
            .punts: Double(punting?.punts ?? 0), .puntsInsideTwenty: LeaderStat.puntsInside20.count(self),
            .kickReturnYards: LeaderStat.kickReturnYards.count(self), .puntReturnYards: LeaderStat.puntReturnYards.count(self)]
        if let losses = lossTackles { figures[.tacklesForLoss] = Double(losses.total) }
        if film?.sackProtection?.sets != nil, let allowed = sacksAllowed { figures[.sacksAllowed] = Double(allowed) }
        if let snaps = linePassSnaps { figures[.passBlockSnaps] = Double(snaps) }
        return figures
    }
}
