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
                // The play caller sees the opposing corners through his staff's film read.
                let wide = plan.opponentRead?[expectedCorners[boundary].id] ?? expectedCorners[boundary].skills
                let nickel = plan.opponentRead?[expectedCorners[2].id] ?? expectedCorners[2].skills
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
    /// The play caller's usual share of two-tight-end personnel on an ordinary down.
    var twoTightEndRate: Double { offense == .protected ? 0.66 : 0.19 }

    /// The play caller sends in personnel before the call, knowing the down, distance,
    /// field position, clock and score. His adaptability sets how far he moves from his usual group.
    /// The run/pass call for the personnel on the field. A second tight end replaces a receiver, and he is about as much
    /// a receiver as his own hands, awareness and speed make him beside his blocking. Unless the system keeps its tight
    /// ends in to protect anyway, the heavier group leans toward the run and the three-receiver group toward the pass,
    /// keeping the situation's overall pass rate across the coach's usual personnel mix.
    func personnelPassRate(_ rate: Double, heavy: Bool, heavyShare: Double, ends: [Athlete]) -> Double {
        guard ends.count >= 2, heavyShare > 0, heavyShare < 1, rate > 0, rate < 1 else { return rate }
        func receiving(_ end: Athlete) -> Double {
            let catching = end.skills.hands * 0.5 + end.skills.awareness * 0.3 + end.skills.speed * 0.2
            return catching / max(1, catching + end.passProtectionHelp)
        }
        let light = 3 + receiving(ends[0])
        let twoEnds = 2 + receiving(ends[0]) + receiving(ends[1])
        let ratio = 1 - (1 - baseProtectionShare) * (1 - twoEnds / light)
        let mix = heavyShare * ratio + (1 - heavyShare)
        return min(0.97, max(0.03, rate * (heavy ? ratio : 1) / mix))
    }

    func twoTightEndRate(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int, spot: Int) -> Double {
        let usual = twoTightEndRate
        let response = 0.70 + 0.60 * (adaptation ?? 0.5)
        let heavier = usual + (1 - usual) * min(1, 0.30 * response)
        // Inside the five the field is compressed whatever the clock says.
        if spot >= 95 { return heavier }
        let hurry = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
        if hurry || (down >= 3 && distance >= 4) {
            // A third receiver spreads the field for a conversion or a quick drive.
            let spread = hurry || distance >= 7 ? 0.62 : 0.38
            return usual * max(0, 1 - spread * response)
        }
        if distance <= 2 { return heavier }
        if quarter >= 4 && margin > 0 && seconds <= 300 {
            // A second blocker helps run the clock with the lead.
            return usual + (1 - usual) * min(1, 0.18 * response)
        }
        return usual
    }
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

/// Series rotation (#358). Receivers coaches give a starting wideout or the lead tight end a series off to keep
/// him fresh, and the closer his backup is to him, the more often the backup gets that series. Fatigue relief
/// within a series still works as before. A club judges its own players by their true grades.
enum SeriesRotation {
    /// The share of series a starter sits when his backup is as good as he is.
    static let reach = 0.22
    /// The grade gap at which a starter sits only a quarter as often.
    static let span = 30.0

    static func restShare(gap: Int) -> Double {
        reach * max(0.25, min(1, 1 - Double(gap) / span))
    }
}

extension AvailableRoster {
    /// The starters who sit this series: at most one of the three starting wideouts, and the lead tight end.
    /// The club compares only its own players, so it uses their true grades (#237). A lineup the human GM set
    /// keeps every starter in, though the draws are still taken so the stream stays the same.
    func seriesRest(draw: inout RandomSource, gmLineup: Bool = false) -> Set<Int> {
        var rest = Set<Int>()
        let wideouts = byPosition[.wr] ?? []
        let receiverDraw = draw.unit(), endDraw = draw.unit()
        if wideouts.count > 3 {
            var point = receiverDraw
            for starter in wideouts.prefix(3) {
                point -= SeriesRotation.restShare(gap: starter.grade - wideouts[3].grade)
                if point < 0 { rest.insert(starter.id); break }
            }
        }
        let ends = byPosition[.te] ?? []
        if ends.count > 1, endDraw < SeriesRotation.restShare(gap: ends[0].grade - ends[1].grade) {
            rest.insert(ends[0].id)
        }
        return gmLineup ? [] : rest
    }
}
