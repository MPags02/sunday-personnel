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

/// A defender who can chase a screen after the first one is beaten. His landmark at the throw
/// depends on whether he started deep and on which side of the formation.
struct ScreenChaser {
    let player: Athlete
    let deep, sameSide: Bool
}

struct ScreenPass {
    let blocker, force, pursuit: Athlete
    let kind: ScreenKind
    /// In pursuit order: the pursuit defender, then the next secondary player. Absent in older fixtures.
    var chasers: [ScreenChaser] = []
    /// On a back screen, the defender across from the lineman who released. Absent in older fixtures.
    var releasedFront: ScreenReleaseFront? = nil

    struct Run {
        let yards: Int
        let tackler: Int?
        /// The first defender, when the receiver ran through him.
        var beaten: Athlete? = nil
        var firstContact = 0
    }

    func block(receiver: Athlete, seed: UInt64) -> ScreenBlock {
        let escort = blocker.skills.technique * 0.45 + blocker.skills.speed * 0.30 + blocker.skills.power * 0.25
        let contain = force.skills.awareness * 0.40 + force.skills.speed * 0.35 + force.skills.technique * 0.25
        var draw = RandomSource(seed: seed ^ 0xf74e978a73c49120)
        let angle = (receiver.skills.speed - force.skills.speed) * 0.002
        return ScreenBlock(blockerID: blocker.id, defenderID: force.id,
                           sealed: draw.unit() < chance(0.58 + (escort - contain) * 0.012 + angle))
    }

    func runAfterCatch(receiver: Athlete, air: Int, sealed: Bool, seed: UInt64) -> Run {
        var draw = RandomSource(seed: seed ^ 0xafdac074c8e93251)
        if !sealed {
            let recognition = chance(0.29 + (force.skills.awareness - blocker.skills.technique) * 0.009)
            if draw.unit() < recognition { return Run(yards: Int(draw.unit() * 3), tackler: force.id) }
        }
        let defender = sealed ? pursuit : force
        // The next defender has to close from the secondary if the escort turns the edge.
        let forceDepth = sealed ? 3 + draw.unit() * 9 : draw.unit() * 5
        let downhill = (defender.skills.speed - receiver.skills.speed) * 0.055
        let approach = max(0, Int((forceDepth - Double(air) - downhill).rounded()))
        let escape = chance(0.085 + (receiver.skills.speed - defender.skills.speed) * 0.003
                            + (receiver.skills.power - defender.skills.technique) * 0.0015)
        if draw.unit() < escape {
            return Run(yards: approach + 3 + Int(pow(draw.unit(), 2) * 31), tackler: nil, beaten: defender, firstContact: approach)
        }
        return Run(yards: approach, tackler: defender.id)
    }

    /// On a back screen, the defender across from the released lineman can beat the original tackler
    /// to a held back. A back who ran through the original tackler was never held, so nobody takes it.
    func recovery(after run: Run, receiver: Athlete, sealed: Bool, geometry: ThrowGeometry, release: Double,
                  flight: Double, seed: UInt64) -> (yards: Int, chart: ScreenRecovery)? {
        let original = sealed ? pursuit : force
        guard run.tackler == original.id, let releasedFront else { return nil }
        return releasedFront.reaches(receiver, before: original, soloYards: run.yards, escort: blocker,
                                     geometry: geometry, release: release, flight: flight, seed: seed)
    }

    /// The receiver ran through the first defender. The next defender in the pursuit order chases
    /// from his landmark at the throw. He finishes the play only if he can physically reach the spot
    /// where the run ended by the time the receiver gets there. The run itself is unchanged.
    func finisher(after run: Run, receiver: Athlete, air: Int, release: Double, flight: Double,
                  shell: Coverage, seed: UInt64, yardsToGoal: Int? = nil) -> Athlete? {
        guard let path = chase(after: run, release: release, shell: shell, seed: seed, yardsToGoal: yardsToGoal) else { return nil }
        let atFinish = flight + OpenFieldChase.runTime(receiver: receiver, firstContact: run.firstContact,
                                                      yardsAfterCatch: run.yards)
        let end = Double(air + run.yards)
        return path.distanceAtArrival(width: 0, depth: end, flight: atFinish) <= 1 ? path.defender : nil
    }

    /// The next defender after the beaten one, from his landmark at the throw. Width is measured
    /// from the receiver's lane.
    func chase(after run: Run, release: Double, shell: Coverage, seed: UInt64, yardsToGoal: Int? = nil) -> ReceptionPursuer? {
        guard let beaten = run.beaten else { return nil }
        // A sealed force is still engaged with the escort, and the beaten player is behind the runner.
        guard let chaser = chasers.first(where: { $0.player.id != beaten.id && $0.player.id != force.id }) else { return nil }
        var spot = RandomSource(seed: seed ^ 0x5c1d2e8f40b7a693)
        let startingDepth: Double, dropSpeed: Double, across: Double
        if chaser.deep {
            startingDepth = (shell == .press ? 10.5 : 7.5) + spot.unit() * 8.5
            dropSpeed = 0.35 + 4 * spot.unit()
            across = chaser.sameSide ? 1.3 + spot.unit() * 21 : 11.5 + spot.unit() * 12
        } else {
            startingDepth = (shell == .press ? 1.0 : 4.5) + spot.unit() * 4
            dropSpeed = 0.35 + 1.5 * spot.unit()
            across = chaser.sameSide ? spot.unit() * 6 : 24 + spot.unit() * 14
        }
        return OpenFieldChase.startSpot(chaser.player, width: -across, startingDepth: startingDepth, dropSpeed: dropSpeed,
                                        release: release, yardsToGoal: yardsToGoal, fromHigh: chaser.deep)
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
        // Continue the same pursuit order past the pursuit defender. Left-side slots are 7 and 9.
        let chasers = [10,9,8,7].filter {
            let id = defense[$0].id
            return id != force.id && id != blitz?.rusher.id && id != duties.short.id
        }.prefix(2).map { ScreenChaser(player: defense[$0], deep: $0 >= 9, sameSide: ($0 % 2 == 1) == flank) }
        let kind: ScreenKind = backfield ? .back : target.position == .te ? .tightEnd : .perimeter
        var screen = ScreenPass(blocker: escort, force: force, pursuit: pursuit, kind: kind, chasers: Array(chasers))
        // The defender across from a releasing guard or tackle is no longer blocked. One already in a
        // rush duel or blitzing is accounted for elsewhere. A center releasing leaves nobody uncovered.
        if backfield, let slot = offense.firstIndex(where: { $0.id == escort.id }),
           let opposite = [2: 3, 3: 2, 5: 1, 6: 0][slot] {
            let rusher = defense[opposite], center = offense[4]
            if rusher.id != edge.id && rusher.id != inside.rusher.id && rusher.id != blitz?.rusher.id {
                let centerFree = center.id != inside.blocker.id && center.id != blitz?.blocker?.id
                let split = slot == 2 || slot == 6 ? 5.2 : 2.6
                screen.releasedFront = ScreenReleaseFront(rusher: rusher, availableCenter: centerFree ? center : nil,
                                                          startingWidth: slot <= 3 ? -split : split, left: flank)
            }
        }
        return screen
    }
}
