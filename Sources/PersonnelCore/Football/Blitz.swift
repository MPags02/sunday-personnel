import Foundation

struct BlitzAlignment {
    let width, depth: Double

    static func atSnap(fromSafety: Bool, safetyDown: Bool, draw: inout RandomSource) -> Self {
        if fromSafety {
            let width = 4.8 + (draw.unit() + draw.unit()) * 3.5
            let depth = safetyDown ? 0.65 + draw.unit() * 2.7 : 1.4 + draw.unit() * 4.3
            return Self(width: width, depth: depth)
        }
        // A linebacker showing pressure in a gap is usually closer to the center as well.
        let inGap = draw.unit() < 0.32
        let offset = draw.unit()
        let width = inGap ? offset * 2.8 : offset * (3.8 + draw.unit() * 2.3)
        let depth = inGap ? 0.55 + draw.unit() * 1.2 : 1.75 + draw.unit() * 3.4
        return Self(width: width, depth: depth)
    }

    /// A slot corner shows pressure from over the inside receiver, from press depth to a few yards off.
    static func slot(draw: inout RandomSource) -> Self {
        let width = 4.5 + (draw.unit() + draw.unit()) * 2.2
        let depth = 0.8 + draw.unit() * 4.2
        return Self(width: width, depth: depth)
    }
}

/// A fifth rusher competes with the two line matchups already charted on this pass.
struct Blitz {
    let rusher: Athlete
    let lane: RushLane
    let blocker: Athlete?
    let helperPicksUp: Bool
    let replacement: Int?
    let alignment: BlitzAlignment
    /// The pressure outnumbers the protection to his side by design, so no slide can reach him (#311).
    var overload = false

    /// How often a coordinator's five-man pressure is built to outnumber one side of the protection. NFL charting
    /// has 24.5% of 5+ man rushes bringing six or more (2023 FTN/NGS), the usual way a pressure beats the count.
    static func overloadShare(staff: Coverage) -> Double { staff == .press ? 0.30 : 0.20 }

    var rush: Double { rusher.skills.speed * 0.44 + rusher.skills.technique * 0.34 + rusher.skills.awareness * 0.22 }

    func arrival(draw: Double) -> Double {
        let approach = lane == .interior ? 0.32 : 0.54
        // A designed free rusher goes on the snap. This is his short disguise or creep, added to his path in PassPlay.
        if overload && blocker == nil { return draw * 0.45 }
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
    /// The pressure outnumbered the protection to his side (#311). Older tape does not record it.
    public var overload: Bool?
    /// When the blitzer arrives first, this is the other charted matchup in the same lane.
    public var displaced: RushAssignment?
}

extension Formation {
    /// Only a corner who lined up inside in a nickel or dime front can come from the slot.
    var slotCanBlitz: Bool { personnel.nickel && defense[6].position == .cb }

    func blitz(helper: Athlete?, safetyDown: Bool, overload: Bool = false, duties: inout CoverageDuties,
               draw: inout RandomSource) -> Blitz {
        let nearLeft = tackle.id == offense[2].id
        // The slot call has its own stream so the safety and linebacker draws keep their order.
        var slotCall = RandomSource(seed: draw.state ^ 0x18d5_c0b1_17a5_0e2f)
        let fromSafety = draw.unit() < (safetyDown ? 0.25 : 0.13)
        let linebacker = defense[draw.unit() < 0.5 ? 4 : 5]
        // A nickel corner aligned over the inside receiver is one of the second-level players the
        // coordinator can send. He shares the non-safety pressures with the two players behind the line,
        // but only when the call has not already given him one of the charted coverage reads.
        let readers = [duties.short.id, duties.deep.id, duties.outlet.id]
        let fromSlot = !fromSafety && slotCanBlitz && !readers.contains(defense[6].id) && slotCall.unit() < 1.0 / 3
        let rusher = fromSafety ? defense[9] : fromSlot ? defense[6] : linebacker
        let offEdge = fromSafety || fromSlot
        // The opposite tackle keeps the far edge on every dropback (#20), so the opposite guard slides out to a
        // safety or corner off the edge, as he slides to a gap blitz.
        let blocker = offense[nearLeft ? 5 : 3]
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
        var alignment = BlitzAlignment.atSnap(fromSafety: fromSafety, safetyDown: safetyDown, draw: &draw)
        if fromSlot { alignment = .slot(draw: &slotCall) }
        // An overload leaves the line no one to slide to: only a back kept in can reach him.
        let reached = slides && !overload
        var call = Blitz(rusher: rusher, lane: offEdge ? .edge : .interior, blocker: reached ? blocker : helper,
                         helperPicksUp: !reached && helper != nil, replacement: rotation, alignment: alignment)
        call.overload = overload
        return call
    }
}
