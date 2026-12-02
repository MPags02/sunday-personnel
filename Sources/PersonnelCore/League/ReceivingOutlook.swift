import Foundation

/// Competition over the first season of the job. A player's depth rank survives time on injured reserve.
extension GameClub {
    /// An older save may not hold a reserve player's rank. With `missingRank`, the club places him by its own read.
    func depthIncludingReserves(at position: Position, reserves: ReserveLists, missingRank read: ((Athlete) -> Int)? = nil) -> [Athlete] {
        let group = (reserves.injured[id] ?? []).filter { $0.position == position }
        var order = depth(at: position)
        // Historic saves kept each rank at removal. Undo removals in reverse to recover the full chart.
        for player in group.reversed() {
            guard let rank = reserves.returnRank(for: player.id, among: order) else { continue }
            order.insert(player, at: min(order.count, max(0, rank)))
        }
        for player in group.filter({ reserves.depthBeforeInjury?[$0.id] == nil }).sorted(by: { $0.id < $1.id }) {
            let slot: Int
            if let read {
                let own = read(player)
                slot = order.filter { read($0) >= own }.count
            } else { slot = order.count }
            order.insert(player, at: slot)
        }
        return order
    }

    func includingInjuredReserve(_ reserves: ReserveLists?, read: (Athlete) -> Int) -> GameClub {
        guard let reserves, let injured = reserves.injured[id], !injured.isEmpty else { return self }
        let positions = Set(injured.map(\.position))
        var projection = self
        projection.players.removeAll { positions.contains($0.position) }
        for position in Position.allCases where positions.contains(position) {
            let order = withoutActuallyEscaping(read) { depthIncludingReserves(at: position, reserves: reserves, missingRank: $0) }
            projection.players.append(contentsOf: order)
        }
        return projection
    }
}

public struct ReceivingOutlook: Equatable {
    public let quarterbacks, work: String
    public let early, deep: Double
    public let unsettled: Bool
    let support: Double

    public var practice: String {
        if unsettled { return "Open quarterback weeks · receiving projection incomplete" }
        return String(format: "%.1f early · %.1f downfield", early * 100, deep * 100)
    }
    public static let method = "Per 100 base plays · first read on every pass · open route · five blockers vs. four rushers"
    /// The passers and blockers whose skills the outlook reads.
    static let supportPositions: Set<Position> = [.qb, .ot, .og, .c]

    init(_ receiver: Athlete, club: GameClub, weeks: Int = 18) {
        let qbs = club.depth(at: .qb)
        let tackles = club.depth(at: .ot)
        let guards = club.depth(at: .og)
        let centers = club.depth(at: .c)
        let horizon = max(1, weeks)
        let recoveries = (qbs + tackles + guards + centers).map(\.weeksOut).filter { 0 < $0 && $0 < horizon }
        let boundaries = Set(recoveries).sorted() + [horizon]
        var start = 0, early = 0.0, deep = 0.0, open = 0.0
        var passers: [(name: String, weeks: Int)] = []
        for end in boundaries {
            let length = end - start
            let share = Double(length) / Double(horizon)
            let qb = qbs.first { $0.weeksOut <= start }
            let name = qb?.name ?? "Open QB job"
            if passers.last?.name == name { passers[passers.count - 1].weeks += length }
            else { passers.append((name, length)) }
            if let qb {
                // Missing starters are priced at replacement level. Both edges get half the reads.
                let edges = tackles.filter { $0.weeksOut <= start }.prefix(2)
                let inside = guards.filter { $0.weeksOut <= start }.prefix(2)
                let replacement = Skills(power: 50, speed: 50, technique: 50, awareness: 50, hands: 50, stamina: 50)
                let center = centers.first { $0.weeksOut <= start }?.skills ?? replacement
                let vertical = Passing.downfieldShare(qb, attack: club.plan.offense, adjustment: club.plan.verticalReadAdjustment ?? 0)
                let passes = share * club.plan.offense.passRate
                let learning = 9 * (1 - (club.plan.offensiveFamiliarity ?? 1))
                func clock(for protection: Double) -> (start: Double, span: Double) {
                    let start = Passing.rushArrival(protection: protection - learning, rush: 70, draw: 0)
                    return (start, Passing.rushArrival(protection: protection - learning, rush: 70, draw: 1) - start)
                }
                for index in 0..<2 {
                    let tackle = index < edges.count ? edges[index].skills : replacement
                    let guardSkills = index < inside.count ? inside[index].skills : replacement
                    let edge = clock(for: tackle.edgeProtection())
                    let guardTime = clock(for: guardSkills.interiorProtection(alongside: center))
                    let centerTime = clock(for: center.interiorProtection(alongside: guardSkills))
                    func reachable(deep: Bool) -> Double {
                        let release = Passing.releaseTime(qb, window: Passing.routeWindow(receiver, deep: deep, timing: 0.5))
                        var onTime = 0.0
                        // Average four equally likely fronts and integrate over the continuous shared pocket clock.
                        for leverage in [0.125, 0.375, 0.625, 0.875] {
                            func survives(_ interior: (start: Double, span: Double)) -> Double {
                                let clocks = RushClocks(edge: edge.start, inside: interior.start, leverage: leverage)
                                let edgeThreshold = (release - clocks.edge) / edge.span
                                let insideThreshold = (release - clocks.inside) / interior.span
                                return min(1, max(0, 1 - max(edgeThreshold, insideThreshold)))
                            }
                            onTime += (0.75 * survives(guardTime) + 0.25 * survives(centerTime)) / 4
                        }
                        return onTime * chance(Passing.placement(qb, deep: deep, outlet: false) + 0.14)
                    }
                    early += passes * (1 - vertical) * reachable(deep: false) / 2
                    deep += passes * vertical * reachable(deep: true) / 2
                }
            } else { open += share }
            start = end
        }
        quarterbacks = passers.map { passers.count == 1 ? $0.name : "\($0.name) (\($0.weeks) wk)" }.joined(separator: " → ")
        self.early = early
        self.deep = deep
        unsettled = open > 0
        // Compare each route with an ordinary offense: about 30 early and five deep clean balls per 100 base calls.
        // A vertical receiver still values short catches. A possession receiver still gets paid for explosive plays.
        let verticalWeight = 0.2 + 0.6 * receiver.style.vertical
        // Reference yardage weights for each route family, before runs after the catch.
        let shortValue = 7.5 * (1 - verticalWeight), longValue = 22.5 * verticalWeight
        let reference = 0.30 * shortValue + 0.05 * longValue
        let receiving = min(1.65, max(0.45, (early * shortValue + deep * longValue) / reference + 0.55 * open))
        let helps = club.plan.baseProtectionShare
        let blockingShare = receiver.position == .te ? helps * 0.60 : 0
        let blocking = max(0.65, min(1.45, 1 + (receiver.passProtectionHelp - 70) / 65))
        support = receiving * (1 - blockingShare) + blocking * blockingShare
        if blockingShare >= 0.3 && receiver.passProtectionHelp >= receiver.skills.hands {
            work = "Receiving and protection"
        } else {
            work = verticalWeight >= 0.5 ? "Downfield routes" : "Early-window routes"
        }
    }
}
