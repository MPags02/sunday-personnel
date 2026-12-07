import Foundation

/// Rates and payments are in thousands. Pay is divided across the full regular-season calendar, including byes.
enum DevelopmentalPay: Int, Codable {
    case practice = 225
    case active = 750

    func remaining(from week: Int, regularSeasonWeeks: Int) -> Int {
        let completed = min(regularSeasonWeeks - 1, max(0, week - 1))
        return rawValue - rawValue * completed / regularSeasonWeeks
    }

    func pay(in week: Int, regularSeasonWeeks: Int) -> Int {
        let played = min(regularSeasonWeeks, max(1, week))
        return rawValue * played / regularSeasonWeeks - rawValue * (played - 1) / regularSeasonWeeks
    }
}

extension LeagueMarket {
    mutating func payDevelopmentalWeek(_ week: Int, clubs: [GameClub], regularSeasonWeeks: Int = LeagueRules.standardSeasonWeeks) {
        for club in clubs {
            let players = club.players + (reserves?.practice[club.id] ?? []) + (reserves?.injured[club.id] ?? [])
            var pay = 0
            for p in players {
                guard var deal = contracts[p.id], let rate = deal.developmentalPay, deal.current > 0 else { continue }
                let earned = min(deal.current, rate.pay(in: week, regularSeasonWeeks: regularSeasonWeeks))
                pay += earned
                deal.salaries[0] -= earned
                deal.guaranteed = max(0, deal.guaranteed - earned)
                contracts[p.id] = deal
            }
            if pay > 0 {
                if developmentalPayEarned == nil { developmentalPayEarned = [:] }
                developmentalPayEarned?[club.id, default: 0] += pay
            }
        }
    }
}

public extension Career {
    internal var practicePayWeek: Int { market?.phase == .season ? week : 1 }

    var practiceSigningCharge: Int { DevelopmentalPay.practice.remaining(from: practicePayWeek, regularSeasonWeeks: regularSeasonWeeks) }

    func practicePromotionLabel(_ id: Int) -> String {
        let charge = practicePromotionCharge(id)
        let price = charge == 0 ? "No added cap to promote" : "+$\(charge)K cap to promote"
        if let term = market?.contracts[id]?.firstActiveRookieTerm {
            return price + " · \(term) yr at $\(DevelopmentalPay.active.rawValue)K/yr"
        }
        return price
    }

    func practicePromotionCharge(_ id: Int) -> Int {
        guard let contract = market?.contracts[id], contract.developmentalPay == .practice else { return 0 }
        return max(0, DevelopmentalPay.active.remaining(from: practicePayWeek, regularSeasonWeeks: regularSeasonWeeks) - contract.current)
    }
}
