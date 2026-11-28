import Foundation

public struct TradeAssets: Codable, Equatable {
    public var players: [Int] = []
    public var picks: [Int] = []
    public init(players: [Int] = [], picks: [Int] = []) { self.players = players; self.picks = picks }
    public var empty: Bool { players.isEmpty && picks.isEmpty }
}

public struct TradeProposal: Codable, Equatable, Identifiable {
    public var id: UInt64
    public var buyer, seller: Int
    public var offered, wanted: TradeAssets
    public var year, week: Int
    public init(id: UInt64, buyer: Int, seller: Int, offered: TradeAssets, wanted: TradeAssets, year: Int, week: Int) {
        self.id = id; self.buyer = buyer; self.seller = seller
        self.offered = offered; self.wanted = wanted; self.year = year; self.week = week
    }
}

public struct TradeAssessment: Equatable {
    public var acceptable: Bool
    public var reason: String
    public var difference: Int
    public var feasible = true
}

public enum TradeError: String, LocalizedError {
    case deadline = "The regular-season trade deadline has passed."
    case ownership = "One of these assets is no longer available."
    case package = "Each side must receive an asset in the exchange."
    case refused = "The other front office declined the package."
    public var errorDescription: String? { rawValue }
}

public extension Career {
    /// Populate the inherited pick ledger with completed, cap-legal transactions.
    mutating func inheritRecentDeals() {
        var completed = 0
        for _ in 0..<24 where completed < 5 {
            let buyer = random.integer(0...31), seller = random.integer(0...31)
            guard buyer != seller else { continue }
            let positions: [Position] = [.ot,.wr,.cb,.lb,.edge]
            let position = positions[random.integer(0...(positions.count - 1))]
            guard let veteran = clubs[seller].depth(at: position).first,
                  let developing = clubs[buyer].depth(at: position).last,
                  veteran.grade >= developing.grade + 8,
                  let right = availablePicks(buyer).first(where: { $0.round == (veteran.grade >= 82 ? 1 : 2) && $0.original == buyer }) else { continue }
            let offer = TradeProposal(id: random.next(), buyer: buyer, seller: seller,
                                      offered: TradeAssets(players: [developing.id], picks: [right.id]),
                                      wanted: TradeAssets(players: [veteran.id]), year: year, week: 1)
            if (try? assess(offer))?.acceptable == true {
                transferAssets(offer)
                clubs[buyer].move(veteran.id, to: 0)
                completed += 1
            }
        }
    }

    var tradeWindowOpen: Bool {
        guard let phase = market?.phase else { return false }
        return (phase == .season && week <= 9) || [.retention,.freeAgency,.draft,.camp].contains(phase)
    }

    func availablePicks(_ club: Int) -> [PickRight] {
        let spent = Set((draft?.order.prefix(draft?.cursor ?? 0) ?? []).map(\.id))
        return (pickRights ?? []).filter { $0.owner == club && !spent.contains($0.id) }
    }

    func expectedPickValue(_ pick: PickRight) -> Double {
        let played = schedule.filter { $0.week <= 18 && $0.played && $0.includes(pick.original) }
        let wins = played.filter { $0.winner == pick.original }.count
        let ties = played.filter { $0.winner == nil }.count
        // Four prior wins and losses keep neighboring projected picks close early in the season.
        let winRate = (4 + Double(wins) + Double(ties) / 2) / Double(8 + played.count)
        let yearsAway = max(0, pick.year - year - 1)
        let uncertainty = 1 / Double(1 + yearsAway)
        let slotFactor = 1.0 + (0.5 - winRate) * 1.15 * uncertainty
        let capScale = Double(market?.cap ?? LeagueMarket.standardCap) / Double(LeagueMarket.standardCap)
        return 29_000 * capScale * slotFactor / pow(Double(pick.round), 1.25) / (1 + Double(yearsAway) * 0.14)
    }

    private func tradeValue(_ assets: TradeAssets, from owner: Int, for observer: Int) throws -> Double {
        guard Set(assets.players).count == assets.players.count, Set(assets.picks).count == assets.picks.count else { throw TradeError.ownership }
        let rights = availablePicks(owner)
        var value = 0.0
        for id in assets.players {
            guard let p = clubs[owner].players.first(where: { $0.id == id }), let deal = market?.contracts[id], deal.years > 0 else { throw TradeError.ownership }
            let projection = evaluation(of: p, for: observer)
            let surplus = Double(projection.estimate - deal.originalAnnual)
            let control = min(4.0, Double(deal.years)) * 0.38
            let youth = max(0, 28 - p.age)
            value += Double(projection.estimate) * 0.68 + surplus * control + Double(youth) * 450
        }
        for id in assets.picks {
            guard let right = rights.first(where: { $0.id == id }) else { throw TradeError.ownership }
            value += expectedPickValue(right)
        }
        return value
    }

