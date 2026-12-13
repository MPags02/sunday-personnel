import Foundation

struct RivalTradeNeed {
    enum Purpose { case cover, upgrade, successor, reserve }
    let club: Int
    let position: Position
    let purpose: Purpose
    let priority, minimumGrade: Int
    let reason: String
}

struct RivalPickTrade {
    typealias Quote = (right: PickRight, cost: Double)

    let sent: [Int]
    let received: [Int]
    private let netCost: Double

    /// Two late picks can clear the seller's ask, or the seller can return a late pick to make a larger pick affordable.
    static func balance(upcoming year: Int, buyer: [Quote], seller: [Quote], sellerAsk: Double,
                        sellerCredit: Double, spendingRoom: Double) -> Self? {
        let available = buyer.filter { $0.right.year == year && $0.right.round >= 4 }
        let late = available.filter { $0.right.round >= 5 }
        let returns = seller.filter { $0.right.year == year && $0.right.round >= 5 }
        var best: Self?
        func consider(_ picks: [Quote], returning change: Quote? = nil) {
            let gross = picks.reduce(0) { $0 + $1.cost }
            let refund = change?.cost ?? 0
            let net = gross - refund
            let asking = sellerAsk + refund
            guard net > 0, net <= spendingRoom, sellerCredit + gross >= asking + abs(asking) * 0.05,
                  net < (best?.netCost ?? .infinity) else { return }
            best = Self(sent: picks.map { $0.right.id }, received: change.map { [$0.right.id] } ?? [], netCost: net)
        }
        for first in late.indices {
            for second in late.indices.dropFirst(first + 1) {
                consider([late[first], late[second]])
            }
        }
        for change in returns {
            for pick in available {
                consider([pick], returning: change)
            }
        }
        return best
    }
}

struct RivalTradeFunding {
    let buyerRoom: [Int]
    let sellerRoom: [Int]
    let incoming: [Int]

    func fits(sending outgoing: [Int]) -> Bool {
        for (year, room) in buyerRoom.enumerated() {
            let incomingSalary = year < incoming.count ? incoming[year] : 0
            let outgoingSalary = year < outgoing.count ? outgoing[year] : 0
            let additionalPay = incomingSalary - outgoingSalary
            guard additionalPay <= room, -additionalPay <= sellerRoom[year] else { return false }
        }
        return true
    }
}

extension Career {
    func rivalTradeNeed(for id: Int) -> RivalTradeNeed? {
        guard let market else { return nil }
        let club = clubs[id]
        let roster = Dictionary(grouping: club.players, by: \.position)
        let injuredReserve = market.reserves?.injured[id] ?? []
        // A club knows its own roster exactly (#237), including players on its practice squad and injured reserve.
        func read(_ player: Athlete) -> Int { player.grade }
        var needs: [RivalTradeNeed] = []
        for position in Position.allCases {
            let depth = roster[position] ?? []
            let healthy = depth.filter { $0.weeksOut == 0 }
            let jobs = position.startingJobs(in: club.plan)
            let absent = (depth.filter { $0.weeksOut > 0 } + injuredReserve.filter { $0.position == position })
                .sorted { $0.weeksOut == $1.weeksOut ? $0.id < $1.id : $0.weeksOut < $1.weeksOut }
            let missing = jobs - healthy.count
            let practice = market.reserves?.practice[id]?.filter { $0.position == position && $0.weeksOut == 0 } ?? []
            if missing > 0 {
                let weeks = absent.count >= missing ? absent[missing - 1].weeksOut : max(3, 18 - week)
                guard weeks >= 3 else { continue }
                let bestReserve = practice.map(read).max() ?? 45
                let reason = "The \(club.name) depth chart has \(healthy.count) healthy \(position.rawValue) for \(jobs) starting \(jobs == 1 ? "job" : "jobs")."
                let absence = absent.count >= missing ? " The medical staff expects \(absent[missing - 1].name) back in \(weeks) weeks." : ""
                needs.append(RivalTradeNeed(club: id, position: position, purpose: .cover, priority: 100 + min(10, weeks) + missing * 3,
                                            minimumGrade: max(57, bestReserve + 4), reason: reason + absence))
                continue
            }
            let starters = Array(healthy.prefix(jobs))
            guard let weakest = starters.min(by: { read($0) < read($1) }) else { continue }
            let bench = Array(healthy.dropFirst(jobs)) + practice
            let benchGrade = bench.map(read).max() ?? 45
            if read(weakest) <= 63 && max(benchGrade, absent.map(read).max() ?? 0) < 70 {
                needs.append(RivalTradeNeed(club: id, position: position, purpose: .upgrade, priority: 75 - read(weakest),
                                            minimumGrade: max(71, benchGrade + 5), reason: "The \(club.name) front office wants a \(position.rawValue) to challenge \(weakest.name) for a starting job."))
            } else if let veteran = starters.first(where: { $0.age >= 30 && market.contracts[$0.id]?.years == 1 && market.extensions[$0.id] == nil }),
                      (bench + absent).allSatisfy({ $0.age > 27 || read($0) < read(veteran) - 6 }) {
                needs.append(RivalTradeNeed(club: id, position: position, purpose: .successor, priority: 2 + min(7, veteran.age - 30),
                                            minimumGrade: max(66, read(veteran) - 9, bench.filter { $0.age <= 27 }.map(read).max().map { $0 + 4 } ?? 0),
                                            reason: "The \(club.name) front office wants a successor to \(veteran.name), a \(veteran.age)-year-old \(position.rawValue) in his final contract year."))
            }
        }
        return needs.max { $0.priority < $1.priority }
    }

