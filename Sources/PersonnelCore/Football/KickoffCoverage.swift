import Foundation

/// Who stops a kickoff return (#403). The return's length is already decided. The coverage unit runs its
/// lanes down the field and each man is met by a blocker in his lane. One who sheds his block, or is never
/// blocked, closes on the returner from his lane. A longer return means the returner beat the first men to
/// reach him, so the stop falls to a later one, and on a very long return to the kicker, who stays back.
/// A second man arriving with the tackler shares it.
enum KickoffCoverage {
    struct Stop: Equatable {
        let tacklerID: Int
        let assistID: Int?
    }

    /// When each coverage man reaches the returner's path: lane distance over speed, plus the time a block holds him.
    static func arrivals(returner: Athlete, coverage: [Athlete], blockers: [Athlete], kickerID: Int,
                         draw: inout RandomSource) -> [(player: Athlete, time: Double)] {
        let runners = coverage.filter { $0.id != kickerID }
        let lanes = runners.count
        // The return heads up one lane, chosen by the return team's call.
        let path = (draw.unit() * 2 - 1) * 5
        let wall = blockers.filter { $0.id != returner.id }
        var times: [(Athlete, Double)] = []
        for (index, man) in runners.enumerated() {
            let lane = lanes > 1 ? -5 + 10 * Double(index) / Double(lanes - 1) : 0
            let speed = 7.6 + (man.skills.speed - 65) * 0.035
            var time = (abs(lane - path) * 4.2 + draw.unit() * 3) / speed
            if !wall.isEmpty {
                let blocker = wall[index % wall.count]
                let shed = min(0.85, max(0.10, 0.45 + (man.skills.technique + man.skills.power - blocker.skills.technique - blocker.skills.power) * 0.008))
                if draw.unit() >= shed { time += 0.5 + draw.unit() * 1.2 }
            }
            times.append((man, time))
        }
        if let kicker = coverage.first(where: { $0.id == kickerID }) {
            // He trails the play as the last line, well behind the coverage.
            times.append((kicker, 1.6 + draw.unit() * 1.6))
        }
        return times.sorted { $0.1 == $1.1 ? $0.0.id < $1.0.id : $0.1 < $1.1 }
    }

    static func stop(returner: Athlete, coverage: [Athlete], blockers: [Athlete], kickerID: Int, yards: Int,
                     seed: UInt64) -> Stop? {
        guard !coverage.isEmpty else { return nil }
        var draw = RandomSource(seed: seed ^ 0x6b1f_93c4_2ad8_e705)
        let order = arrivals(returner: returner, coverage: coverage, blockers: blockers, kickerID: kickerID, draw: &draw)
        // Each nine yards beyond an ordinary return is one more man he made miss.
        let beyond = max(0, Double(yards - 22) / 9)
        var beaten = Int(beyond)
        if draw.unit() < beyond - Double(beaten) { beaten += 1 }
        let index = min(order.count - 1, beaten)
        let tackler = order[index]
        let next = order.indices.contains(index + 1) ? order[index + 1] : nil
        let assist = next.flatMap { $0.time - tackler.time < 0.25 ? $0.player.id : nil }
        return Stop(tacklerID: tackler.player.id, assistID: assist)
    }
}
