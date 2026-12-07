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
    /// The screen goes to the offense's left.
    var left = false
    /// The defensive linemen, who rushed and were let through. Absent in older fixtures.
    var front: [ScreenFrontRusher] = []
    /// Other blockers who lead the screen after the escort: linemen who release, and receivers on the
    /// screen side. Absent in older fixtures.
    var lead: [ScreenLead] = []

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

    /// The defender credited with ending a run that stopped short of the goal: the chaser, who is the next defender to
    /// reach the receiver, and whether he was there in time. Only the credit is decided here.
    func tackler(after run: Run, receiver: Athlete, air: Int, release: Double, flight: Double, shell: Coverage, seed: UInt64,
                 yardsToGoal: Int? = nil) -> (defender: Athlete, reached: Bool)? {
        guard let path = chase(after: run, release: release, shell: shell, seed: seed, yardsToGoal: yardsToGoal) else { return nil }
        let reached = finisher(after: run, receiver: receiver, air: air, release: release, flight: flight, shell: shell,
                               seed: seed, yardsToGoal: yardsToGoal) != nil
        return (path.defender, reached)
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
        return landmark(of: chaser, release: release, shell: shell, spot: &spot, yardsToGoal: yardsToGoal)
    }

    /// A chaser's landmark at the throw. Width is measured from the receiver's lane, inside negative.
    private func landmark(of chaser: ScreenChaser, release: Double, shell: Coverage, spot: inout RandomSource,
                          yardsToGoal: Int?) -> ReceptionPursuer {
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

    /// The first tackler held the receiver and brought him down at the spot the run already fixed.
    /// A second defender is credited only if he can physically reach the receiver before he is down:
    /// the next defenders in the pursuit order from their landmarks, free underneath defenders from
    /// their zones, the linemen who were let through and must turn around, and a force player sealed
    /// by the escort, who cannot move until the block ends. The spot, the yards and the first tackler
    /// never change. `underneath` is in the field frame: width from the ball, the offense's left negative.
    func helper(primary: Athlete, receiver: Athlete, yardsAfterCatch: Int, sealed: Bool, geometry: ThrowGeometry,
                release: Double, flight: Double, shell: Coverage, underneath: [ReceptionPursuer], seed: UInt64,
                yardsToGoal: Int? = nil) -> (id: Int, shared: Bool)? {
        guard yardsAfterCatch > 0 else { return nil }
        var draw = RandomSource(seed: seed ^ 0x3d6a9e51c2b8f417)
        guard let held = ReceptionHelpAssignments.held(receiver: receiver, primary: primary, flight: flight,
                                                       yardsAfterCatch: yardsAfterCatch, catchPace: nil, path: &draw) else { return nil }
        let side = left ? -1.0 : 1.0
        let lane = geometry.lateralDistance
        var candidates = [ReceptionPursuer]()
        // A blocker holds a defender longer the better he blocks and the worse the defender gets off it.
        func holding(_ blocker: Athlete, on defender: Athlete, _ draw: Double) -> Double {
            let grade = blocker.skills.technique * 0.45 + blocker.skills.speed * 0.30 + blocker.skills.power * 0.25
            let contain = defender.skills.awareness * 0.40 + defender.skills.speed * 0.35 + defender.skills.technique * 0.25
            return max(0.2, 1.8 + (grade - contain) * 0.025 + (draw - 0.5) * 1.2)
        }
        let hold = holding(blocker, on: force, draw.unit())
        let sealedSpot = ReceptionPursuer(defender: force, width: -(1 + 2 * draw.unit()), depth: 0.5 + 3 * draw.unit(),
                                          since: flight + hold)
        if sealed { candidates.append(sealedSpot.atReceiver(width: lane, sign: side)) }
        // Every chaser draws his spot, so one player's exclusion never moves another.
        for chaser in chasers {
            let spot = landmark(of: chaser, release: release, shell: shell, spot: &draw, yardsToGoal: yardsToGoal)
            if chaser.player.id != force.id { candidates.append(spot.atReceiver(width: lane, sign: side)) }
        }
        // A lineman let through on a screen is near the quarterback, still rushing him: he has to stop
        // and turn before he can chase the ball.
        let rush = max(0, min(2, release - 0.25))
        let rushDepth = min(max(0.5, geometry.depthBehindLine - 0.8), 0.5 + rush * rush * 1.25)
        for rusher in front {
            let turn = max(0.15, 0.30 + (70 - rusher.player.skills.awareness) * 0.006 + 0.40 * draw.unit())
            let squeeze = 0.45 + 0.35 * draw.unit()
            candidates.append(ReceptionPursuer(defender: rusher.player, width: rusher.width * squeeze, depth: -rushDepth,
                                               depthSpeed: -(3.0 + 2.0 * draw.unit()), since: turn))
        }
        let named = Set(candidates.map(\.defender.id))
        candidates += underneath.filter { !named.contains($0.defender.id) && $0.defender.id != force.id }
        // Each lead blocker picks up the nearest second-level defender still free. He has to get there
        // first: until he does the defender is free, and once he does the defender cannot leave the
        // block to help until it ends, as the force cannot leave the escort.
        let catchWidth = lane * side, catchDepth = Double(geometry.airYards)
        let linemen = Set(front.map(\.player.id))
        var blocked = Set([force.id, primary.id])
        for blocker in lead {
            let shed = draw.unit()
            // Linemen on a back screen invite the rush first. On a quick screen they release at the snap.
            let start = blocker.lineman ? (kind == .back ? 0.48 + 0.50 * draw.unit() : 0.15 + 0.30 * draw.unit()) : 0.05
            let free = candidates.indices.filter { !blocked.contains(candidates[$0].defender.id)
                && !linemen.contains(candidates[$0].defender.id) }
            guard let nearest = free.min(by: {
                hypot(candidates[$0].width - catchWidth, candidates[$0].depth - catchDepth)
                    < hypot(candidates[$1].width - catchWidth, candidates[$1].depth - catchDepth)
            }) else { continue }
            let defender = candidates[nearest]
            blocked.insert(defender.defender.id)
            let from = blocker.lineman ? blocker.width : catchWidth + side * blocker.width
            let travel = hypot(defender.width - from, defender.depth) / OpenFieldChase.topSpeed(blocker.player) + 0.3
            let engaged = start + travel - release
            var before = defender
            before.until = engaged
            candidates[nearest] = before
            candidates.append(ReceptionPursuer(defender: defender.defender, width: defender.width, depth: defender.depth,
                fromHigh: defender.fromHigh,
                since: max(defender.since, engaged + holding(blocker.player, on: defender.defender, shed))))
        }
        return ReceptionHelpAssignments.earliest(of: candidates, primary: primary, held: held, width: lane * side,
                                                 depth: Double(geometry.airYards))
    }
}

