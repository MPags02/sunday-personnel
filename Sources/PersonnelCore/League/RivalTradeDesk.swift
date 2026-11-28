import Foundation

struct RivalTradeNeed {
    enum Purpose { case cover, upgrade, successor }
    let club: Int
    let position: Position
    let purpose: Purpose
    let priority, minimumGrade: Int
    let reason: String
}

extension Career {
    func rivalTradeNeed(for id: Int) -> RivalTradeNeed? {
        guard let market else { return nil }
        let club = clubs[id]
        let roster = Dictionary(grouping: club.players, by: \.position)
        let injuredReserve = market.reserves?.injured[id] ?? []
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
                let bestReserve = practice.map(\.grade).max() ?? 45
                let reason = "The \(club.name) depth chart has \(healthy.count) healthy \(position.rawValue) for \(jobs) starting \(jobs == 1 ? "job" : "jobs")."
                let absence = absent.count >= missing ? " The medical staff expects \(absent[missing - 1].name) back in \(weeks) weeks." : ""
                needs.append(RivalTradeNeed(club: id, position: position, purpose: .cover, priority: 100 + min(10, weeks) + missing * 3,
                                            minimumGrade: max(57, bestReserve + 4), reason: reason + absence))
                continue
            }
            let starters = Array(healthy.prefix(jobs))
            guard let weakest = starters.min(by: { $0.grade < $1.grade }) else { continue }
            let bench = Array(healthy.dropFirst(jobs)) + practice
            let benchGrade = bench.map(\.grade).max() ?? 45
            if weakest.grade <= 63 && max(benchGrade, absent.map(\.grade).max() ?? 0) < 70 {
                needs.append(RivalTradeNeed(club: id, position: position, purpose: .upgrade, priority: 75 - weakest.grade,
                                            minimumGrade: max(71, benchGrade + 5), reason: "The \(club.name) front office wants a \(position.rawValue) to challenge \(weakest.name) for a starting job."))
            } else if let veteran = starters.first(where: { $0.age >= 30 && market.contracts[$0.id]?.years == 1 && market.extensions[$0.id] == nil }),
                      (bench + absent).allSatisfy({ $0.age > 27 || $0.grade < veteran.grade - 6 }) {
                needs.append(RivalTradeNeed(club: id, position: position, purpose: .successor, priority: 2 + min(7, veteran.age - 30),
                                            minimumGrade: max(66, veteran.grade - 9, bench.filter { $0.age <= 27 }.map(\.grade).max().map { $0 + 4 } ?? 0),
                                            reason: "The \(club.name) front office wants a successor to \(veteran.name), a \(veteran.age)-year-old \(position.rawValue) in his final contract year."))
            }
        }
        return needs.max { $0.priority < $1.priority }
    }

    func rivalOffer(for need: RivalTradeNeed, excluding committed: Set<Int>) -> TradeProposal? {
        guard let market else { return nil }
        let buyer = clubs[need.club]
        let pos = need.position
        let room = signingRoom(market, club: buyer, signing: pos)
        let freeAgents = market.freeAgents.filter { $0.position == pos && $0.weeksOut == 0 && (need.purpose != .successor || $0.age <= 26) }
        let freeCover = freeAgents.filter { evaluation(of: $0, for: buyer.id).estimate <= max(0, room) }
            .map { Evaluation.grade($0, observer: buyer.id) }.max() ?? 40
        let minimum = max(need.minimumGrade, freeCover + (need.purpose == .cover ? 5 : 3))
        var targets: [(club: Int, player: Athlete, score: Int)] = []
        for seller in clubs where seller.id != buyer.id && !committed.contains(seller.id) {
            let healthy = seller.depth(at: pos).filter { $0.weeksOut == 0 }
            let jobs = pos.startingJobs(in: seller.plan)
            guard healthy.count > jobs else { continue }
            let reserves = healthy.dropFirst(jobs)
            let successor = reserves.map(\.grade).max() ?? 0
            for (rank, player) in healthy.enumerated() {
                guard let deal = market.contracts[player.id], deal.years > 0 else { continue }
                let expiring = deal.years == 1 && market.extensions[player.id] == nil
                guard rank >= jobs || (expiring && successor >= player.grade - 3) else { continue }
                if need.purpose == .successor && (player.age > 26 || expiring) { continue }
                let observed = Evaluation.grade(player, observer: buyer.id)
                guard observed >= minimum else { continue }
                let salaryWeight = min(15, 5 * deal.current / max(750, pos.starterSalary))
                let score = observed - salaryWeight + (need.purpose == .successor ? min(4, deal.years) : 0)
                targets.append((seller.id, player, score))
            }
        }
        let shortlist = targets.sorted { $0.score == $1.score ? $0.player.id < $1.player.id : $0.score > $1.score }.prefix(8)
        guard !shortlist.isEmpty else { return nil }
        var expendable: [Athlete] = []
        for other in Position.allCases where other != pos {
            let healthy = buyer.depth(at: other).filter { $0.weeksOut == 0 }
            expendable += healthy.dropFirst(other.startingJobs(in: buyer.plan)).filter { (market.contracts[$0.id]?.years ?? 0) > 0 }
        }
        expendable.sort { $0.grade == $1.grade ? $0.id < $1.id : $0.grade < $1.grade }
        var packages: [TradeAssets] = buyer.players.count < 53 ? [TradeAssets()] : []
        packages += expendable.prefix(3).map { TradeAssets(players: [$0.id]) }
        let fixtures = schedule.filter { $0.played && $0.week <= 18 && $0.includes(buyer.id) }
        let wins = fixtures.filter { $0.winner == buyer.id }.count
        let contending = fixtures.count >= 4 ? wins * 5 >= fixtures.count * 3 : offices[buyer.id].targetWins >= 10
        let rights = availablePicks(buyer.id).filter { need.purpose != .cover || $0.round >= (contending ? 3 : 5) }
        var picks: [(right: PickRight, cost: Double)] = rights.map { ($0, expectedPickValue($0)) }
        picks.sort { $0.cost == $1.cost ? $0.right.id < $1.right.id : $0.cost < $1.cost }
        for target in shortlist {
            let wanted = TradeAssets(players: [target.player.id])
            guard let ask = try? tradeValue(wanted, from: target.club, for: target.club),
                  let value = try? tradeValue(wanted, from: target.club, for: buyer.id) else { continue }
            let premium = need.purpose == .cover ? (contending ? 0.22 : 0.10) : 0.08
            let budget = max(750, value) + Double(pos.starterSalary) * premium
            for var offered in packages {
                guard let theirValue = try? tradeValue(offered, from: buyer.id, for: target.club),
                      let ourCost = try? tradeValue(offered, from: buyer.id, for: buyer.id) else { continue }
                var cost = ourCost
                if offered.empty || theirValue < ask * 1.05 {
                    guard let pick = picks.first(where: { theirValue + $0.cost >= ask * 1.05 }) else { continue }
                    offered.picks.append(pick.right.id)
                    cost += pick.cost
                }
                guard cost <= budget else { continue }
                var proposal = TradeProposal(id: 0, buyer: buyer.id, seller: target.club, offered: offered, wanted: wanted, year: year, week: week)
                guard (try? assess(proposal))?.acceptable == true else { continue }
                proposal.reason = need.reason
                return proposal
            }
        }
        return nil
    }
}
