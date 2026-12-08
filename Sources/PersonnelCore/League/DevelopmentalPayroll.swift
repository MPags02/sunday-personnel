import Foundation

/// Rates and payments are in thousands. The 18-week season includes each club's bye.
enum DevelopmentalPay: Int, Codable {
    case practice = 225
    case active = 750

    func remaining(from week: Int) -> Int {
        let completed = min(17, max(0, week - 1))
        return rawValue - rawValue * completed / 18
    }

    func pay(in week: Int) -> Int {
        let played = min(18, max(1, week))
        return rawValue * played / 18 - rawValue * (played - 1) / 18
    }
}

extension LeagueMarket {
    mutating func payDevelopmentalWeek(_ week: Int, clubs: [GameClub]) {
        for club in clubs {
            let players = club.players + (reserves?.practice[club.id] ?? []) + (reserves?.injured[club.id] ?? [])
            var pay = 0
            for p in players {
                guard var deal = contracts[p.id], let rate = deal.developmentalPay, deal.current > 0 else { continue }
                let earned = min(deal.current, rate.pay(in: week))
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

    var practiceSigningCharge: Int { DevelopmentalPay.practice.remaining(from: practicePayWeek) }

    func practicePromotionLabel(_ id: Int) -> String {
        let charge = practicePromotionCharge(id)
        let price = charge == 0 ? "No added cap to promote" : "+\(OfferAnswer.money(charge)) cap to promote"
        if let term = market?.contracts[id]?.firstActiveRookieTerm {
            return price + " · \(term) yr at \(OfferAnswer.money(DevelopmentalPay.active.rawValue))/yr"
        }
        return price
    }

    func practicePromotionCharge(_ id: Int) -> Int {
        guard let contract = market?.contracts[id], contract.developmentalPay == .practice else { return 0 }
        return max(0, DevelopmentalPay.active.remaining(from: practicePayWeek) - contract.current)
    }
}
