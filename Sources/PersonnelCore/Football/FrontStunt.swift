import Foundation

/// A two-man game between the end and the tackle on the charted side (#310). One rusher crashes across the
/// blocker in front of him and the other loops behind into the lane he left. Absent from older gamebooks.
public struct StuntChart: Codable, Equatable {
    public enum Kind: String, Codable {
        /// The end crashes inside and the tackle loops outside.
        case endTackle = "E-T twist"
        /// The tackle crashes outside and the end loops inside.
        case tackleEnd = "T-E twist"
    }
    public let kind: Kind
    public let looperID, crasherID: Int
    /// The guard and tackle exchanged rushers in time.
    public let pickedUp: Bool
}

struct FrontStunt {
    let chart: StuntChart
    let inside, outside: ProtectionDuel

    /// PFF charting of 2023 and the first five weeks of 2024 found a stunt on about 26% of dropbacks, roughly
    /// half of them an end and tackle exchanging lanes (Surma and Wiley, 2021 tracking). The coordinator calls
    /// that exchange on the charted side around 13.5% of the time, more with an adaptive staff, on long downs and
    /// against blockers his staff reads as slow to pass rushers off. The faster man loops. The blockers' true
    /// awareness decides whether they exchange in time. Picked up, the looper has spent the trip around; missed,
    /// he arrives on a blocker still turned toward the crasher.
    static func call(inside: ProtectionDuel, outside: ProtectionDuel, read: (Athlete) -> Skills,
                     plan: StaffPlan, passingDown: Bool, draw: inout RandomSource) -> FrontStunt? {
        let end = outside.rusher, tackle = inside.rusher
        let front: Set<Position> = [.edge, .dt]
        guard front.contains(end.position), front.contains(tackle.position) else { return nil }
        let readAwareness = (read(inside.blocker).awareness + read(outside.blocker).awareness) / 2
        let suspicion = min(1.6, max(0.5, 1 + (72 - readAwareness) / 25))
        let adaptation = plan.defensiveAdaptation ?? 0.5
        let rate = 0.135 * (0.6 + 0.8 * adaptation) * suspicion * (passingDown ? 1.25 : 0.85)
        guard draw.unit() < rate else { return nil }
        let endLoops = end.skills.speed >= tackle.skills.speed
        let looper = endLoops ? end : tackle
        let awareness = (inside.blocker.skills.awareness + outside.blocker.skills.awareness) / 2
        let pickup = min(0.92, max(0.25, 0.62 + (awareness - 70) * 0.012 - (looper.skills.speed - 75) * 0.006))
        let pickedUp = draw.unit() < pickup
        let tackleSkills = outside.blocker.skills
        var newInside = (protection: inside.protection, rush: end.skills.interiorRush)
        var newOutside = (protection: tackleSkills.edgeProtection(width: tackle.style.vertical,
                                                                  speedAdvantage: tackle.skills.speed - tackle.skills.power),
                          rush: tackle.skills.edgeRush)
        // The crasher attacks a blocker who set for someone else.
        if endLoops { newOutside.rush += 3 } else { newInside.rush += 3 }
        if pickedUp {
            if endLoops { newInside.rush -= 4 } else { newOutside.rush -= 4 }
        } else {
            if endLoops { newInside.protection -= 35 } else { newOutside.protection -= 35 }
        }
        let chart = StuntChart(kind: endLoops ? .tackleEnd : .endTackle, looperID: looper.id,
                               crasherID: endLoops ? tackle.id : end.id, pickedUp: pickedUp)
        return FrontStunt(chart: chart,
                          inside: ProtectionDuel(lane: .interior, blocker: inside.blocker, rusher: end,
                                                 protection: newInside.protection, rush: newInside.rush),
                          outside: ProtectionDuel(lane: .edge, blocker: outside.blocker, rusher: tackle,
                                                  protection: newOutside.protection, rush: newOutside.rush))
    }
}
