import Foundation

public struct RushPressure: Codable, Equatable {
    public let rusherID: Int
    public let arrival: Double
}

/// A charted duel counts once for each participant. Older film credited only the first threat.
public struct RushPressureSample: Codable, Equatable {
    public private(set) var rushes = 0, joined = 0, passBlocks = 0, additionalAllowed = 0

    mutating func record(rushing: Bool, additional: Bool) {
        if rushing {
            rushes += 1
            if additional { joined += 1 }
        } else {
            passBlocks += 1
            if additional { additionalAllowed += 1 }
        }
    }

    mutating func add(_ other: Self) {
        rushes += other.rushes
        joined += other.joined
        passBlocks += other.passBlocks
        additionalAllowed += other.additionalAllowed
    }
}

extension PassMatchup {
    /// The first pressure remains the QB's decision event. Another named duel may reach the
    /// passer before the ball leaves or the tackle begins. A contain lane left behind by
    /// an escaping quarterback cannot earn a second pressure at the old pocket landmark.
    func additionalPressures(first: Int?, edge: Double, inside: Double, extra: Double, until end: Double,
                             sackFinish: SackFinish? = nil, pair: InteriorPassFront.Result? = nil,
                             edges: EdgePassFront.Result? = nil) -> [RushPressure]? {
        guard let front = rushPersonnel, let first else { return nil }
        var arrivals: [RushPressure] = []
        func consider(_ id: Int, _ clock: Double) {
            let threat = max(0.65, clock)
            // A shared finisher can still affect the QB while the first defender is securing him.
            let cutoff = id == sackFinish?.sharedID ? (sackFinish?.sharedContact ?? end) : end
            guard id != first, threat <= cutoff, !arrivals.contains(where: { $0.rusherID == id }) else { return }
            arrivals.append(RushPressure(rusherID: id, arrival: threat))
        }
        consider(edges?.first.rusher.id ?? front.edge.id, edge)
        if let edges { consider(edges.other.rusher.id, edges.otherArrival) }
        if interiorRush != nil { consider(pair?.first.rusher.id ?? front.inside.id, inside) }
        if let pair { consider(pair.other.rusher.id, pair.otherArrival) }
        if let blitz { consider(blitz.rusher.id, extra) }
        return arrivals.isEmpty ? nil : arrivals.sorted { ($0.arrival, $0.rusherID) < ($1.arrival, $1.rusherID) }
    }
}

extension PlayEvent {
    var additionalPressureParticipants: [RushPressure] {
        guard let pass, pass.pressured, let extra = pass.additionalPressures else { return [] }
        let named = [pass.otherRush?.rusherID, pass.otherInterior?.rusherID, pass.otherEdge?.rusherID,
                     pass.blitz?.rusherID, pass.blitz?.displaced?.rusherID]
        return extra.filter { $0.rusherID != rusherID && named.contains($0.rusherID) && defensiveUnit.contains($0.rusherID) }
    }
}

extension FilmCounts {
    var firstPressuresAllowed: Int { pressuresAllowed - (rushPressureSample?.additionalAllowed ?? 0) }
}

extension PlayerLine {
    var firstPressures: Int { pressures - (film?.rushPressureSample?.joined ?? 0) }
}
