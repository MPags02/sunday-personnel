import Foundation

enum PickTradeAudit {
    static var counts: [String: Int] = [:]
    static var moved: [Int: Int] = [:]
    static var future: [Int: Int] = [:]

    static func count(_ key: String, _ amount: Int = 1) { counts[key, default: 0] += amount }

    static func completed(_ proposal: TradeProposal, in game: Career) {
        count("Executed veteran trades")
        let traded = Set(proposal.offered.picks + proposal.wanted.picks)
        for right in game.pickRights ?? [] where traded.contains(right.id) {
            if right.year == game.year + 1 { moved[right.round, default: 0] += 1 }
            else { future[right.round, default: 0] += 1 }
        }
    }

    static func printResults() {
        for key in counts.keys.sorted() { print("\(key): \(counts[key, default: 0])") }
        print("Upcoming draft rights moved, rounds 1 to 7: \((1...7).map { moved[$0, default: 0] })")
        print("Later draft rights moved, rounds 1 to 7: \((1...7).map { future[$0, default: 0] })")
    }
}

extension Career {
    /// Count a deal the existing desk declines because one whole pick costs too much, where a later right returned
    /// by the seller would have brought the price between the same buyer budget and seller ask.
    func auditCanBalancePickSwap(buyer: Int, seller: Int, offered: TradeAssets, wanted: TradeAssets,
                                 picks: [(right: PickRight, cost: Double)], ask: Double, valueToSeller: Double,
                                 costToBuyer: Double, budget: Double) -> Bool {
        for right in availablePicks(seller) where right.year == year + 1 && right.round >= 5 {
            let returned = expectedPickValue(right)
            let outgoing = ask + returned
            let minimum = outgoing + abs(outgoing) * 0.05 - valueToSeller
            let maximum = budget + returned - costToBuyer
            guard maximum >= minimum, let pick = picks.first(where: { (minimum...maximum).contains($0.cost) }) else { continue }
            var sends = offered
            var receives = wanted
            sends.picks = [pick.right.id]
            receives.picks = [right.id]
            let exchange = TradeProposal(id: 0, buyer: buyer, seller: seller, offered: sends, wanted: receives,
                                         year: year, week: week)
            if (try? assess(exchange))?.acceptable == true { return true }
        }
        return false
    }
}

for seed: UInt64 in [56071, 93714, 108517] {
    var career = Career(seed: seed)
    for season in 0..<4 {
        while !career.seasonEnded { try career.advanceTradeAuditWeek() }
        if season == 3 { break }
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
        try career.beginDraft()
        try career.rollCalendar()
    }
}
PickTradeAudit.printResults()
