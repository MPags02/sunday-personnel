import Foundation

/// The line coach's snap plan for the four-man front. Each starting end and tackle has a planned
/// share of the defense's snaps, set by the drop-off to the reserve behind him and by his own
/// conditioning. A starter with a reserve close to him splits the work. A starter far better than
/// his reserve plays nearly every down. The club judges its own players by their true ratings.
struct FrontSnapPlan {
    /// Recent defensive snaps the coach keeps count over, and the fewest he needs before he rotates on count.
    static let window = 12
    static let minimumCount = 6

    static func share(starter: Athlete, relief: Athlete) -> Double {
        let gap = Double(starter.grade - relief.grade)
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
    /// still fresher than his reserve keeps the snap.
    /// Returns the front seats (end, tackle, tackle, end) the rotation fills. A position without a
    /// healthy reserve is left to the ordinary depth chart and its emergency cover.
    func rotatedFront(wear: [Int: Double], load: [Int: Double]) -> [Int: Athlete] {
        var assigned: [Int: Athlete] = [:]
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
                    let gap = Double(starter.grade - relief.grade)
                    let threshold = min(0.96, max(0.48, 0.60 + 0.012 * gap))
                    let worn = fatigue - rested >= 0.16 ? fatigue - threshold : 0
                    let overPlan = (load[starter.id] ?? 0) - FrontSnapPlan.share(starter: starter, relief: relief)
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

    /// On a passing down the linebacker coach puts his best cover linebackers on the field (#422). A reserve
    /// replaces a starter only when he covers clearly better and is fresh, judged by the club's own true ratings.
    /// Returns the linebacker seats it changes. The GM's club plays its depth chart as set.
    func passingDownLinebackers(seats: [Int], wear: [Int: Double]) -> [Int: Athlete] {
        let group = byPosition[.lb] ?? []
        guard !seats.isEmpty, group.count > seats.count else { return [:] }
        func coverage(_ player: Athlete) -> Double {
            let skills = player.skills
            return skills.speed * 0.45 + skills.awareness * 0.30 + skills.technique * 0.25 - 7 * wear[player.id, default: 0]
        }
        let bar = 4.0 - 2 * (club.plan.defensiveAdaptation ?? 0.5)
        var unit = Array(group.prefix(seats.count))
        for relief in group.dropFirst(seats.count)
        where wear[relief.id, default: 0] < rotationThresholds[relief.id, default: 0.85] {
            guard let weakest = unit.indices.min(by: { (coverage(unit[$0]), unit[$0].id) < (coverage(unit[$1]), unit[$1].id) }),
                  coverage(relief) - coverage(unit[weakest]) >= bar else { continue }
            unit[weakest] = relief
        }
        guard unit != Array(group.prefix(seats.count)) else { return [:] }
        return Dictionary(uniqueKeysWithValues: zip(seats, unit))
    }
}
