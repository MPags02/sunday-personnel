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
    func additionalPressures(first: Int?, edge: Double, inside: Double, extra: Double, far: Double = .infinity,
                             second: Double = .infinity, until end: Double,
                             sackFinish: SackFinish? = nil) -> [RushPressure]? {
        guard let front = rushPersonnel, let first else { return nil }
        var arrivals: [RushPressure] = []
        func consider(_ id: Int, _ clock: Double) {
            let threat = max(0.65, clock)
            // A shared finisher can still affect the QB while the first defender is securing him.
            let cutoff = id == sackFinish?.sharedID ? (sackFinish?.sharedContact ?? end) : end
            guard id != first, threat <= cutoff, !arrivals.contains(where: { $0.rusherID == id }) else { return }
            arrivals.append(RushPressure(rusherID: id, arrival: threat))
        }
        consider(front.edge.id, edge)
        if interiorRush != nil { consider(front.inside.id, inside) }
        if let blitz { consider(blitz.rusher.id, extra) }
        if let farEdge, far.isFinite { consider(farEdge.rusher.id, far) }
        if let secondInterior, second.isFinite { consider(secondInterior.rusher.id, second) }
        return arrivals.isEmpty ? nil : arrivals.sorted { ($0.arrival, $0.rusherID) < ($1.arrival, $1.rusherID) }
    }
}

extension PlayEvent {
    /// The rusher the charts credit with the first pressure: the first within reach of the passer.
    /// Older tape credits the first to come free.
    var chartedPressureRusherID: Int? {
        guard let pass, pass.chartedPressure else { return nil }
        // From #446 the first free rusher who forced the play is credited; #242's tape credits the first within reach.
        if pass.forcedPressure != nil { return rusherID }
        return pass.proximity?.rusherID ?? rusherID
    }

    /// That rusher's charted duel, with the blocker charged for the pressure. A free blitzer has none.
    var chartedPressureDuel: (blockerID: Int?, rusherID: Int)? {
        guard let pass, let first = chartedPressureRusherID else { return nil }
        if first == rusherID { return (blockerID, first) }
        if let duel = [pass.otherRush, pass.oppositeEdge, pass.oppositeInterior, pass.blitz?.displaced].compactMap({ $0 }).first(where: { $0.rusherID == first }) {
            return (duel.blockerID, first)
        }
        if let blitz = pass.blitz, blitz.rusherID == first { return (blitz.blockerID, first) }
        return nil
    }

    var additionalPressureParticipants: [RushPressure] {
        guard let pass, pass.chartedPressure, let extra = pass.additionalPressures else { return [] }
        let first = chartedPressureRusherID
        let named = [rusherID, pass.otherRush?.rusherID, pass.blitz?.rusherID, pass.blitz?.displaced?.rusherID,
                     pass.oppositeEdge?.rusherID, pass.oppositeInterior?.rusherID]
        return extra.filter { $0.rusherID != first && named.contains($0.rusherID) && defensiveUnit.contains($0.rusherID) }
    }
}

extension FilmCounts {
    var firstPressuresAllowed: Int { pressuresAllowed - (rushPressureSample?.additionalAllowed ?? 0) }
}

extension PlayerLine {
    var firstPressures: Int { pressures - (film?.rushPressureSample?.joined ?? 0) }
}