/// A blocker who leads a screen. Width is described where the screen is built.
struct ScreenLead {
    let player: Athlete
    let width: Double
    let lineman: Bool
}

/// A defensive lineman on a screen, and where he lined up across the field from the ball.
struct ScreenFrontRusher {
    let player: Athlete
    let width: Double
}

extension Formation {
    func screen(for attack: Attack, outlet: Athlete, duties: CoverageDuties, inside: ProtectionDuel,
                blitz: Blitz?, mustReachSticks: Bool = false, draw: inout RandomSource) -> ScreenPass? {
        let backfield = backReadAlignment == .backfield
        let frequency: Double
        switch attack {
        case .quick: frequency = 0.15
        case .spread: frequency = 0.13
        case .zone: frequency = 0.10
        case .protected: frequency = 0.07
        }
        let fit = min(1.35, max(0.65, 1 + (target.skills.speed - 65) / 95))
        // On third and medium a throw behind the line rarely gets the first down, so the caller saves the screen.
        // NFL 2021-25: 8-10% of third-and-3-to-9 throws are behind the line, against 21% on first and ten.
        let sticks = mustReachSticks ? 0.4 : 1
        guard draw.unit() < (backfield ? 0.34 : frequency) * fit * sticks else { return nil }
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
        screen.left = flank
        // The rest of the screen side leads too. With the ball caught behind the line, the guards and center
        // not in a protection duel release to the second level, and receivers on the screen side block.
        // A lineman's width is his alignment from the ball, the offense's left negative. A receiver's is
        // how far outside the catch lane he starts.
        let free = { (player: Athlete) in !reserved.contains(player.id) && player.id != escort.id }
        let receivers = backfield ? [] : eligible.filter { ($0 % 2 == 1) == flank }.map { offense[$0] }.filter(free)
        let linemen = [nearLeft ? 5 : 3, 4, nearLeft ? 6 : 2].filter { free(offense[$0]) }
        screen.lead = receivers.map { ScreenLead(player: $0, width: 3, lineman: false) }
            + linemen.map { ScreenLead(player: offense[$0], width: [2: -5.2, 3: -2.6, 4: 0, 5: 2.6, 6: 5.2][$0]!, lineman: true) }
        // The linemen line up across from the tackles and guards. Slots 2 and 3 are on the offense's left.
        screen.front = [(0, 5.2), (1, 2.6), (2, -2.6), (3, -5.2)].map { ScreenFrontRusher(player: defense[$0], width: $1) }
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

