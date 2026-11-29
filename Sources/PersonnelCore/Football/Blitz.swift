import Foundation

/// A fifth rusher competes with the two line matchups already charted on this pass.
struct Blitz {
    let rusher: Athlete
    let lane: RushLane
    let blocker: Athlete?
    let helperPicksUp: Bool
    let replacement: Int?

    var rush: Double { rusher.skills.speed * 0.44 + rusher.skills.technique * 0.34 + rusher.skills.awareness * 0.22 }

    func arrival(draw: Double) -> Double {
        let approach = lane == .interior ? 0.32 : 0.54
        guard let blocker, !helperPicksUp else {
            return 1.35 + approach + draw * 1.65 - (rush - 65) * 0.012
        }
        let stance = blocker.skills.technique * 0.45 + blocker.skills.awareness * 0.35 + blocker.skills.power * 0.20
        return Passing.rushArrival(protection: stance, rush: rush, draw: draw) + approach
    }
}

public struct BlitzChart: Codable, Equatable {
    public let rusherID: Int
    public let blockerID: Int?
    public let lane: RushLane
    public let rotationID: Int?
    public let helperPicksUp, arrivedFirst: Bool
    /// When the blitzer arrives first, this is the other charted matchup in the same lane.
    public var displaced: RushAssignment?
}

extension Formation {
    func blitz(helper: Athlete?, safetyDown: Bool, duties: inout CoverageDuties, draw: inout RandomSource) -> Blitz {
        let nearLeft = tackle.id == offense[2].id
        let fromSafety = draw.unit() < (safetyDown ? 0.25 : 0.13)
        let rusher = fromSafety ? defense[9] : defense[draw.unit() < 0.5 ? 4 : 5]
        // The opposite tackle can fan to a safety. The opposite guard can slide to a gap blitz.
        let blocker = fromSafety ? offense[nearLeft ? 6 : 2] : offense[nearLeft ? 5 : 3]
        let identify = 0.72 + (offense[4].skills.awareness - 65) * 0.006
            + (passer.skills.awareness - 65) * 0.004 + (blocker.skills.awareness - 65) * 0.003
            - (rusher.skills.awareness - 65) * 0.004
        let slides = draw.unit() < chance(identify)
        var rotation: Int?
        let assigned = [duties.short.id, duties.deep.id, duties.outlet.id]
        if assigned.contains(rusher.id) {
            let order = duties.deep.id == rusher.id ? [10,9,7,8,6,5,4] : [5,4,6,9,10,7,8]
            // Seven coverage slots leave a replacement for the maximum three assigned reads and box safety.
            let cover = order.map { defense[$0] }.first {
                !assigned.contains($0.id) && (!safetyDown || $0.id != defense[9].id)
            }!
            if duties.short.id == rusher.id { duties.short = cover }
            if duties.deep.id == rusher.id { duties.deep = cover }
            if duties.outlet.id == rusher.id { duties.outlet = cover }
            duties.rotatingID = cover.id
            rotation = cover.id
        }
        return Blitz(rusher: rusher, lane: fromSafety ? .edge : .interior, blocker: slides ? blocker : helper,
                     helperPicksUp: !slides && helper != nil, replacement: rotation)
    }
}
