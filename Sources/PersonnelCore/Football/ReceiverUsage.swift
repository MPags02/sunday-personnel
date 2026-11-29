import Foundation

public extension Tendencies {
    var routePreference: String {
        if vertical >= 0.65 { return "Pushes routes downfield" }
        if vertical <= 0.35 { return "Favors underneath breaks" }
        return "Mixes short and vertical breaks"
    }
}

public struct ReceivingDepth: Codable, Equatable {
    public private(set) var targets = 0, catches = 0
    public private(set) var deepTargets = 0, deepCatches = 0

    mutating func record(airYards: Int, caught: Bool) {
        targets += 1
        if caught { catches += 1 }
        if airYards >= 20 {
            deepTargets += 1
            if caught { deepCatches += 1 }
        }
    }

    mutating func add(_ other: Self) {
        targets += other.targets
        catches += other.catches
        deepTargets += other.deepTargets
        deepCatches += other.deepCatches
    }
}

public extension PlayerLine {
    var receivingDepthSummary: String? {
        guard targets > 0 else { return nil }
        guard let depth = film?.receivingDepth, depth.targets > 0 else {
            return "\(targets) \(targets == 1 ? "target" : "targets") uncharted"
        }
        let underneath = "Under 20 air yd \(depth.catches - depth.deepCatches)/\(depth.targets - depth.deepTargets)"
        let deep = "20+ air yd \(depth.deepCatches)/\(depth.deepTargets)"
        let uncharted = targets - depth.targets
        return "\(underneath) · \(deep)" + (uncharted > 0 ? " · \(uncharted) uncharted" : "")
    }
}

public struct ReceiverOutletSample: Codable, Equatable {
    public internal(set) var chartedTargets = 0, outlets = 0, catches = 0

    mutating func add(_ other: Self) {
        chartedTargets += other.chartedTargets
        outlets += other.outlets
        catches += other.catches
    }
}