    func rivalSpringReserveNeed(for id: Int) -> RivalTradeNeed? {
        guard market?.phase == .freeAgency else { return nil }
        let club = clubs[id]
        let rooms = Position.allCases.filter { position in
            let jobs = position.startingJobs(in: club.plan)
            let available = club.depth(at: position).filter { $0.weeksOut <= MedicalCalendar.toDraft }
            return position.rosterSize > jobs && available.count == jobs
        }
        guard let position = rooms.max(by: { $0.starterSalary < $1.starterSalary }) else { return nil }
        return RivalTradeNeed(club: id, position: position, purpose: .reserve, priority: 0, minimumGrade: 57,
                              reason: "The \(club.name) front office added \(position.rawValue) depth before the draft.")
    }

    /// The staff must prefer a trade target to the best free agent it could sign instead.
    func rivalTradeMinimumGrade(for need: RivalTradeNeed, in market: LeagueMarket) -> Int {
        let buyer = clubs[need.club]
        let room = max(0, signingRoom(market, club: buyer, signing: need.position))
        let margin = need.purpose == .cover ? 5 : 3
        let absentAlternative = 40
        let fallbackCanRaiseThreshold = need.minimumGrade < absentAlternative + margin
        var ranked = market.freeAgents.compactMap { player -> (player: Athlete, grade: Int)? in
            guard player.position == need.position, player.weeksOut == 0,
                  need.purpose != .successor || player.age <= 26 else { return nil }
            let grade = staffGrade(of: player, for: buyer.id)
            // A lower read still matters when an empty market would otherwise raise the threshold.
            guard fallbackCanRaiseThreshold || grade + margin > need.minimumGrade else { return nil }
            return (player, grade)
        }
        ranked.sort { $0.grade == $1.grade ? $0.player.id < $1.player.id : $0.grade > $1.grade }
        let freeCover = ranked.first { evaluation(of: $0.player, for: buyer.id).estimate <= room }?.grade ?? absentAlternative
        return max(need.minimumGrade, freeCover + margin)
    }

    /// The players a rival front office would ask about for a need, best first: its staff read of each one, less salary.
    func rivalTradeTargets(for need: RivalTradeNeed, excluding committed: Set<Int>) -> [(club: Int, player: Athlete, score: Int)] {
        guard let market else { return [] }
        let buyer = clubs[need.club]
        let pos = need.position
        let minimum = rivalTradeMinimumGrade(for: need, in: market)
        var targets: [(club: Int, player: Athlete, score: Int)] = []
        for seller in clubs where seller.id != buyer.id && !committed.contains(seller.id) {
            let healthy = seller.depth(at: pos).filter { $0.weeksOut == 0 }
            let jobs = pos.startingJobs(in: seller.plan)
            guard healthy.count > jobs else { continue }
            let reserves = healthy.dropFirst(jobs)
            // The buyer can only judge the seller's depth through its own scouting.
            let successor = reserves.map { staffGrade(of: $0, for: buyer.id) }.max() ?? 0
            for (rank, player) in healthy.enumerated() {
                guard let deal = market.contracts[player.id], deal.years > 0 else { continue }
                let expiring = deal.years == 1 && market.extensions[player.id] == nil
                guard rank >= jobs || (expiring && successor >= staffGrade(of: player, for: buyer.id) - 3) else { continue }
                if need.purpose == .successor && (player.age > 26 || expiring) { continue }
                if need.purpose == .reserve && (rank < jobs || player.age < 24 || deal.years > 2) { continue }
                let observed = staffGrade(of: player, for: buyer.id)
                guard observed >= minimum else { continue }
                let salaryWeight = min(15, 5 * deal.current / max(750, pos.starterSalary))
                let score = observed - salaryWeight + (need.purpose == .successor ? min(4, deal.years) : 0)
                targets.append((seller.id, player, score))
            }
        }
        return targets.sorted { $0.score == $1.score ? $0.player.id < $1.player.id : $0.score > $1.score }
    }

