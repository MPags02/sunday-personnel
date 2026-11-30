import Foundation

public enum ScreenKind: String, Codable {
    case back = "Running back screen"
    case tightEnd = "Tight end screen"
    case perimeter = "Perimeter screen"

    func targetDepth(draw: Double) -> Int {
        self == .back ? -7 + Int(draw * 8) : -4 + Int(draw * 6)
    }

    func window(receiver: Athlete, depth: Int, timing: Double) -> Double {
        let release: Double
        switch self {
        case .back: release = 2.48
        case .tightEnd: release = 2.33
        case .perimeter: release = 1.40
        }
        let approach = 0.043 * Double(depth + 2) - (receiver.skills.technique - 65) * 0.004
        let variation = (timing - 0.5) * 1.10 + 1.26 * (pow(timing, 4) - 0.0625)
        return max(0.85, release + approach + variation)
    }
}

public struct ScreenBlock: Codable, Equatable {
    public let blockerID, defenderID: Int
    public let sealed: Bool
}

struct ScreenPass {
    let blocker, force, pursuit: Athlete
    let kind: ScreenKind

    func block(receiver: Athlete, seed: UInt64) -> ScreenBlock {
        let escort = blocker.skills.technique * 0.45 + blocker.skills.speed * 0.30 + blocker.skills.power * 0.25
        let contain = force.skills.awareness * 0.40 + force.skills.speed * 0.35 + force.skills.technique * 0.25
        var draw = RandomSource(seed: seed ^ 0xf74e978a73c49120)
        let angle = (receiver.skills.speed - force.skills.speed) * 0.002
        return ScreenBlock(blockerID: blocker.id, defenderID: force.id,
                           sealed: draw.unit() < chance(0.58 + (escort - contain) * 0.012 + angle))
    }

    func runAfterCatch(receiver: Athlete, air: Int, sealed: Bool, seed: UInt64) -> (yards: Int, tackler: Int?) {
        var draw = RandomSource(seed: seed ^ 0xafdac074c8e93251)
        if !sealed {
            let recognition = chance(0.29 + (force.skills.awareness - blocker.skills.technique) * 0.009)
            if draw.unit() < recognition { return (Int(draw.unit() * 3), force.id) }
        }
        let defender = sealed ? pursuit : force
        // The next defender has to close from the secondary if the escort turns the edge.
        let forceDepth = sealed ? 3 + draw.unit() * 9 : draw.unit() * 5
        let downhill = (defender.skills.speed - receiver.skills.speed) * 0.055
        let approach = max(0, Int((forceDepth - Double(air) - downhill).rounded()))
        let escape = chance(0.085 + (receiver.skills.speed - defender.skills.speed) * 0.003
                            + (receiver.skills.power - defender.skills.technique) * 0.0015)
        if draw.unit() < escape { return (approach + 3 + Int(pow(draw.unit(), 2) * 31), nil) }
        return (approach, defender.id)
    }
}

extension Formation {
    func screen(for attack: Attack, outlet: Athlete, duties: CoverageDuties, inside: ProtectionDuel,
                blitz: Blitz?, draw: inout RandomSource) -> ScreenPass? {
        let backfield = backReadAlignment == .backfield
        let frequency: Double
        switch attack {
        case .quick: frequency = 0.15
        case .spread: frequency = 0.13
        case .zone: frequency = 0.10
        case .protected: frequency = 0.07
        }
        let fit = min(1.35, max(0.65, 1 + (target.skills.speed - 65) / 95))
        guard draw.unit() < (backfield ? 0.34 : frequency) * fit else { return nil }
        let nearLeft = tackle.id == offense[2].id
        let eligible = backfield ? [nearLeft ? 5 : 3, 4, nearLeft ? 6 : 2] :
            (target.id == offense[7].id || target.id == offense[9].id ? [9,7,10,8] : [10,8,9,7])
        let reserved = [target.id, outlet.id, tackle.id, inside.blocker.id, blitz?.blocker?.id]
        guard let escort = eligible.map({ offense[$0] }).first(where: { !reserved.contains($0.id) }) else { return nil }
        let flank = target.id == offense[7].id || target.id == offense[9].id || (backfield && !nearLeft)
        let force = [flank ? 7 : 8,6,flank ? 9 : 10,4,5].map { defense[$0] }.first {
            $0.id != duties.short.id && $0.id != blitz?.rusher.id
        }!
        let pursuit = [10,9,8,7].map { defense[$0] }.first {
            $0.id != force.id && $0.id != blitz?.rusher.id && $0.id != duties.short.id
        }!
        let kind: ScreenKind = backfield ? .back : target.position == .te ? .tightEnd : .perimeter
        return ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: kind)
    }
}
