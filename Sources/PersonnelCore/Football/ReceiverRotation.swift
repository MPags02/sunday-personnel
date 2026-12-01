import Foundation

extension AvailableRoster {
    /// The healthy depth chart supplies the opening receivers. Relief replaces one assignment without shifting the other receivers across the formation.
    func receivers(for slots: Int, wear: [Int: Double]) -> [Athlete] {
        let group = byPosition[.wr] ?? []
        var unit = Array(group.prefix(slots))
        guard group.count > slots else { return unit }
        let starters = unit
        for relief in group.dropFirst(slots) {
            let rested = wear[relief.id, default: 0]
            var seat: Int?
            var largestExcess = 0.0
            for (index, starter) in starters.enumerated() where unit[index].id == starter.id {
                let fatigue = wear[starter.id, default: 0]
                guard fatigue - rested >= 0.16 else { continue }
                let gap = Double(starter.grade - relief.grade)
                let threshold = min(0.96, max(0.48, 0.60 + 0.012 * gap))
                let excess = fatigue - threshold
                if excess > largestExcess {
                    largestExcess = excess
                    seat = index
                }
            }
            if let seat { unit[seat] = relief }
        }
        return unit
    }
}

struct ReceiverDeployment {
    let first, second, third: Double
    private var total: Double { first + second + third }

    init(first outsideFirst: Athlete, second outsideSecond: Athlete, third inside: Athlete,
         plan: StaffPlan, expectedCorners: [Athlete] = []) {
        let insideUse: Double
        switch plan.offense {
        case .quick: insideUse = 0.40
        case .spread: insideUse = 0.38
        case .zone: insideUse = 0.33
        case .protected: insideUse = 0.24
        }
        func insideFit(_ player: Athlete) -> Double {
            let skills = player.skills
            let speedCost = plan.offense == .spread ? 0.24 : 0.35
            let skill = (skills.technique - skills.speed) * speedCost + (skills.awareness - skills.technique) * 0.19
            return skill + (0.5 - player.style.vertical) * (plan.offense == .spread ? 3 : 7)
        }
        let insideScore = insideFit(inside)
        let adapt = plan.adaptation ?? 0.5
        func weight(_ wideout: Athlete, boundary: Int, base: Double) -> Double {
            var matchup = 0.0
            if expectedCorners.count >= 3 {
                // The opposing depth chart is known before the snap. The defense can
                // still exchange assignments or disguise its coverage afterwards.
                let wide = expectedCorners[boundary].skills, nickel = expectedCorners[2].skills
                let cover = (wide.speed + wide.technique - nickel.awareness - nickel.technique) / 2
                let value = cover * Double(wideout.grade - inside.grade) / 55
                matchup = min(4, max(-4, value)) * adapt
            }
            let fit = min(2.4, max(-2.4, (insideFit(wideout) - insideScore + matchup) / 8))
            return insideUse * base * (0.85 + 0.30 * adapt) * exp(fit)
        }
        first = weight(outsideFirst, boundary: 0, base: 0.55)
        second = weight(outsideSecond, boundary: 1, base: 0.45)
        third = 1 - insideUse
    }

    func slotShare(at rank: Int) -> Double {
        (rank == 0 ? first : rank == 1 ? second : third) / total
    }

    func slotRank(draw: Double) -> Int {
        let point = draw * (third + first + second)
        if point < third { return 2 }
        return point < third + first ? 0 : 1
    }
}

extension StaffPlan {
    var twoTightEndRate: Double { offense == .protected ? 0.66 : 0.19 }
}

extension AvailableRoster {
    func alignReceivers(_ unit: [Athlete], against opponent: AvailableRoster, seed: UInt64) -> [Athlete] {
        guard unit[7].position == .wr, unit[8].position == .wr, unit[10].position == .wr else { return unit }
        let deployment = ReceiverDeployment(first: unit[7], second: unit[8], third: unit[10],
                                            plan: club.plan, expectedCorners: opponent.byPosition[.cb] ?? [])
        var call = RandomSource(seed: seed ^ 0xdc07e95a5f63298b)
        let slot = deployment.slotRank(draw: call.unit())
        guard slot != 2 else { return unit }
        var formation = unit
        formation.swapAt(7 + slot, 10)
        return formation
    }
}

extension PlayEvent {
    func receiverExertion(_ id: Int) -> Double {
        if let motion = receiverMotion, motion.receiverID == id {
            return motion.handoff ? 0.43 + min(0.18, Double(max(0, yards)) * 0.006) : 0.28
        }
        guard let pass else { return 0.21 }
        // A long-developing play takes more out of every receiver who releases.
        let time = min(1, max(0, (pass.actionTime - 1.2) / 2))
        var work = 0.24 + time * 0.085
        if firstReadID == id && pass.lookedDeep {
            work += 0.16 * min(1, pass.actionTime / max(0.1, pass.routeTime))
        } else if let second = pass.secondRead, second.receiverID == id && second.deep {
            work += 0.16 * min(1, pass.actionTime / max(0.1, second.readyTime))
        }
        if kind == .completion && targetID == id, let air = pass.targetAirYards {
            work += min(0.18, Double(max(0, yards - air)) * 0.008)
        }
        return work
    }
}
