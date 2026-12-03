import Foundation

public struct PuntPlacement: Codable, Equatable {
    public enum Aim: String, Codable {
        case distance = "Distance", sideline = "Sideline", avoidReturn = "Away from the returner", protectLead = "Protect the lead"
    }
    public let aim: Aim
    public let outOfBounds: Bool
    public let avoidedReturnerID: Int?

    /// `returnerSpeed` is the kicking staff's read of the returner. Without one, it sees him as he is.
    static func flight(punter: Athlete, returner: Athlete, returnerSpeed: Double? = nil, gunnerSpeed: Double, recentReturns: Double,
                       distance: Int, spot: Int, directional: Bool, protectingLead: Bool, seed: UInt64) -> (chart: Self, exit: Int?, room: Double) {
        var draw = RandomSource(seed: seed ^ 0xb068a48d370156e1)
        // Film of a weak returner counts too: the staff can kick to him instead of away from him (#258).
        let danger = ((returnerSpeed ?? returner.skills.speed) - gunnerSpeed - 12) * 0.010 + recentReturns * 0.025
        let aim: Aim
        if protectingLead && draw.unit() < 0.52 { aim = .protectLead }
        else if draw.unit() < min(0.48, max(0, danger)) { aim = .avoidReturn }
        else if draw.unit() < (directional ? 0.74 : 0.20) + (spot >= 40 ? 0.03 : 0) { aim = .sideline }
        else { aim = .distance }

        // A directional kick can land inbounds. A miss wide crosses short of its intended depth.
        let confidence = min(1, max(0, (punter.skills.technique - 60) / 30))
        let target: Double
        switch aim {
        case .protectLead, .avoidReturn: target = -1.4
        case .sideline: target = 6.9 - 2.4 * confidence
        case .distance: target = 12 + 8 * draw.unit()
        }
        let spread = max(7, 13.3 - (punter.skills.technique - 65) * 0.10)
        let room = target + (draw.unit() + draw.unit() - 1) * spread
        let hashToBoundary = 23.6 + draw.unit() * 3.1
        var exit: Int?
        if room < 0 {
            // Gross punting yards begin at the line of scrimmage. The kick leaves the foot behind it.
            let portion = hashToBoundary / (hashToBoundary - room)
            let gross = max(1, Int(((Double(distance) + 13) * portion - 13).rounded()))
            if spot + gross < 100 { exit = gross }
        }
        return (Self(aim: aim, outOfBounds: exit != nil, avoidedReturnerID: aim == .avoidReturn ? returner.id : nil), exit, room)
    }
}

public struct PuntPlacementLine: Codable, Equatable {
    public var charted = 0, outOfBounds = 0

    mutating func add(_ other: Self) {
        charted += other.charted
        outOfBounds += other.outOfBounds
    }
}
