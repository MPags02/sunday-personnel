import Foundation

typealias LostMarketBid = (player: Int, destination: Int)

/// One club's ranked alternatives for the same job during a bidding round.
struct RivalMarketSearch {
    let club: Int
    let position: Position
    let candidates: [MarketOffer]
    var openings: Int
    var cursor = 0
    var lostBids: [LostMarketBid] = []

    var active: Bool { openings > 0 && cursor < candidates.count }

    mutating func nextOffers(signed: Set<Int>, room: [Int]) -> [(offer: MarketOffer, after: LostMarketBid?)] {
        var offers: [(offer: MarketOffer, after: LostMarketBid?)] = []
        while active && offers.count < openings {
            let offer = candidates[cursor]
            cursor += 1
            if !signed.contains(offer.playerID) && offer.fits(room: room) {
                offers.append((offer, lostBids.isEmpty ? nil : lostBids.removeFirst()))
            }
        }
        return offers
    }
}

extension MarketOffer {
    func fits(room: [Int]) -> Bool {
        deal.years <= room.count && zip(deal.salaries, room).allSatisfy { $0 <= $1 }
    }
}

extension Career {
    mutating func rivalMarketSearches(in m: LeagueMarket, priority: [Athlete], user: Int, limit: Int) throws -> [RivalMarketSearch] {
        let spring = m.phase == .freeAgency
        let solicited = Set(m.offers.map(\.playerID))
        let draftSupply = spring ? draft?.remainingSupply ?? [:] : [:]
        var searches: [RivalMarketSearch] = []
        for club in clubs where club.id != user && club.players.count < limit {
            let id = club.id
            // A pending trade call already commits this club to a particular vacancy and salary.
            let call = m.phase == .season ? tradeInbox?.first { $0.buyer == id && $0.seller == user && $0.reason != nil } : nil
            let wanted = clubs[user].players.filter { call?.wanted.players.contains($0.id) == true }
            let sent = call?.offered.players ?? []
            guard club.players.count + max(0, wanted.count - sent.count) < limit else { continue }
            let incoming = wanted.reduce(0) { $0 + (m.contracts[$1.id]?.current ?? 0) }
            let outgoing = sent.reduce(0) { $0 + (m.contracts[$1]?.current ?? 0) }
            let room = m.cap - m.committed(club) - max(0, incoming - outgoing)
            guard room >= 750 else { continue }
            let budget = max(750, room / (spring ? 3 : 2))
            let healthy = Dictionary(grouping: club.players.filter { $0.weeksOut == 0 }, by: \.position)
            let picks = spring ? availablePicks(id).filter { $0.year == draft?.year && $0.round <= 3 }.count : 0
            let reserved = Set(wanted.map(\.position))
            var funding: [Position: [Int]] = [:]
            var openings: [Position: Int] = [:]
            var incumbents: [Position: [Double]] = [:]
            var vacantStarters = 0
            if spring {
                let returning = m.reserves?.injured[id] ?? []
                for pos in Position.allCases {
                    funding[pos] = (0..<4).map { signingRoom(m, club: club, signing: pos, offset: $0) }
                    let depth = club.depth(at: pos) + returning.filter { $0.position == pos }
                    incumbents[pos] = depth.map { evaluation(of: $0, for: id).projectedGrade }.sorted(by: >)
                    let vacant = max(0, pos.startingJobs(in: club.plan) - depth.count)
                    vacantStarters += vacant
                    openings[pos] = max(1, vacant)
                }
            }
            var bids: [(score: Double, position: Position, offer: MarketOffer)] = []
            for p in priority where p.weeksOut == 0 && !reserved.contains(p.position) {
                guard spring || solicited.contains(p.id) || (healthy[p.position]?.count ?? 0) < p.position.startingJobs else { continue }
                let value = evaluation(of: p, for: id)
                let supply = draftSupply[p.position]?.veteranBidFactor(at: p.position, earlyPicks: picks) ?? 1
                let ask = max(750, Int(Double(value.estimate * random.integer(86...113)) * supply / 100))
                var term = m.phase == .season ? 1 : (p.age >= 30 ? random.integer(1...2) : random.integer(1...4))
                var guarantee = random.integer(35...75)
                let preference = random.unit()
                var spending = budget
                if let depth = incumbents[p.position] {
                    // A club can add depth or displace an incumbent. Losing a bid alone creates no new roster spot.
                    if depth.count >= p.position.rosterSize && value.projectedGrade <= depth[p.position.rosterSize - 1] { continue }
                    let seats = p.position.startingJobs(in: club.plan)
                    let starter = depth.count < seats || value.projectedGrade > depth[seats - 1]
                    if starter {
                        spending = max(budget, room / max(2, vacantStarters))
                    } else if ask <= 1_200 || depth.count >= p.position.minimumRosterDepth {
                        term = min(term, 2)
                        guarantee /= 2
                    }
                }
                let capacity = funding[p.position]?.prefix(term).min() ?? spending
                let salary = min(spending, capacity, ask)
                guard salary >= 750 else { continue }
                let fraction = min(1, Double(salary) / Double(value.estimate))
                let score: Double
                if spring {
                    // Two men may both start here. Their ability, fit and repeatable production still distinguish them.
                    let contribution = max(0.15, (value.projectedGrade - 50) / 30)
                    score = contribution * value.expectedRole * (0.85 + preference * 0.20) * fraction
                } else {
                    score = value.expectedRole * (0.6 + preference * 0.45) * fraction
                }
                let deal = try Deal(annual: salary, years: term, guaranteed: salary * term * guarantee / 100, shape: .even)
                bids.append((score, p.position, MarketOffer(playerID: p.id, clubID: id, deal: deal)))
            }
            bids.sort { $0.score == $1.score ? $0.offer.playerID < $1.offer.playerID : $0.score > $1.score }
            if !spring {
                if let first = bids.first {
                    searches.append(RivalMarketSearch(club: id, position: first.position, candidates: [first.offer], openings: 1))
                }
                continue
            }
            var selected: [Position: Int] = [:]
            var jobs = 0
            for bid in bids where selected[bid.position, default: 0] < openings[bid.position, default: 1] {
                selected[bid.position, default: 0] += 1
                jobs += 1
                if jobs == 5 { break }
            }
            for pos in Position.allCases {
                guard let count = selected[pos] else { continue }
                let alternatives = bids.lazy.filter { $0.position == pos }.prefix(count * 6).map(\.offer)
                searches.append(RivalMarketSearch(club: id, position: pos, candidates: Array(alternatives), openings: count))
            }
        }
        return searches
    }
}
