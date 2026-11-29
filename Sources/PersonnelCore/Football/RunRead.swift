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

        func timingYards(pressed: Bool) -> Double {
            switch self {
            case .penetration: return pressed ? -0.9 : 0
            case .developing: return pressed ? 1.15 : -0.4
            case .open: return pressed ? -0.6 : 0.65
            }
        }
    }
    public let lane: Lane
    public let pressed: Bool
    public var decision: String { pressed ? "Pressed the block" : "Got downhill immediately" }

    init(space: Double, zone: Bool, back: Athlete, draw: Double) {
        if space < 0.20 { lane = .penetration }
        else if space < (zone ? 0.72 : 0.55) { lane = .developing }
        else { lane = .open }
        let recognition = max(0, min(0.26, (back.skills.awareness - 35) * 0.004))
        let pressRate = 0.15 + back.style.patience * 0.65 + (zone ? 0.10 : -0.06)
        pressed = draw < chance(pressRate + (lane == .developing ? recognition : -recognition))
    }

    var timingYards: Double { lane.timingYards(pressed: pressed) }
}