    func rivalOffer(for need: RivalTradeNeed, excluding committed: Set<Int>) -> TradeProposal? {
        guard let market else { return nil }
        let buyer = clubs[need.club]
        let pos = need.position
        let shortlist = rivalTradeTargets(for: need, excluding: committed).prefix(8)
        guard !shortlist.isEmpty else { return nil }
        var expendable: [Athlete] = []
        for other in Position.allCases where other != pos {
            let healthy = buyer.depth(at: other).filter { $0.weeksOut == 0 }
            expendable += healthy.dropFirst(other.startingJobs(in: buyer.plan)).filter { (market.contracts[$0.id]?.years ?? 0) > 0 }
        }
        let capYears = max(7, market.extensions.map { id, deal in (market.contracts[id]?.years ?? 0) + deal.years }.max() ?? 0)
        let buyerRoom = (0..<capYears).map { market.capRoom(for: buyer, year: $0) }
        func scheduledSalary(_ player: Int) -> [Int] {
            (market.contracts[player]?.salaries ?? []) + (market.extensions[player]?.salaries ?? [])
        }
        let spareReads = Dictionary(uniqueKeysWithValues: expendable.map { ($0.id, $0.grade) })
        expendable.sort { spareReads[$0.id]! == spareReads[$1.id]! ? $0.id < $1.id : spareReads[$0.id]! < spareReads[$1.id]! }
        let rosterLimit = market.phase == .season ? 53 : 90
        var packages: [TradeAssets] = buyer.players.count < rosterLimit ? [TradeAssets()] : []
        packages += expendable.prefix(3).map { TradeAssets(players: [$0.id]) }
        let fixtures = schedule.filter { $0.played && $0.week <= 18 && $0.includes(buyer.id) }
        let wins = fixtures.filter { $0.winner == buyer.id }.count
        let contending = fixtures.count >= 4 ? wins * 5 >= fixtures.count * 3 : offices[buyer.id].targetWins >= 10
        let rights = availablePicks(buyer.id).filter { right in
            switch need.purpose {
            case .reserve: return right.year == year + 1 && right.round >= 5
            case .cover: return right.round >= (contending ? 3 : 5)
            default: return true
            }
        }
        var picks: [RivalPickTrade.Quote] = rights.map { ($0, expectedPickValue($0)) }
        picks.sort { $0.cost == $1.cost ? $0.right.id < $1.right.id : $0.cost < $1.cost }
        var balanced: TradeProposal?
        for target in shortlist {
            let wanted = TradeAssets(players: [target.player.id])
            guard let ask = try? tradeValue(wanted, from: target.club, for: target.club),
                  let value = try? tradeValue(wanted, from: target.club, for: buyer.id) else { continue }
            let premium: Double
            switch need.purpose {
            case .cover: premium = contending ? 0.22 : 0.10
            case .reserve: premium = 0
            default: premium = 0.08
            }
            let budget = max(750, value) + Double(pos.starterSalary) * premium
            let change: [RivalPickTrade.Quote] = availablePicks(target.club).filter { $0.year == year + 1 && $0.round >= 5 }
                .map { ($0, expectedPickValue($0)) }.sorted { $0.right.id < $1.right.id }
            func assessed(_ offered: TradeAssets, for requested: TradeAssets) -> TradeProposal? {
                var proposal = TradeProposal(id: 0, buyer: buyer.id, seller: target.club, offered: offered,
                                             wanted: requested, year: year, week: week)
                guard (try? assess(proposal))?.acceptable == true,
                      rivalTradePreservesDraftFunding(proposal) else { return nil }
                // In the offseason both clubs must still fund their rookies and a legal 53 without camp cuts (#366).
                guard offseasonFloorsHold(after: proposal) else { return nil }
                proposal.reason = need.reason
                return proposal
            }

            // A minimum-salary reserve often leaves too much salary for the buyer to absorb.
            // Search the rest of its bench for a replacement that both clubs can actually carry.
            let sellerRoom = (0..<capYears).map { market.capRoom(for: clubs[target.club], year: $0) }
            let funding = RivalTradeFunding(buyerRoom: buyerRoom, sellerRoom: sellerRoom, incoming: scheduledSalary(target.player.id))
            let salarySwaps = expendable.dropFirst(3).filter { funding.fits(sending: scheduledSalary($0.id)) }
                .map { TradeAssets(players: [$0.id]) }
            for offered in packages + salarySwaps {
                guard let theirValue = try? tradeValue(offered, from: buyer.id, for: target.club),
                      let ourCost = try? tradeValue(offered, from: buyer.id, for: buyer.id) else { continue }
                let requiresPick = offered.empty || theirValue < ask * 1.05
                let pick = requiresPick ? picks.first { theirValue + $0.cost >= ask * 1.05 } : nil
                if (!requiresPick || pick != nil), ourCost + (pick?.cost ?? 0) <= budget {
                    var single = offered
                    if let pick { single.picks = [pick.right.id] }
                    if let proposal = assessed(single, for: wanted) { return proposal }
                }
                guard balanced == nil,
                      let rights = RivalPickTrade.balance(upcoming: year + 1, buyer: picks, seller: change,
                                                        sellerAsk: ask, sellerCredit: theirValue, spendingRoom: budget - ourCost) else { continue }
                var outgoing = offered
                var incoming = wanted
                outgoing.picks = rights.sent
                incoming.picks = rights.received
                balanced = assessed(outgoing, for: incoming)
            }
        }
        return balanced
    }

