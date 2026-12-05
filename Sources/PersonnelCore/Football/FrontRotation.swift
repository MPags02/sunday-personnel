import Foundation

/// The line coach's snap plan for the four-man front. Each starting end and tackle has a planned
/// share of the defense's snaps, set by the drop-off to the reserve behind him and by his own
/// conditioning. A starter with a reserve close to him splits the work. A starter far better than
/// his reserve plays nearly every down. The club judges its own players by their true ratings.
/// On the human GM's club the depth chart is the drop-off: the coach rotates by depth order and
/// conditioning only, as if every starter had the league's usual drop-off to his reserve (#423).
struct FrontSnapPlan {
    /// Recent defensive snaps the coach keeps count over, and the fewest he needs before he rotates on count.
    static let window = 12
    static let minimumCount = 6

    /// The median drop-off from a rival's starting end or tackle to the first reserve behind him.
    static func depthOrderGap(at position: Position) -> Double { position == .dt ? 9.5 : 8 }

    /// The drop-off the coach plans around: the true grade gap, or on the GM's club his depth order.
    static func gap(starter: Athlete, relief: Athlete, depthOrder: Bool) -> Double {
        depthOrder ? depthOrderGap(at: starter.position) : Double(starter.grade - relief.grade)
    }

    static func share(starter: Athlete, relief: Athlete, depthOrder: Bool = false) -> Double {
        let gap = gap(starter: starter, relief: relief, depthOrder: depthOrder)
        let conditioning = (starter.skills.stamina - 65) * 0.004
        return min(0.95, max(0.45, 0.55 + 0.02 * gap + conditioning))
    }

    /// Each front player's share of the club's recent defensive snaps, from the game's own record.
    static func recentLoad(defending club: Int, in events: ArraySlice<PlayEvent>) -> [Int: Double] {
        var counted = 0, snaps: [Int: Int] = [:]
        for event in events.reversed() where event.offenseID != club && event.defensiveUnit.count == 11
            && event.personnel != nil {
            for id in event.defensiveUnit[0...3] { snaps[id, default: 0] += 1 }
            counted += 1
            if counted == window { break }
        }
        guard counted >= minimumCount else { return [:] }
        return snaps.mapValues { Double($0) / Double(counted) }
    }
}

extension AvailableRoster {
    /// A reserve end or tackle relieves the starter he backs up when that starter is over his
    /// snap plan or worn past what the drop-off to the reserve is worth. A starter who is
    /// still fresher than his reserve keeps the snap. On the human GM's club the reserves come in
    /// by his depth order and the plan ignores their grades, so his chosen starter keeps the larger share.
    /// Returns the front seats (end, tackle, tackle, end) the rotation fills. A position without a
    /// healthy reserve is left to the ordinary depth chart and its emergency cover.
    func rotatedFront(wear: [Int: Double], load: [Int: Double]) -> [Int: Athlete] {
        var assigned: [Int: Athlete] = [:]
        let depthOrder = club.plan.gmLineup == true
        for (position, seats) in [(Position.edge, [0, 3]), (Position.dt, [1, 2])] {
            let group = byPosition[position] ?? []
            guard group.count > seats.count else { continue }
            let starters = Array(group.prefix(seats.count))
            var unit = starters
            for relief in group.dropFirst(seats.count) {
                let rested = wear[relief.id, default: 0]
                var seat: Int?
                var largestExcess = 0.0
                for (index, starter) in starters.enumerated() where unit[index].id == starter.id {
                    let fatigue = wear[starter.id, default: 0]
                    guard fatigue >= rested else { continue }
                    let gap = FrontSnapPlan.gap(starter: starter, relief: relief, depthOrder: depthOrder)
                    let threshold = min(0.96, max(0.48, 0.60 + 0.012 * gap))
                    let worn = fatigue - rested >= 0.16 ? fatigue - threshold : 0
                    let overPlan = (load[starter.id] ?? 0)
                        - FrontSnapPlan.share(starter: starter, relief: relief, depthOrder: depthOrder)
                    let excess = max(worn, overPlan)
                    if excess > largestExcess {
                        largestExcess = excess
                        seat = index
                    }
                }
                if let seat { unit[seat] = relief }
            }
            for (index, seat) in seats.enumerated() { assigned[seat] = unit[index] }
        }
        return assigned
    }
}
