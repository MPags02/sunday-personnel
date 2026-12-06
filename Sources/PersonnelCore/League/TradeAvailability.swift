import Foundation

/// How a rival club answers the first question in any trade call: is he available? (#467)
/// The club decides it from its own roster, which it knows exactly (#237).
public enum TradeAvailability: String, Equatable, CaseIterable {
    /// The club has put him up for sale and asks less than its full value (#367).
    case forSale = "For sale"
    case available = "Available"
    /// A starter the club builds around. It asks a premium over its value for him.
    case core = "Core"
    /// The club's franchise quarterback. No package moves him.
    case notForSale = "Not for sale"
}

/// The club that values one of the GM's players most, and that value.
public struct TradeMarketInterest: Equatable {
    public let club: Int
    public let value: Int
}

public extension Career {
    /// Whether a rival would move this player, as its own front office sees him.
    func tradeAvailability(of playerID: Int, from club: Int) -> TradeAvailability {
        guard club != userClub, clubs.indices.contains(club),
              let player = clubs[club].players.first(where: { $0.id == playerID }) else { return .available }
        if tradeListed(playerID, by: club) { return .forSale }
        guard startsForOwnClub(player, club: club) else { return .available }
        if player.position == .qb, player.grade >= 80 { return .notForSale }
        return corePremiumShare(player) > 0 ? .core : .available
    }

    /// Every signed player on the GM's roster with the rival that values him most.
    func tradeMarketInterest() -> [Int: TradeMarketInterest] {
        guard let user = userClub, let market else { return [:] }
        var best: [Int: TradeMarketInterest] = [:]
        for player in clubs[user].players where (market.contracts[player.id]?.years ?? 0) > 0 {
            for club in clubs.indices where club != user {
                guard let value = tradeValue(ofPlayer: player.id, from: user, for: club) else { continue }
                if value > (best[player.id]?.value ?? Int.min) { best[player.id] = TradeMarketInterest(club: club, value: value) }
            }
        }
        return best
    }

    /// A trade value as a plain phrase: "a round 3 pick", "2 first-round picks".
    func pickTerms(_ value: Int) -> String {
        let label = pickEquivalent(value)
        if label == "–" { return "nothing" }
        if label == "<R7" { return "less than a round 7 pick" }
        if label.hasSuffix("×R1") { return "\(label.dropLast(3)) first-round picks" }
        return "a round \(label.dropFirst()) pick"
    }
}

extension Career {
    private func startsForOwnClub(_ player: Athlete, club: Int) -> Bool {
        let chart = clubs[club].depth(at: player.position)
        guard let rank = chart.firstIndex(where: { $0.id == player.id }) else { return false }
        return rank < player.position.startingJobs(in: clubs[club].plan)
    }

    /// The share of his value a club adds to its price for a Pro Bowl or All-Pro starter in his prime: a quarter at
    /// 85, rising to double his value at 90. Kickers, punters and players past 30 carry none.
    private func corePremiumShare(_ player: Athlete) -> Double {
        guard player.position != .k, player.position != .p, player.grade >= 85, player.age <= 30 else { return 0 }
        return min(1, 0.25 + 0.15 * Double(player.grade - 85))
    }

    /// What a selling rival adds to its price for the core starters in a package. The GM's own club sets no price.
    func corePremium(_ players: [Int], seller: Int) -> Double {
        guard seller != userClub, clubs.indices.contains(seller) else { return 0 }
        var premium = 0.0
        for id in players {
            guard let player = clubs[seller].players.first(where: { $0.id == id }) else { continue }
            let share = corePremiumShare(player)
            guard share > 0, startsForOwnClub(player, club: seller), !tradeListed(id, by: seller),
                  let own = tradeValue(ofPlayer: id, from: seller, for: seller), own > 0 else { continue }
            premium += Double(own) * share
        }
        return premium
    }

    /// The first player in a package that his club will not trade.
    func notForSale(_ players: [Int], seller: Int) -> Athlete? {
        guard seller != userClub, clubs.indices.contains(seller) else { return nil }
        return clubs[seller].players.first { player in
            players.contains(player.id) && player.position == .qb && player.grade >= 80
                && tradeAvailability(of: player.id, from: seller) == .notForSale
        }
    }
}
