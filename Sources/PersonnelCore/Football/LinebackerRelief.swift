import Foundation

extension AvailableRoster {
    /// A rival can give one underneath coverage assignment to a clearly better, fresh reserve.
    func passingDownLinebackers(for slots: [Position], wear: [Int: Double]) -> [Int: Athlete] {
        let seats = slots.indices.filter { slots[$0] == .lb }
        let depth = byPosition[.lb] ?? []
        guard club.plan.gmLineup != true, !seats.isEmpty, depth.count > seats.count else { return [:] }

        func coverage(_ player: Athlete) -> Double {
            let skills = player.skills
            return 0.45 * skills.speed + 0.30 * skills.awareness + 0.25 * skills.technique - 7 * wear[player.id, default: 0]
        }

        var starters = Array(depth.prefix(seats.count))
        let bar = 4 - 2 * (club.plan.defensiveAdaptation ?? 0.5)
        guard let weakest = starters.indices.min(by: { coverage(starters[$0]) < coverage(starters[$1]) }),
              let reserve = depth.dropFirst(seats.count)
                .filter({ wear[$0.id, default: 0] < rotationThresholds[$0.id, default: 0.85] })
                .max(by: { coverage($0) < coverage($1) }),
              coverage(reserve) - coverage(starters[weakest]) >= bar else { return [:] }

        starters[weakest] = reserve
        return Dictionary(uniqueKeysWithValues: zip(seats, starters))
    }

    /// Give one linebacker a breather when the staff can replace his current assignment.
    /// The current game plan still determines how many of the linebackers line up.
    func linebackerRelief(for slots: [Position], wear: [Int: Double], load: [Int: Double]) -> [Int: Athlete] {
        let seats = slots.indices.filter { slots[$0] == .lb }
        let depth = byPosition[.lb] ?? []
        guard club.plan.gmLineup != true, !load.isEmpty, depth.count > seats.count else { return [:] }
        let starters = Array(depth.prefix(seats.count))
        let reserves = depth.dropFirst(seats.count).prefix(2)
        var best: (index: Int, player: Athlete, need: Double)?
        for (index, starter) in starters.enumerated() {
            let fatigue = wear[starter.id, default: 0]
            for reserve in reserves {
                let rest = wear[reserve.id, default: 0]
                guard fatigue - rest >= 0.10 else { continue }
                let gap = max(0, Double(starter.grade - reserve.grade))
                // Keep the primary fit caller on the field longer. A backup close to the starter can take a
                // regular share. Bigger drop-offs justify relief only after a long stint on the field.
                let lead = index == 0 ? 0.17 : 0.10
                let share = min(0.98, max(0.60, FrontSnapPlan.share(starter: starter, relief: reserve) + lead))
                let overShare = load[starter.id, default: 0] - share
                let tired = fatigue - max(0.55, 0.63 + 0.014 * gap)
                let freshness = min(0.55, fatigue - rest) * 0.13
                let usedRecently = load[reserve.id, default: 0] * 0.24
                let need = max(tired, overShare) + freshness - usedRecently
                guard need > 0, need > (best?.need ?? 0) else { continue }
                best = (index, reserve, need)
            }
        }
        guard let best else { return [:] }
        var group = starters
        group[best.index] = best.player
        return Dictionary(uniqueKeysWithValues: zip(seats, group))
    }
}
