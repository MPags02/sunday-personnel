import Foundation

/// The blocking a back sees on his first read and the choice he makes at the mesh.
public struct RunRead: Codable, Equatable {
    public enum Lane: Int, Codable, CaseIterable {
        case penetration, developing, open

        public var label: String {
            switch self {
            case .penetration: return "Early penetration"
            case .developing: return "Block developing"
            case .open: return "Crease open"
            }
        }

        func pressRate(zone: Bool, patience: Double, awareness: Double) -> Double {
            let recognition = max(0, min(0.26, (awareness - 35) * 0.004))
            return chance(0.15 + patience * 0.65 + (zone ? 0.10 : -0.06)
                          + (self == .developing ? recognition : -recognition))
        }

        // Ordinary gains already include an average back's first read on this block.
        func timingYards(pressed: Bool, zone: Bool) -> Double {
            let swing: Double
            switch self {
            case .penetration: swing = -0.9
            case .developing: swing = 1.55
            case .open: swing = -1.25
            }
            let neutral = pressRate(zone: zone, patience: 0.5, awareness: 65)
            return ((pressed ? 1 : 0) - neutral) * swing
        }
    }
    public let lane: Lane
    public let pressed: Bool
    public struct Contact: Codable, Equatable {
        public let defenderID: Int
        public let escaped: Bool
    }
    public internal(set) var firstContact: Contact?
    public var decision: String { pressed ? "Pressed the block" : "Got downhill immediately" }

    init(space: Double, zone: Bool, back: Athlete, draw: Double) {
        if space < 0.20 { lane = .penetration }
        else if space < (zone ? 0.72 : 0.55) { lane = .developing }
        else { lane = .open }
        pressed = draw < lane.pressRate(zone: zone, patience: back.style.patience, awareness: back.skills.awareness)
    }

    func timingYards(zone: Bool) -> Double { lane.timingYards(pressed: pressed, zone: zone) }
}
