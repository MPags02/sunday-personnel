import Foundation

struct UpgradeReserve {
    let player: Athlete
    let savings: Int
    /// Grade points of expected work lost, scaled to the position's starting salary.
    let cost, samePositionCost: Double
}

extension Career {
    func surplusForStartingUpgrade(club: GameClub, ledger: LeagueMarket,
                                  assessment: (Athlete) -> Valuation) -> [UpgradeReserve] {
        guard let active = try? AvailableRoster(club) else { return [] }
        let returners = [active.returner(for: .kickoff).id, active.returner(for: .punt).id]
        // Four games of prior club work keep one September game from setting a reserve's role for the year.
        let recent = teamStatistics?[club.id] ?? [:]
        func load(_ p: Athlete) -> (unit: Double, special: Double) {
            let prior = priorSeasons(p.id).last { $0.year == year - 1 }
            let previous = prior?.splits?[club.id] ?? (prior?.club == club.id ? prior?.line : nil)
            let unit = Double(recent[p.id]?.positionSnaps(at: p.position) ?? 0)
                + Double(previous?.positionSnaps(at: p.position) ?? 0) * 4 / 17
            let teams = Double(recent[p.id]?.specialSnaps ?? 0) + Double(previous?.specialSnaps ?? 0) * 4 / 17
            return (unit, teams)
        }
        let work = Dictionary(uniqueKeysWithValues: club.players.map { ($0.id, load($0)) })
        let starterWork = max(1, work.values.map(\.unit).max() ?? 1)
        var reserves: [UpgradeReserve] = []
        for pos in Position.allCases {
            let healthy = club.depth(at: pos).filter { $0.weeksOut == 0 }
            let starters = pos.startingJobs(in: club.plan)
            guard healthy.count > max(pos.minimumRosterDepth, starters + 1) else { continue }
            let displacedStarter = healthy.prefix(starters).map { assessment($0).projectedGrade }.min() ?? 0
            let depth = Array(healthy.dropFirst(starters))
            for (rank, p) in depth.enumerated() where !returners.contains(p.id) {
                guard canReleaseReserve(p, club: club, ledger: ledger), let deal = ledger.contracts[p.id],
                      let cover = depth.dropFirst(rank + 1).first ?? depth.last(where: { $0.id != p.id }) else { continue }
                let savings = deal.current - (deal.releaseCharges.first ?? 0)
                guard savings > 0 else { continue }
                let value = assessment(p)
                let coverGrade = assessment(cover).projectedGrade
                let gap = max(0, value.projectedGrade - coverGrade)
                // Losing the first backup requires a credible next player for an injury at this position.
                if rank == 0 && gap >= 6 { continue }
                let duty = work[p.id]!, next = work[cover.id]!
                let contribution = max(value.expectedRole, min(1, (duty.unit + duty.special) / starterWork))
                let teamsGap = max(0, duty.special - next.special) / starterWork
                let youngControl = p.age <= 25 ? min(3, deal.years - 1) : 0
                let scale = sqrt(Double(pos.starterSalary) / 14_500)
                let otherWork = 6 * teamsGap + Double(youngControl)
                let cost = (gap * contribution + otherWork) * scale
                // When the signing plays here, today's starter can also cover this reserve's snaps.
                let sameGap = max(0, value.projectedGrade - max(coverGrade, displacedStarter))
                let samePositionCost = (sameGap * contribution + otherWork) * scale
                reserves.append(UpgradeReserve(player: p, savings: savings, cost: cost, samePositionCost: samePositionCost))
            }
        }
        return reserves.sorted { $0.cost == $1.cost ? $0.player.id < $1.player.id : $0.cost < $1.cost }
    }
}
