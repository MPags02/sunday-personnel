import Foundation

/// League rules a GM can set when a new career starts (#279). Standard rules build exactly the league a career always had.
/// The cap is in thousands of dollars and stays fixed for the whole career. The offseason roster limit is always 90.
public struct LeagueRules: Codable, Equatable {
    public var salaryCap: Int
    public var activeRoster: Int
    var customGameCount: Int?

    public init(salaryCap: Int = LeagueMarket.standardCap, activeRoster: Int = LeagueMarket.standardActiveRoster,
                regularSeasonGames: Int = Self.standardGameCount) {
        self.salaryCap = salaryCap
        self.activeRoster = activeRoster
        customGameCount = regularSeasonGames == Self.standardGameCount ? nil : regularSeasonGames
    }

    public static let standard = LeagueRules()
    /// Contract prices, rookie pay and the minimum salary are set for a cap near the standard one, so a custom cap stays in this band.
    public static let capRange = 200_000...320_000
    public static let capStep = 5_000
    /// Every club needs its minimum depth at each position (42 players), and generated rosters start at 53.
    public static let activeRosterRange = 46...55
    public static let standardGameCount = 17
    public static let standardSeasonWeeks = 18
    public static let scheduleRange = 4...34

    public var regularSeasonGames: Int {
        get { customGameCount ?? Self.standardGameCount }
        set { customGameCount = newValue == Self.standardGameCount ? nil : newValue }
    }

    public var regularSeasonWeeks: Int { customGameCount ?? Self.standardSeasonWeeks }

    public var isStandard: Bool { self == .standard }

    /// Rules inside the supported bands, with the cap on an even step.
    public var clamped: LeagueRules {
        let cap = min(Self.capRange.upperBound, max(Self.capRange.lowerBound, salaryCap))
        return LeagueRules(salaryCap: (cap + Self.capStep / 2) / Self.capStep * Self.capStep,
                           activeRoster: min(Self.activeRosterRange.upperBound, max(Self.activeRosterRange.lowerBound, activeRoster)),
                           regularSeasonGames: min(Self.scheduleRange.upperBound, max(Self.scheduleRange.lowerBound, regularSeasonGames)))
    }

    /// The differences from a standard league, for the career shelf and options.
    public var summary: String {
        guard !isStandard else { return "Standard league rules" }
        var parts: [String] = []
        if salaryCap != LeagueMarket.standardCap { parts.append("\(capLabel) cap") }
        if activeRoster != LeagueMarket.standardActiveRoster { parts.append("\(activeRoster)-player rosters") }
        if regularSeasonGames != Self.standardGameCount { parts.append("\(regularSeasonGames)-game seasons") }
        return "Custom league: " + parts.joined(separator: " · ")
    }

    public var capLabel: String {
        salaryCap % 1_000 == 0 ? "$\(salaryCap / 1_000) million" : String(format: "$%.1f million", Double(salaryCap) / 1_000)
    }
}

extension Career {
    /// The rules this league was built with, using standard limits for fields older saves omit.
    public var leagueRules: LeagueRules {
        LeagueRules(salaryCap: market?.cap ?? LeagueMarket.standardCap, activeRoster: activeRosterLimit,
                    regularSeasonGames: regularSeasonGames)
    }

    public var isCustomLeague: Bool { !leagueRules.isStandard }

    /// Generated clubs carry 53 players. A custom roster limit trims each club's lowest-rated depth (above the minimum at each
    /// position) or adds young reserves from a separate seeded stream, so the league's shared random stream is untouched.
    static func fitGeneratedRosters(_ clubs: inout [GameClub], to limit: Int, seed: UInt64) {
        guard limit != LeagueMarket.standardActiveRoster else { return }
        var extra = RandomSource(seed: seed ^ 0x2791_7b3c_55e1_0d4f)
        var usedNames = Set(clubs.flatMap { $0.players.map(\.name) })
        let additions: [Position] = [.wr, .cb, .lb, .edge, .og, .dt, .s, .rb, .te, .ot]
        for index in clubs.indices {
            while clubs[index].players.count > limit {
                let counts = Dictionary(grouping: clubs[index].players, by: \.position).mapValues(\.count)
                let removable = clubs[index].players.filter { counts[$0.position, default: 0] > $0.position.minimumRosterDepth }
                guard let cut = removable.min(by: { $0.grade == $1.grade ? $0.id > $1.id : $0.grade < $1.grade }) else { break }
                clubs[index].players.removeAll { $0.id == cut.id }
            }
            var next = (clubs[index].players.map(\.id).max() ?? index * 100) + 1
            var slot = 0
            while clubs[index].players.count < limit {
                let position = additions[slot % additions.count]
                let player = RosterFactory.athlete(id: next, position: position, age: extra.integer(22...25),
                                                   level: Double(extra.integer(48...60)), random: &extra, usedNames: &usedNames)
                let after = clubs[index].players.lastIndex { $0.position == position }.map { $0 + 1 } ?? clubs[index].players.endIndex
                clubs[index].players.insert(player, at: after)
                next += 1
                slot += 1
            }
        }
    }
}