    func assess(_ trade: TradeProposal) throws -> TradeAssessment {
        guard tradeWindowOpen else { throw TradeError.deadline }
        guard let m = market, clubs.indices.contains(trade.buyer), clubs.indices.contains(trade.seller),
              trade.buyer != trade.seller, trade.year == year, !trade.offered.empty, !trade.wanted.empty else { throw TradeError.package }
        let incoming = try tradeValue(trade.offered, from: trade.buyer, for: trade.seller)
        let outgoing = try tradeValue(trade.wanted, from: trade.seller, for: trade.seller)
        for (id, sent, received) in [(trade.buyer, trade.offered, trade.wanted), (trade.seller, trade.wanted, trade.offered)] {
            let roster = clubs[id]
            let total = roster.players.count - sent.players.count + received.players.count
            guard total <= (m.phase == .season ? 53 : 90), total >= 11 else {
                return TradeAssessment(acceptable: false, reason: "\(roster.name) needs a roster spot.", difference: 0, feasible: false)
            }
            let other = id == trade.seller ? trade.buyer : trade.seller
            var projected = roster
            projected.players.removeAll { sent.players.contains($0.id) }
            projected.players.append(contentsOf: clubs[other].players.filter { received.players.contains($0.id) })
            guard (0..<7).allSatisfy({ m.committed(projected, year: $0) <= m.cap }) else {
                return TradeAssessment(acceptable: false, reason: "\(roster.name) needs cap room.", difference: 0, feasible: false)
            }
        }
        let sentPlayers = trade.wanted.players
        let seller = clubs[trade.seller]
        var cost = outgoing * 1.05
        var vacancy: String?
        for id in sentPlayers {
            guard let p = seller.players.first(where: { $0.id == id }) else { continue }
            let left = seller.depth(at: p.position).filter { !sentPlayers.contains($0.id) && $0.weeksOut == 0 }.count
            let additions = clubs[trade.buyer].players.filter { trade.offered.players.contains($0.id) && $0.position == p.position }.count
            let healthy = left + additions
            if healthy < p.position.startingJobs {
                cost += Double(p.position.starterSalary) * 0.8
                vacancy = "Moving \(p.name) leaves \(healthy) healthy \(p.position.rawValue) for \(p.position.startingJobs) starting job(s)."
            }
        }
        let gap = Int(cost - incoming)
        let reason: String
        if gap <= 0 { reason = "\(seller.name) sees enough value in the incoming assets." }
        else if let vacancy { reason = "\(seller.name) needs cover. " + vacancy }
        else if let right = availablePicks(trade.seller).first(where: { trade.wanted.picks.contains($0.id) }) {
            reason = "\(seller.name) values its \(right.year) round \(right.round) pick above this return."
        } else { reason = "\(seller.name) wants more for the player's production and remaining contract." }
        return TradeAssessment(acceptable: gap <= 0, reason: reason, difference: gap)
    }

    mutating func submitTrade(_ trade: TradeProposal) throws {
        let assessment = try assess(trade)
        let incoming = trade.seller == userClub && tradeInbox?.contains(trade) == true
        guard assessment.feasible && (assessment.acceptable || incoming) else { throw TradeError.refused }
        var next = self
        next.transferAssets(trade)
        if next.market?.phase == .draft { try next.advanceDraft() }
        self = next
    }

    private mutating func transferAssets(_ trade: TradeProposal) {
        let sent = clubs[trade.buyer].players.filter { trade.offered.players.contains($0.id) }
        let acquired = clubs[trade.seller].players.filter { trade.wanted.players.contains($0.id) }
        clubs[trade.buyer].players.removeAll { trade.offered.players.contains($0.id) }
        clubs[trade.seller].players.removeAll { trade.wanted.players.contains($0.id) }
        clubs[trade.buyer].players.append(contentsOf: acquired)
        clubs[trade.seller].players.append(contentsOf: sent)
        let newOwners = Dictionary(uniqueKeysWithValues: trade.offered.picks.map { ($0,trade.seller) } + trade.wanted.picks.map { ($0,trade.buyer) })
        for i in pickRights?.indices ?? 0..<0 {
            if let id = pickRights?[i].id, let owner = newOwners[id] { pickRights?[i].owner = owner }
        }
        for i in draft?.order.indices ?? 0..<0 {
            if let id = draft?.order[i].id, let owner = newOwners[id] { draft?.order[i].owner = owner }
        }
        func package(_ players: [Athlete], _ picks: [Int]) -> String {
            let labels = (pickRights ?? []).filter { picks.contains($0.id) }.map {
                "\($0.year) R\($0.round) (\(clubs[$0.original].name))"
            }
            return (players.map(\.name) + labels).joined(separator: ", ")
        }
        let give = package(sent, trade.offered.picks), get = package(acquired, trade.wanted.picks)
        market?.appendNews("\(clubs[trade.buyer].name) traded \(give) to \(clubs[trade.seller].name) for \(get).",
                           clubs: [trade.buyer,trade.seller], players: (sent + acquired).map(\.id))
        tradeInbox?.removeAll { $0.id == trade.id }
    }

