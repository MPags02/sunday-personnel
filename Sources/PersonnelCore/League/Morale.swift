import Foundation

/// How a player feels about his club right now, as the GM sees it (#417).
public enum MoraleLevel: Int, Comparable, CaseIterable {
    case unhappy, uneasy, content, happy

    public var label: String {
        switch self {
        case .unhappy: return "Unhappy"
        case .uneasy: return "Uneasy"
        case .content: return "Content"
        case .happy: return "Happy"
        }
    }

    init(_ score: Double) {
        switch score {
        case ..<(-0.35): self = .unhappy
        case ..<(-0.10): self = .uneasy
        case ..<0.20: self = .content
        default: self = .happy
        }
    }

    public static func < (lhs: Self, rhs: Self) -> Bool { lhs.rawValue < rhs.rawValue }
}

/// A player's morale and what drives it (#417). It is never hidden and never saved: every input is on the GM's
/// screens (his place on the depth chart, the club's record, his contract and his agent's public value), and each
/// one counts as much as the matching contract priority says. A camp holdout the club left unanswered counts too,
/// and his player card says so (#563). Morale moves his re-sign lean and his willingness to
/// hold out. It never changes how he plays.
public struct PlayerMorale: Equatable {
    /// Playing time against the role his agent says he has earned here, -1 to 0.5.
    public let role: Double
    /// The club's results this season, blended with last season early on, -1 to 1.
    public let winning: Double
    /// His pay against his agent's public value, -1 to 0.2. A player in his first three seasons minds it less.
    public let pay: Double
    /// A camp holdout his club left unanswered (#563), 0 down to -0.36. It counts in full for every player.
    public let holdout: Double
    /// Each driver times how much its priority matters to him, -1 to 1.
    public let score: Double

    public var level: MoraleLevel { MoraleLevel(score) }

    /// The parts of his morale that do not come from his pay. A holdout is already about pay.
    var beyondPay: Double { min(1, max(-1, score - payPart)) }
    /// How much his pay moves the score.
    let payPart: Double

    /// The drivers that matter, strongest first, as short reasons for a player card.
    public var reasons: [String] {
        var parts: [(weight: Double, text: String)] = []
        if holdout < 0 { parts.append((holdout * 3, "upset his holdout went unanswered")) }
        if role <= -0.15 { parts.append((role, "wants a bigger role")) }
        else if role >= 0.05 { parts.append((role * 0.5, "likes his role")) }
        if winning <= -0.2 { parts.append((winning, "frustrated by losing")) }
        else if winning >= 0.2 { parts.append((winning, "enjoying the winning")) }
        if pay <= -0.2 { parts.append((pay, "feels underpaid")) }
        else if pay >= 0.1 { parts.append((pay * 0.5, "happy with his contract")) }
        return parts.sorted { abs($0.weight) > abs($1.weight) }.prefix(2).map(\.text)
    }

    /// One line for a player card, such as "Uneasy · wants a bigger role".
    public var summary: String {
        ([level.label] + reasons).joined(separator: " · ")
    }

    /// Each driver counts from 40% to 100% of its full weight, by how much its priority matters to him.
    static func emphasis(_ priority: Double) -> Double { 0.4 + 0.6 * min(1, max(0, priority)) }

    init(role: Double, winning: Double, pay: Double, holdout: Double = 0, priorities: ContractPriorities) {
        self.role = role
        self.winning = winning
        self.pay = pay
        self.holdout = holdout
        payPart = pay * 0.45 * Self.emphasis(priorities.money)
        let total = role * 0.55 * Self.emphasis(priorities.role) + winning * 0.40 * Self.emphasis(priorities.winning) + payPart + holdout
        score = min(1, max(-1, total))
    }
}

public extension Career {
    /// The morale of a player on a club. Nil for free agents, prospects, retired players and kickers' empty files.
    func morale(of player: Athlete) -> PlayerMorale? {
        guard let club = playerAffiliation(player.id).club, clubs.indices.contains(club),
              clubs[club].players.contains(where: { $0.id == player.id }) else { return nil }
        return agentEvaluation(of: player, for: club).situation?.morale
    }
}

extension Career {
    /// Morale from what the player can see: his place on the depth chart against the role his agent says he has
    /// earned, the club's results, and his pay against the agent's value. Nil when he is not on this club.
    internal func playerMorale(of p: Athlete, club: Int, estimate: Int, expectedRole: Double) -> PlayerMorale? {
        guard clubs.indices.contains(club), clubs[club].players.contains(where: { $0.id == p.id }) else { return nil }
        let priorities = contractPriorities(of: p)
        return PlayerMorale(role: moraleRole(of: p, club: club, expectedRole: expectedRole),
                            winning: moraleWinning(club: club),
                            pay: moralePay(of: p, estimate: estimate),
                            holdout: holdoutGrievance(of: p.id, club: club),
                            priorities: priorities)
    }

    /// His place on the depth chart: a starter has a full role, the first backup some of one, anyone deeper little.
    /// An injured player's role waits for his return.
    func moraleRole(of p: Athlete, club: Int, expectedRole: Double) -> Double {
        guard p.weeksOut == 0, ![.k, .p].contains(p.position) else { return 0 }
        let team = clubs[club]
        let healthy = team.depth(at: p.position).filter { $0.weeksOut == 0 }
        guard let rank = healthy.firstIndex(where: { $0.id == p.id }) else { return 0 }
        let jobs = max(1, p.position.startingJobs(in: team.plan))
        let actual = rank < jobs ? 1.0 : rank == jobs ? 0.45 : 0.15
        return min(0.5, max(-1, actual - min(1, max(0, expectedRole))))
    }

    /// The club's record this season, weighted toward last season's results until enough games are in.
    func moraleWinning(club: Int) -> Double {
        let last = clubStanding(club)
        var standing = last
        if market?.phase == .season || market == nil, week <= 22 {
            let row = Standings.table(schedule)[club]
            let games = row.wins + row.losses + row.ties
            if games > 0 {
                let current = (Double(row.wins) + 0.5 * Double(row.ties)) / Double(games)
                let share = min(1, Double(games) / 8)
                standing = last * (1 - share) + (0.5 + (current - 0.5) * 0.9) * share
            }
        }
        return min(1, max(-1, (standing - 0.5) * 2))
    }

    /// Pay against his agent's public value. Being paid in line feels a little good; falling behind feels worse the
    /// further it goes. A young player on his first deals expects less until his fourth season.
    func moralePay(of p: Athlete, estimate: Int) -> Double {
        guard let deal = market?.contracts[p.id], estimate > 0 else { return 0 }
        let share = (Double(deal.originalAnnual) - Double(estimate)) / Double(estimate)
        let pay = share >= -0.1 ? min(0.2, 0.1 + share * 0.5) : max(-1, (share + 0.1) * 2)
        guard pay < 0 else { return pay }
        let seasons = priorSeasons(p.id).count
        return seasons < 4 ? pay * (seasons < 3 ? 0.3 : 0.7) : pay
    }

    /// The share of his market value that morale adds to staying with his club, and to his re-sign lean.
    static let moraleShare = 0.05
}
