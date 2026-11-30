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

extension PlayEvent {
    func receiverExertion(_ id: Int) -> Double {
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
