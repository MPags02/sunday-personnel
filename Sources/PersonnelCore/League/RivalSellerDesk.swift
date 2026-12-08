import Foundation

/// Why a rival club is listening to offers for its veterans (#367).
enum RivalSaleReason: Equatable {
    /// In season, after four games, at a .400 record or worse.
    case outOfContention
    /// In the offseason, under an ownership mandate to build a competitive roster.
    case rebuilding
    /// Its payroll leaves no room to fill the roster at the minimum salary.
    case capRelief

    /// The share of its own value a selling club asks for a player it is listening on.
    var askingShare: Double {
        switch self {
        case .capRelief: return 0.5
        case .outOfContention: return 0.6
        case .rebuilding: return 0.75
        }
    }
}

extension Career {
    func regularSeasonRecord(of club: Int) -> (wins: Int, games: Int) {
        let games = schedule.filter { $0.played && $0.week <= 18 && $0.includes(club) }
        return (games.filter { $0.winner == club }.count, games.count)
    }

    /// Why this rival would sell, or nil. The GM's club never sells on its own.
    func rivalSaleReason(for id: Int) -> RivalSaleReason? {
        guard id != userClub, clubs.indices.contains(id), offices.indices.contains(id), let ledger = market else { return nil }
        switch ledger.phase {
        case .season:
            let record = regularSeasonRecord(of: id)
            return record.games >= 4 && record.wins * 5 <= record.games * 2 ? .outOfContention : nil
        case .retention, .freeAgency, .camp:
            if signingRoom(ledger, club: clubs[id], signing: .k) < 0 { return .capRelief }
            return offices[id].targetWins <= 7 ? .rebuilding : nil
        default:
            return nil
        }
    }

    /// The veterans a selling rival will listen on. A club judges its own players by their true ratings (#237).
    func rivalSaleCandidates(for id: Int, reason: RivalSaleReason) -> [Athlete] {
        guard let ledger = market else { return [] }
        return clubs[id].players.filter { isListedForSale($0, club: id, reason: reason, ledger: ledger) }
    }

    private func isListedForSale(_ player: Athlete, club: Int, reason: RivalSaleReason, ledger: LeagueMarket) -> Bool {
        guard player.weeksOut == 0, player.grade >= 66, let deal = ledger.contracts[player.id], deal.years > 0,
              deal.developmentalPay == nil else { return false }
        if let signed = ledger.signings?[player.id], signed.club == club, signed.year >= year - 1, deal.matchesSigning(signed.terms) {
            return false
        }
        switch reason {
        case .capRelief:
            return deal.current >= ledger.cap * 3 / 100 && evaluation(of: player, for: club).estimate < deal.current
        case .outOfContention, .rebuilding:
            guard player.position != .k, player.position != .p else { return false }
            let expiring = deal.years == 1 && ledger.extensions[player.id] == nil
            return player.age >= 29 || (expiring && player.age >= 26)
        }
    }

    /// Quarterbacks a rival has graded as starters but plays behind its starter, such as a veteran a younger passer has
    /// passed. Any rival listens on them, at its full price, if it keeps the quarterbacks it needs (#368).
    func rivalSurplusQuarterbacks(for id: Int) -> [Athlete] {
        guard id != userClub, clubs.indices.contains(id), let ledger = market else { return [] }
        let healthy = clubs[id].depth(at: .qb).filter { $0.weeksOut == 0 }
        guard healthy.count > Position.qb.minimumRosterDepth else { return [] }
        return healthy.dropFirst().filter { player in
            guard player.grade >= 66, let deal = ledger.contracts[player.id], deal.years > 0, deal.developmentalPay == nil else { return false }
            if let signed = ledger.signings?[player.id], signed.club == id, signed.year >= year - 1, deal.matchesSigning(signed.terms) {
                return false
            }
            return true
        }
    }

    /// A selling rival asks less than its full value for a player it listed. Other packages keep the full price.
    func saleAskingShare(_ trade: TradeProposal) -> Double {
        guard trade.wanted.picks.isEmpty, !trade.wanted.players.isEmpty,
              let ledger = market, let reason = rivalSaleReason(for: trade.seller) else { return 1 }
        let players = clubs[trade.seller].players
        let listed = trade.wanted.players.allSatisfy { id in
            guard let player = players.first(where: { $0.id == id }) else { return false }
            return isListedForSale(player, club: trade.seller, reason: reason, ledger: ledger)
        }
        guard listed else { return 1 }
        return reason.askingShare * rentalShare(trade.wanted.players)
    }

    /// In season, a player whose contract ends with the year is only a rental: both clubs price the weeks left.
    func rentalShare(_ players: [Int]) -> Double {
        guard let ledger = market, ledger.phase == .season, !players.isEmpty,
              players.allSatisfy({ ledger.contracts[$0]?.years == 1 && ledger.extensions[$0] == nil }) else { return 1 }
        return max(0.3, Double(max(0, 19 - week)) / 18)
    }