    func counteroffer(to trade: TradeProposal) -> TradeProposal? {
        guard let review = try? assess(trade), review.difference > 0 else { return nil }
        let ordered = availablePicks(trade.buyer).map { ($0, expectedPickValue($0)) }.sorted { $0.1 < $1.1 }
        for (pick, _) in ordered
        where !trade.offered.picks.contains(pick.id) {
            var counter = trade
            counter.offered.picks.append(pick.id)
            if (try? assess(counter))?.acceptable == true { return counter }
        }
        return nil
    }

    mutating func shop(_ id: Int) throws {
        guard tradeWindowOpen else { throw TradeError.deadline }
        guard let user = userClub, let p = clubs[user].players.first(where: { $0.id == id }),
              (market?.contracts[id]?.years ?? 0) > 0 else { throw TradeError.ownership }
        var replies = (tradeInbox ?? []).filter { !$0.wanted.players.contains(id) }
        var options: [(Double,TradeProposal)] = []
        for buyer in clubs.indices where buyer != user {
            let wanted = TradeAssets(players: [id])
            let ceiling = try tradeValue(wanted, from: user, for: buyer)
            let reserves = clubs[buyer].depth(at: p.position)
            let replacement = reserves.last
            var base = TradeAssets()
            if clubs[buyer].players.count >= (market?.phase == .season ? 53 : 90), let replacement {
                base.players = [replacement.id]
            }
            let salaryCost = try tradeValue(base, from: buyer, for: buyer)
            let budget = ceiling * 0.95 - salaryCost
            guard budget > 0 else { continue }
            let available = availablePicks(buyer).map { ($0, expectedPickValue($0)) }
            if let pick = available.filter({ $0.1 <= budget }).max(by: { $0.1 < $1.1 }) { base.picks = [pick.0.id] }
            guard !base.empty else { continue }
            let proposal = TradeProposal(id: random.next(), buyer: buyer, seller: user, offered: base, wanted: wanted, year: year, week: week)
            guard let check = try? assess(proposal), check.feasible else { continue }
            let returned = try tradeValue(base, from: buyer, for: user)
            options.append((returned, proposal))
        }
        let best = options.sorted { $0.0 > $1.0 }.prefix(3)
        replies.append(contentsOf: best.map { $0.1 })
        tradeInbox = replies
        market?.appendNews(best.isEmpty ? "No club offered a viable return for \(p.name)." :
                            "\(best.count) club(s) called about \(p.name). Offers are in the trade desk.")
    }

    mutating func runTradeDesk() {
        guard tradeWindowOpen, let user = userClub else { tradeInbox = []; return }
        tradeInbox = []
        for _ in 0..<8 {
            let buyer = random.integer(0...31)
            let seller = random.integer(0...31)
            guard buyer != seller, buyer != user else { continue }
            let depth = clubs[buyer].players.filter { market?.contracts[$0.id]?.years ?? 0 > 0 }
            let sellers = clubs[seller].players.filter { market?.contracts[$0.id]?.years ?? 0 > 0 }
            guard !depth.isEmpty, !sellers.isEmpty else { continue }
            let outgoing = depth[random.integer(0...(depth.count-1))]
            let incoming = sellers[random.integer(0...(sellers.count-1))]
            var proposal = TradeProposal(id: random.next(), buyer: buyer, seller: seller, offered: TradeAssets(players: [outgoing.id]),
                                         wanted: TradeAssets(players: [incoming.id]), year: year, week: week)
            guard let buyerGain = try? tradeValue(proposal.wanted, from: seller, for: buyer),
                  let buyerCost = try? tradeValue(proposal.offered, from: buyer, for: buyer), buyerGain > buyerCost else { continue }
            guard let assessment = try? assess(proposal) else { continue }
            if !assessment.acceptable {
                guard let counter = counteroffer(to: proposal),
                      let revisedCost = try? tradeValue(counter.offered, from: buyer, for: buyer),
                      revisedCost <= buyerGain * 1.07 else { continue }
                proposal = counter
            }
            if seller == user { tradeInbox?.append(proposal) } else { transferAssets(proposal) }
        }
    }
}
