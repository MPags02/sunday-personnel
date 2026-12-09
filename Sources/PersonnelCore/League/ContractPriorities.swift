import Foundation

/// How much one contract priority matters to a player, as the GM sees it (#272).
public enum PriorityLevel: Int, Comparable, CaseIterable {
    case low, moderate, high, veryHigh

    public var label: String {
        switch self {
        case .low: return "Low"
        case .moderate: return "Moderate"
        case .high: return "High"
        case .veryHigh: return "Very high"
        }
    }

    init(_ weight: Double) {
        switch weight {
        case ..<0.30: self = .low
        case ..<0.55: self = .moderate
        case ..<0.80: self = .high
        default: self = .veryHigh
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A player's visible contract priorities (#272). They are attributes, not hidden traits: every weight
/// here is the one his agent uses when he weighs offers, so the card explains the choice he makes.
/// Money is how hard he chases pay and his next contract, Security how much he wants guaranteed money,
/// Winning how much a contender's results draw him, Role how much his playing time matters, and Loyalty
/// how much he wants to stay with the club he plays for.
public struct ContractPriorities: Equatable {
    /// Each weight runs from 0 to 1.
    public let money, security, winning, role, loyalty: Double

    public var levels: [(name: String, level: PriorityLevel)] {
        [("Money", PriorityLevel(money)), ("Security", PriorityLevel(security)), ("Winning", PriorityLevel(winning)),
         ("Role", PriorityLevel(role)), ("Loyalty", PriorityLevel(loyalty))]
    }

    /// One line for a player card, such as "Money High · Security Low · ...".
    public var summary: String {
        levels.map { "\($0.name) \($0.level.label)" }.joined(separator: " · ")
    }

    /// The priority that matters most to him. Ties go to the earlier name.
    public var leading: String {
        levels.max { $0.level < $1.level }?.name ?? "Money"
    }
}

/// The two priorities that depend on the player's career so far. Built from a stream seeded only by the
/// player's id, so they never draw from a shared random stream.
enum ContractTemperament {
    private static let salt: UInt64 = 0x6a09_e667_f3bc_c908

    static func base(of player: Int) -> (winning: Double, loyalty: Double) {
        var random = RandomSource(seed: salt ^ (UInt64(bitPattern: Int64(player)) &* 0x51_7cc1_b727_220a))
        return (0.10 + 0.60 * random.unit(), 0.10 + 0.60 * random.unit())
    }

    /// A veteran without a title cares more about winning each year past 27. A champion cares a little less.
    static func winning(base: Double, age: Int, titles: Int) -> Double {
        let drift = titles > 0 ? -0.08 : Double(min(8, max(0, age - 27))) * 0.035
        return min(1, max(0, base + drift))
    }

    /// Each straight season with his club deepens his loyalty to it, up to five.
    static func loyalty(base: Double, seasonsWithClub: Int) -> Double {
        min(1, base + Double(min(5, max(0, seasonsWithClub))) * 0.06)
    }
}

/// What the agent weighs about one club beyond the money (#272). Never saved.
struct ContractSituation: Equatable {
    /// The player's winning priority, 0 to 1.
    let winning: Double
    /// The player's loyalty to this club after any resentment over pay, 0 to 1. Zero at any other club.
    let loyalty: Double
    /// The club's recent results, 0 (worst) to 1 (best). Average is 0.5.
    let standing: Double
    /// How heavily the soft factors count against pay. A money-first player discounts them.
    let weight: Double
    /// How he feels about this club right now (#417). Nil at any club but his own.
    var morale: PlayerMorale? = nil

    static let winningShare = 0.10
    static let loyaltyShare = 0.08

    func winningValue(estimate: Int) -> Double {
        Double(estimate) * Self.winningShare * winning * (standing - 0.5) * 2 * weight
    }

    func loyaltyValue(estimate: Int) -> Double {
        Double(estimate) * Self.loyaltyShare * loyalty * weight
    }

    /// A happy player leans toward staying with his club and an unhappy one away from it (#417).
    func moraleValue(estimate: Int) -> Double {
        Double(estimate) * Career.moraleShare * (morale?.score ?? 0) * weight
    }
}

/// How likely a player is to re-sign with his club, with the reasons behind it (#272).
public enum ResignOutlook: String, CaseIterable {
    case likely = "Likely to re-sign", open = "Open to re-signing", unlikely = "Unlikely to re-sign"
}

public struct ResignRead: Equatable {
    public let outlook: ResignOutlook
    /// The main reasons, strongest first.
    public let reasons: [String]
    /// What his agent says would change it.
    public let agentNote: String
    /// The net pull of staying, as a share of his market value. Positive favors his club.
    let lean: Double
}

public extension Career {
    /// The player's visible contract priorities. Loyalty is to the club he plays for now.
    func contractPriorities(of player: Athlete) -> ContractPriorities {
        let preferences = PlayerPreferences(player)
        let base = ContractTemperament.base(of: player.id)
        let club = playerAffiliation(player.id).club
        return ContractPriorities(
            money: preferences.ambition,
            security: min(1, max(0, (preferences.security - 0.15) / 0.85)),
            winning: ContractTemperament.winning(base: base.winning, age: player.age, titles: titlesWon(by: player.id)),
            role: min(1, max(0, (preferences.opportunity - 0.3) / 0.7)),
            loyalty: ContractTemperament.loyalty(base: base.loyalty, seasonsWithClub: club.map { straightSeasons(of: player.id, with: $0) } ?? 0))
    }

    /// The GM's read of whether one of his own players will re-sign: an expiring player in retention, a player
    /// in the last year of his deal, or a player holding out. Nil for anyone else.
    func resignRead(of player: Athlete, club: Int) -> ResignRead? {
        guard club == userClub, let m = market, clubs.indices.contains(club),
              clubs[club].players.contains(where: { $0.id == player.id }) else { return nil }
        let expiring = m.phase == .retention && m.rights[player.id] == club
        guard expiring || m.canExtend(player.id) || isHoldingOut(player.id) else { return nil }
        let value = agentEvaluation(of: player, for: club, extensionMarket: m)
        return Self.resignRead(player: player, value: value, currentPay: m.contracts[player.id]?.originalAnnual)
    }

    internal static func resignRead(player: Athlete, value: Valuation, currentPay: Int?) -> ResignRead {
        let estimate = max(750, value.estimate)
        let preferences = PlayerPreferences(player)
        let situation = value.situation
        let winning = (situation?.winningValue(estimate: estimate) ?? 0) / Double(estimate)
        let loyalty = (situation?.loyaltyValue(estimate: estimate) ?? 0) / Double(estimate)
        // A typical job elsewhere is a contested one. More work here than that pulls him to stay.
        let role = (value.expectedRole - 0.65) * 0.12 * preferences.opportunity
        let underpaid = currentPay.map { max(0, Double(estimate - $0) / Double(estimate)) } ?? 0
        let pay = -underpaid * 0.06
        let morale = (situation?.moraleValue(estimate: estimate) ?? 0) / Double(estimate)
        let lean = winning + loyalty + role + pay + morale

        var factors: [(weight: Double, text: String, change: String)] = []
        factors.append((winning, winning >= 0 ? "Club results: he likes the club's chances to win"
                                              : "Club results: he wants to play for a contender",
                        "only a strong offer will offset the club's results"))
        factors.append((role, role >= 0 ? "Playing time: a starting job here" : "Playing time: he wants a bigger role",
                        "a clear starting job would change his mind"))
        if underpaid >= 0.15 {
            factors.append((pay, "Pay: underpaid for his production", "a raise in line with his production would change his mind"))
        }
        if loyalty > 0.005 {
            factors.append((loyalty, "Loyalty: he wants to stay with the club", "a fair offer keeps him"))
        }
        if let feeling = situation?.morale, abs(morale) >= 0.004 {
            let why = feeling.reasons.first.map { " (\($0))" } ?? ""
            factors.append((morale, "Morale: \(feeling.level.label.lowercased()) here" + why,
                            feeling.role < -0.15 ? "a clear starting job would change his mind"
                                : feeling.pay < -0.2 ? "a raise in line with his production would change his mind"
                                : "a winning season would change his mind"))
        }
        let ranked = factors.filter { abs($0.weight) >= 0.004 }.sorted { abs($0.weight) > abs($1.weight) }
        let outlook: ResignOutlook = lean >= 0.035 ? .likely : lean <= -0.015 ? .unlikely : .open
        let note: String
        if outlook == .likely {
            note = "His agent says he would take a fair offer to stay."
        } else if let worst = factors.filter({ $0.weight < 0 }).min(by: { $0.weight < $1.weight }) {
            note = "His agent says \(worst.change)."
        } else {
            note = "His agent says a fair market offer keeps the door open."
        }
        return ResignRead(outlook: outlook, reasons: ranked.prefix(3).map(\.text), agentNote: note, lean: lean)
    }

    /// What the agent weighs about this club beyond the money. A player's loyalty counts only at his own club, and
    /// it fades when his pay has fallen well behind what his play is worth.
    internal func contractSituation(of player: Athlete, club: Int, estimate: Int, expectedRole: Double = 0.8,
                                    preparedTitles: Int? = nil) -> ContractSituation {
        let preferences = PlayerPreferences(player)
        let base = ContractTemperament.base(of: player.id)
        let titles = preparedTitles ?? titlesWon(by: player.id)
        let winning = ContractTemperament.winning(base: base.winning, age: player.age, titles: titles)
        var loyalty = 0.0
        if clubs.indices.contains(club), clubs[club].players.contains(where: { $0.id == player.id }) {
            loyalty = ContractTemperament.loyalty(base: base.loyalty, seasonsWithClub: straightSeasons(of: player.id, with: club))
            if let pay = market?.contracts[player.id]?.originalAnnual, estimate > 0 {
                let underpaid = max(0, Double(estimate - pay) / Double(estimate))
                loyalty *= max(0, 1 - underpaid * 1.5)
            }
        }
        return ContractSituation(winning: winning, loyalty: loyalty, standing: clubStanding(club),
                                 weight: 1.15 - 0.5 * preferences.ambition,
                                 morale: playerMorale(of: player, club: club, estimate: estimate, expectedRole: expectedRole))
    }

    /// The club's results last season as a player sees them, pulled toward average. A champion stands a little higher.
    internal func clubStanding(_ club: Int) -> Double {
        guard let last = history.last, let row = last.standings.first(where: { $0.id == club }) else { return 0.5 }
        let title = last.champion == club ? 0.05 : 0
        return min(1, max(0, 0.5 + (row.percentage - 0.5) * 0.8 + title))
    }

    internal var championsBySeason: [Int: Int] {
        Dictionary(history.map { ($0.year, $0.champion) }, uniquingKeysWith: { first, _ in first })
    }

    /// Titles the player has won with any club.
    internal func titlesWon(by player: Int) -> Int {
        guard let seasons = filedSeasons(for: player), !seasons.isEmpty else { return 0 }
        return Self.titlesWon(in: seasons, champions: championsBySeason)
    }

    internal static func titlesWon(in seasons: [PlayerSeason], champions: [Int: Int]) -> Int {
        seasons.lazy.filter { champions[$0.year] == $0.club }.count
    }

    /// Straight filed seasons, most recent first, that the player spent with this club.
    internal func straightSeasons(of player: Int, with club: Int) -> Int {
        guard let seasons = filedSeasons(for: player) else { return 0 }
        var count = 0
        for season in seasons.reversed() {
            guard season.club == club else { break }
            count += 1
        }
        return count
    }
}

extension Career {
    /// How often a rival opens retention talks with a player it wants to keep. A player who leans toward staying
    /// makes talks likelier; one who leans away makes them rarer (#272).
    func rivalRetentionChance(for player: Athlete, club: Int, market: LeagueMarket) -> Double {
        let value = agentEvaluation(of: player, for: club, extensionMarket: market)
        let read = Self.resignRead(player: player, value: value, currentPay: market.contracts[player.id]?.originalAnnual)
        return min(0.75, max(0.40, 0.57 + 2.5 * (read.lean - Self.typicalResignLean)))
    }

    /// The lean of a typical expiring starter, so the league's overall retention rate stays where it was. Morale
    /// (#417) moved the typical expiring player's lean down by about 0.0045.
    static let typicalResignLean = 0.0145
}