    /// In season only a contender (.600 or better after four games) buys. In the offseason any club that is not
    /// selling may buy. The number is the minimum upgrade over its current starter.
    private func saleBuyerMinimumGain(for buyer: Int) -> Int? {
        guard buyer != userClub, let ledger = market else { return nil }
        if ledger.phase == .season {
            let record = regularSeasonRecord(of: buyer)
            return record.games >= 4 && record.wins * 5 >= record.games * 3 ? 3 : nil
        }
        return rivalSaleReason(for: buyer) == nil ? 5 : nil
    }

    private func saleBuyerGain(for player: Athlete, buyer: Int) -> Int {
        let club = clubs[buyer]
        let seats = player.position.startingJobs(in: club.plan)
        let starters = club.depth(at: player.position).filter { $0.weeksOut == 0 }.prefix(seats)
        // The buyer reads the target through its staff and knows its own starters exactly (#237).
        let read = staffGrade(of: player, for: buyer)
        let weakest = starters.count < seats ? 45 : starters.map(\.grade).min() ?? 45
        return read - weakest
    }

    /// The buyer's least valued releasable reserve, by its staff read, when a full roster needs a spot.
    func saleRosterSpot(for buyer: Int, receiving position: Position) -> Athlete? {
        guard let ledger = market else { return nil }
        let club = clubs[buyer]
        var reserves: [Athlete] = []
        for pos in Position.allCases {
            let healthy = club.depth(at: pos).filter { $0.weeksOut == 0 }
            let keep = pos.minimumRosterDepth - (pos == position ? 1 : 0)
            reserves += healthy.dropFirst(max(keep, pos.startingJobs(in: club.plan)))
                .filter { canReleaseReserve($0, club: club, ledger: ledger) && (ledger.contracts[$0.id]?.current ?? .max) <= 1_000 }
        }
        return reserves.min { a, b in
            let left = staffGrade(of: a, for: buyer), right = staffGrade(of: b, for: buyer)
            return left == right ? a.id < b.id : left < right
        }
    }

    /// In the offseason, the room a club keeps after its unsigned rookies and the minimum salaries that fill 53. A buyer
    /// pays for a veteran from this room, not from cuts it would have to make in camp. Nil in season, when the trade's
    /// own cap check is the limit.
    func saleFloorRoom(_ club: Int) -> Int? {
        guard let ledger = market, ledger.phase.preparesNextSeason else { return nil }
        return signingRoom(ledger, club: clubs[club], signing: .k) - LeagueMarket.minimumSalary
    }

    /// Selling rivals shop listed veterans to clubs that want them, for picks (#367). A deal needs the seller's
    /// acceptance through the usual assessment, and costs the buyer no more than its own value of the player.
    /// Draws nothing from the league's random stream: proposal ids come from the player and the date.
    mutating func runSellerDesk() {
        guard tradeWindowOpen, let ledger = market, ledger.phase != .draft else { return }
        let limit = ledger.phase == .season ? 53 : 90
        var committed = Set<Int>()
        // A stored nil means the club is ineligible in the current league state.
        var buyerMinimumGains: [Int: Int?] = [:]
        for seller in clubs.indices where seller != userClub && !committed.contains(seller) {
            let reason = rivalSaleReason(for: seller)
            var listed = reason.map { rivalSaleCandidates(for: seller, reason: $0) } ?? []
            let ids = Set(listed.map(\.id))
            listed += rivalSurplusQuarterbacks(for: seller).filter { !ids.contains($0.id) }
            listed = listed
                .sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
            sale: for player in listed {
                var buyers: [(club: Int, gain: Int)] = []
                for buyer in clubs.indices where buyer != seller && !committed.contains(buyer) {
                    let minimumGain: Int?
                    if let cached = buyerMinimumGains[buyer] {
                        minimumGain = cached
                    } else {
                        minimumGain = saleBuyerMinimumGain(for: buyer)
                        buyerMinimumGains.updateValue(minimumGain, forKey: buyer)
                    }
                    guard let minimumGain else { continue }
                    let gain = saleBuyerGain(for: player, buyer: buyer)
                    if gain >= minimumGain { buyers.append((buyer, gain)) }
                }
                buyers.sort { a, b in a.gain == b.gain ? a.club < b.club : a.gain > b.gain }
                for (buyer, _) in buyers.prefix(4) {
                    if let trade = saleProposal(player, from: seller, to: buyer, limit: limit) {
                        if let spot = trade.release { try? release(spot.id, from: buyer) }
                        transferAssets(trade.proposal)
                        buyerMinimumGains.removeAll(keepingCapacity: true)
                        committed.insert(seller)
                        committed.insert(buyer)
                        break sale
                    }
                }
            }
        }
    }

