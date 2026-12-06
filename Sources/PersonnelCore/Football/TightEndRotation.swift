import Foundation

extension AvailableRoster {
    /// The healthy depth chart supplies the opening tight ends (#419). As with receivers, a rested reserve relieves a
    /// starter who is worn past what the drop-off to the reserve is worth, so the lead tight end no longer plays every
    /// snap of a single-tight-end set. The club judges its own players by their true ratings. The human GM's
    /// starting tight ends are never sat: his depth chart is his lineup.
    func tightEnds(for slots: Int, wear: [Int: Double]) -> [Athlete] {
        let group = byPosition[.te] ?? []
        var unit = Array(group.prefix(slots))
        guard group.count > slots, club.plan.gmLineup != true else { return unit }
        let starters = unit
        for relief in group.dropFirst(slots) {
            let rested = wear[relief.id, default: 0]
            var seat: Int?
            var largestExcess = 0.0
            for (index, starter) in starters.enumerated() where unit[index].id == starter.id {
                let fatigue = wear[starter.id, default: 0]
                guard fatigue - rested >= 0.16 else { continue }
                let gap = Double(starter.grade - relief.grade)
                let excess = fatigue - min(0.96, max(0.48, 0.60 + 0.012 * gap))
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
    /// A tight end's work on the snap: a route on a pass, an inline block against the front on a run.
    func tightEndExertion(_ id: Int) -> Double {
        pass != nil || receiverMotion?.receiverID == id ? receiverExertion(id) : 0.27
    }
}
