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
    var alignment: (left: Bool, pursuitWide: Bool, rushLeft: Bool)?
    var releasedFront: ScreenReleaseFront?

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

    func helpAfterCatch(_ matchup: PassMatchup, first: Int, yards: Int, block: ScreenBlock,
                        geometry: ThrowGeometry, release: Double, edgeArrival: Double, insideArrival: Double,
                        seed: UInt64) -> (yards: Int, helper: Int)? {
        guard let alignment, let zones = matchup.catchSupport, geometry.airYards + yards < matchup.yardsToGoal else { return nil }
        let held = block.sealed ? pursuit : force
        guard first == held.id else { return nil }
        var candidates = zones.pursuers.filter { $0.defender.id != force.id && $0.defender.id != pursuit.id }
        var field = RandomSource(seed: seed ^ 0x79f61b2421ffb201)
        let side = alignment.left ? -1.0 : 1.0
        let targetWidth = geometry.lateralDistance * side
        if !block.sealed {
            // The second-level defender reads the released escort. A far-side safety still has to cross the field.
            let sideOfPursuit = alignment.pursuitWide ? -side : side
            let width = sideOfPursuit * (4.5 + field.unit() * 6)
            let start = (matchup.shell == .press ? 9.5 : 7.5) + field.unit() * 6
            let read = max(0.75, 1.55 + field.unit() * 0.70 - (pursuit.skills.awareness - 65) * 0.008)
            let reacting = min(1.0, max(0, release - read))
            let sign = targetWidth >= width ? 1.0 : -1.0
            candidates.append(ReceptionPursuer(defender: pursuit, width: width + sign * reacting * reacting * 1.8,
                depth: start - reacting * reacting * 1.8, lateralSpeed: sign * reacting * 3.6,
                depthSpeed: -reacting * 3.6, fromHigh: true))
        }
        if let rush = matchup.rushPersonnel {
            // A rush that is still held at release cannot start in the clear beside the quarterback.
            let rushSide = alignment.rushLeft ? -1.0 : 1.0
            for (player, arrival, width) in [(rush.edge, edgeArrival, 2.5), (rush.inside, insideArrival, 1.2)] where arrival <= release {
                candidates.append(ReceptionPursuer(defender: player, width: width * rushSide,
                    depth: 1.6 - geometry.depthBehindLine, lateralSpeed: -rushSide * 1.5, depthSpeed: -2))
            }
        }
        let support = ReceptionPursuitAssignments(pursuers: candidates, leftReceivers: zones.leftReceivers, backID: zones.backID)
        let flight = geometry.length / max(17, 24.3 + (matchup.quarterback.skills.power - 65) * 0.035)
        return support.finish(receiver: matchup.receiver, primary: held, geometry: geometry, flight: flight,
                              soloYards: yards, leftScreen: alignment.left, seed: seed)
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
        let near = [defense[flank ? 9 : 10].id, defense[flank ? 7 : 8].id]
        var screen = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: kind,
                                alignment: (flank, !near.contains(pursuit.id), nearLeft))
        if backfield, let slot = offense.firstIndex(where: { $0.id == escort.id }),
           let opposite = [2: 3, 3: 2, 5: 1, 6: 0][slot] {
            let rusher = defense[opposite], center = offense[4]
            if rusher.id != edge.id && rusher.id != inside.rusher.id && rusher.id != blitz?.rusher.id {
                let centerFree = center.id != inside.blocker.id && center.id != blitz?.blocker?.id
                let split = slot == 2 || slot == 6 ? 5.2 : 2.6
                screen.releasedFront = ScreenReleaseFront(rusher: rusher, availableCenter: centerFree ? center : nil,
                                                          startingWidth: slot <= 3 ? -split : split)
            }
        }
        return screen
    }
}