    /// The starter a buyer would replace with a listed veteran: its weakest healthy starter at the position, by its
    /// own exact ratings (#237). Sending him back matches salary and gives the seller cover, as in most NFL star deals (#368).
    func saleReturnPlayer(for buyer: Int, at position: Position) -> Athlete? {
        guard let ledger = market else { return nil }
        let club = clubs[buyer]
        let starters = club.depth(at: position).filter { $0.weeksOut == 0 }.prefix(position.startingJobs(in: club.plan))
        return starters.filter { player in
            guard let deal = ledger.contracts[player.id], deal.years > 0, deal.developmentalPay == nil else { return false }
            return true
        }.min { a, b in a.grade == b.grade ? a.id < b.id : a.grade < b.grade }
    }

    private func saleProposal(_ player: Athlete, from seller: Int, to buyer: Int, limit: Int)
        -> (proposal: TradeProposal, release: Athlete?)? {
        let wanted = TradeAssets(players: [player.id])
        guard let worth = try? tradeValue(wanted, from: seller, for: buyer), worth > 0 else { return nil }
        let contending = market?.phase == .season || offices[buyer].targetWins >= 10
        let budget = worth * (contending ? 1.1 : 1.0) * rentalShare([player.id])
        var picks: [(right: PickRight, value: Double)] = availablePicks(buyer).map { ($0, expectedPickValue($0)) }
        picks.sort { a, b in a.value == b.value ? a.right.id < b.right.id : a.value < b.value }
        var pickSets: [[PickRight]] = picks.map { [$0.right] }
        let cheap = picks.prefix(6)
        for i in cheap.indices { for j in cheap.indices where j > i { pickSets.append([cheap[i].right, cheap[j].right]) } }
        let costs = Dictionary(uniqueKeysWithValues: picks.map { ($0.right.id, $0.value) })
        func cost(_ package: [PickRight]) -> Double { package.reduce(0.0) { $0 + (costs[$1.id] ?? 0) } }
        // Picks alone first. When those can't fit a cap, the buyer sends back the starter the veteran replaces, plus picks.
        var packages: [(offered: TradeAssets, cost: Double)] = pickSets.map { (TradeAssets(picks: $0.map(\.id)), cost($0)) }
            .filter { $0.cost <= budget }
        packages.sort { a, b in a.cost == b.cost ? a.offered.picks.count < b.offered.picks.count : a.cost < b.cost }
        if let back = saleReturnPlayer(for: buyer, at: player.position),
           let own = try? tradeValue(TradeAssets(players: [back.id]), from: buyer, for: buyer) {
            var swaps: [(offered: TradeAssets, cost: Double)] = [(TradeAssets(players: [back.id]), max(0, own))]
            swaps += pickSets.map { (TradeAssets(players: [back.id], picks: $0.map(\.id)), max(0, own) + cost($0)) }
            swaps = swaps.filter { $0.cost <= budget }
            swaps.sort { a, b in a.cost == b.cost ? a.offered.picks.count < b.offered.picks.count : a.cost < b.cost }
            packages += swaps
        }
        let full = clubs[buyer].players.count >= limit
        let spot = full ? saleRosterSpot(for: buyer, receiving: player.position) : nil
        var trial = self
        if let spot { try? trial.release(spot.id, from: buyer) }
        let id = (UInt64(year) << 40) | (UInt64(max(0, week)) << 32) | UInt64(max(0, player.id))
        var infeasiblePlayers = Set<[Int]>()
        for package in packages {
            guard !infeasiblePlayers.contains(package.offered.players) else { continue }
            let swap = !package.offered.players.isEmpty
            if full && !swap && spot == nil { continue }
            let base = swap ? self : trial
            var proposal = TradeProposal(id: id, buyer: buyer, seller: seller, offered: package.offered,
                                         wanted: wanted, year: year, week: week)
            guard let assessment = try? base.assess(proposal) else { continue }
            // The trade's roster and cap check depends on the players. Rookie funding also depends on the picks.
            guard assessment.feasible else {
                infeasiblePlayers.insert(package.offered.players)
                continue
            }
            guard assessment.acceptable else { continue }
            // Both offseason clubs must still fund their rookies and a legal 53 without relying on camp cuts (#265).
            guard base.offseasonFloorsHold(after: proposal) else { continue }
            let reason: String
            switch rivalSaleReason(for: seller) {
            case nil: reason = "The \(clubs[seller].name) front office traded a quarterback it no longer starts."
            case .capRelief?: reason = "The \(clubs[seller].name) front office moved salary to make room."
            case .outOfContention?: reason = "The \(clubs[seller].name) front office sold a veteran after a losing start."
            case .rebuilding?: reason = "The \(clubs[seller].name) front office is rebuilding and moved a veteran" + (swap ? "." : " for picks.")
            }
            proposal.reason = reason
            return (proposal, swap ? nil : spot)
        }
        return nil
    }
}