    /// The buyer-need desk in the offseason windows (#366): at the open of free agency, after its rounds and before the
    /// draft, and at the start of camp. Rivals trade only with each other here. Draws nothing from the league's random
    /// stream: proposal ids come from the date, the window and the player.
    mutating func runOffseasonTradeDesk(window: UInt64) {
        guard tradeWindowOpen, let ledger = market, ledger.phase.preparesNextSeason, ledger.phase != .draft else { return }
        let user = userClub
        let first = (year * 7 + Int(window) * 11) % clubs.count
        let needs = clubs.indices.filter { $0 != user }.compactMap { rivalTradeNeed(for: $0) }
            .sorted { a, b in
                if a.priority != b.priority { return a.priority > b.priority }
                return (a.club + clubs.count - first) % clubs.count < (b.club + clubs.count - first) % clubs.count
            }
        var committed = Set<Int>()
        if let user { committed.insert(user) }
        var deals = 0
        for need in needs where !committed.contains(need.club) {
            guard var proposal = rivalOffer(for: need, excluding: committed) else { continue }
            let player = UInt64(max(0, proposal.wanted.players.first ?? 0))
            proposal.id = (UInt64(1) << 62) | (UInt64(year) << 40) | (window << 32) | player
            committed.insert(proposal.buyer)
            committed.insert(proposal.seller)
            transferAssets(proposal)
            deals += 1
            if deals >= 8 { break }
        }
    }

    /// In the offseason, a trade may not leave either club less able to fund its rookie class and a legal 53 from the
    /// room it has, without counting on camp cuts. A pick taken in a trade brings its rookie's salary with it. Always
    /// true in season, when the trade's own cap check is the limit.
    func offseasonFloorsHold(after proposal: TradeProposal) -> Bool {
        guard let buyerBefore = saleFloorRoom(proposal.buyer), let sellerBefore = saleFloorRoom(proposal.seller) else { return true }
        guard let after = offseasonTradeFloorRooms(after: proposal) else { return false }
        return after.buyer >= min(0, buyerBefore) && after.seller >= min(0, sellerBefore)
    }

    /// The funding check needs the new rosters, bonus charges and rookie salaries. Depth-chart ranks,
    /// transaction history and the GM's trade calls are only needed when the deal is posted.
    func offseasonTradeFloorRooms(after proposal: TradeProposal) -> (buyer: Int, seller: Int)? {
        guard market?.phase.preparesNextSeason == true else { return nil }
        var after = self
        for (club, partner, sent, received) in [(proposal.buyer, proposal.seller, proposal.offered, proposal.wanted),
                                                (proposal.seller, proposal.buyer, proposal.wanted, proposal.offered)] {
            after.clubs[club] = tradeRoster(club, sending: sent, receiving: received, from: partner)
            for player in clubs[club].players where sent.players.contains(player.id) {
                after.market?.accelerateBonus(for: player.id, from: club)
            }
        }
        after.transferTradePicks(proposal)
        guard let buyer = after.saleFloorRoom(proposal.buyer), let seller = after.saleFloorRoom(proposal.seller) else { return nil }
        return (buyer, seller)
    }
}
