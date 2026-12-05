import Foundation

struct InterceptionRun: Codable, Equatable {
    let fieldedAt: Int
    var returnFrom: Int?
    var attemptedFromEndZone: Bool?
    let finish: Finish
    let pursuerID: Int?
    let returnTenths: Int
    /// Chasers a teammate of the interceptor engaged and held during the return. Earlier tape did not chart blocks.
    var blocks: [Block]?
    /// The final tackler missed an earlier attempt on this return.
    var recoveredToTackle: Bool?

    enum Finish: String, Codable {
        case tackled, sideline, touchdown, touchback, momentum
    }

    struct Block: Codable, Equatable {
        let blockerID, chaserID: Int
    }
}

struct InterceptionPursuit {
    struct Outcome {
        let yards: Int
        var chart: InterceptionRun
        /// The tackle knocked the ball loose. The carrier is the interceptor, so `lost` means the passing team recovered.
        var fumble: ContactFumble? = nil
    }

    struct Chaser {
        let athlete: Athlete
        let forward, across, reaction, topSpeed, acceleration, wrap: Double
        var misses = 0

        func afterMiss(forward x: Double, across y: Double, at time: Double, seed: UInt64) -> Self {
            let recovery = TackleRecovery(athlete, seed: seed, miss: misses + 1)
            let dx = x - forward, dy = y - across
            let gap = hypot(dx, dy)
            // Restart where his reach touched the runner. He has to accelerate again.
            let fraction = max(0, gap - 0.7) / max(0.01, gap)
            return Self(athlete: athlete, forward: forward + fraction * dx, across: across + fraction * dy,
                        reaction: time + recovery.delay, topSpeed: topSpeed, acceleration: acceleration,
                        wrap: recovery.wrap, misses: misses + 1)
        }

        func canReach(forward x: Double, across y: Double, at time: Double) -> Bool {
            let running = max(0, time - reaction)
            guard time >= reaction else { return false }
            let building = min(running, topSpeed / acceleration)
            let reach = 0.5 * acceleration * building * building + topSpeed * (running - building)
            return hypot(x - forward, y - across) <= reach + 0.88
        }

        /// How long after `time` he needs to reach the spot, if he gets there within six seconds.
        func arrival(forward x: Double, across y: Double, after time: Double) -> Double? {
            var at = time
            while at <= time + 6 {
                if canReach(forward: x, across: y, at: at) { return at - time }
                at += 0.05
            }
            return nil
        }
    }

    /// The interceptor's teammates as the pass placed them: the defensive front at the line, and the pass
    /// defenders where they stood at the throw.
    struct Teammates {
        var front: [Athlete] = []
        var coverage: CatchRun?

        /// Each teammate and the seconds after the interception until he can reach a spot on the return,
        /// measured forward from the catch toward the goal the interceptor attacks and across from midfield.
        /// The coverage moves as it does toward a completed catch. The front is still facing the passer when the
        /// ball is picked: a rusher has to recognize the interception, stop his rush and turn before he runs
        /// from the line.
        func escorts(excluding carrier: Int, air: Double) -> [(athlete: Athlete, arrival: (Double, Double) -> Double)] {
            guard let coverage else { return [] }
            var escorts = [(athlete: Athlete, arrival: (Double, Double) -> Double)]()
            for pursuer in coverage.pursuers where pursuer.defender.id != carrier {
                escorts.append((pursuer.defender, { x, y in
                    LooseBall.arrival(.pursuit(pursuer, elapsed: coverage.flight), of: pursuer.defender,
                                      at: FieldPoint(depth: air - x, width: y))
                }))
            }
            let line = FieldPoint(depth: air, width: 0)
            for player in front where player.id != carrier {
                let start = ReceptionPursuer.reaction(player) + RushApproach.stopTime(player)
                escorts.append((player, { x, y in LooseBall.arrival(.run(from: line, delay: start), of: player, at: FieldPoint(depth: x, width: y)) }))
            }
            return escorts
        }
    }

    /// A teammate who gets into a chaser's path before the chaser reaches the interceptor engages him there. He
    /// seals him with the same chance as a screen escort sealing a defender in the open field, and then holds him
    /// as a perimeter blocker holds a defender on a long run (BreakawayPursuit): longer with more power and
    /// technique than the chaser, shorter against an aware one. Then the chaser starts again from where he was
    /// held. A chaser who slips the block keeps going. Each teammate takes on one chaser, and every engagement
    /// has its own draws.
    static func engage(_ chaser: Chaser, toward x: Double, _ y: Double, by time: Double,
                               escorts: [(athlete: Athlete, arrival: (Double, Double) -> Double)],
                               engaged: inout Set<Int>, seed: UInt64) -> (blocker: Athlete, held: Chaser)? {
        let dx = x - chaser.forward, dy = y - chaser.across, path = max(0.01, hypot(dx, dy))
        var at = chaser.reaction
        while at <= time {
            let running = at - chaser.reaction
            let building = min(running, chaser.topSpeed / chaser.acceleration)
            let gone = min(path, 0.5 * chaser.acceleration * building * building + chaser.topSpeed * (running - building))
            let px = chaser.forward + dx * gone / path, py = chaser.across + dy * gone / path
            if let blocker = escorts.first(where: { !engaged.contains($0.athlete.id) && $0.arrival(px, py) <= at })?.athlete {
                engaged.insert(blocker.id)
                let b = blocker.skills, c = chaser.athlete.skills
                var draw = RandomSource(seed: seed ^ 0x5be0cd19137e2179 ^ (UInt64(truncatingIfNeeded: chaser.athlete.id) &* 0x9e3779b97f4a7c15))
                let escort = b.technique * 0.45 + b.speed * 0.30 + b.power * 0.25
                let contain = c.awareness * 0.40 + c.speed * 0.35 + c.technique * 0.25
                guard draw.unit() < chance(0.58 + (escort - contain) * 0.012) else { return nil }
                let sustain = (b.power - c.power) * 0.012 + (b.technique - c.technique) * 0.016
                let hold = max(1.15, 2.40 + sustain + (draw.unit() - 0.5) * 1.25 + (73 - c.awareness) * 0.011)
                return (blocker, Chaser(athlete: chaser.athlete, forward: px, across: py, reaction: at + hold,
                                        topSpeed: chaser.topSpeed, acceleration: chaser.acceleration, wrap: chaser.wrap))
            }
            at += 0.1
        }
        return nil
    }

    /// The tackler can knock the ball loose with the same contact risk as on a completed catch. The loose ball
    /// then moves, can leave the field and can be returned as on any fumble (LooseBall). The interceptor, the
    /// passing team's chasers, whose paths the return tracks, and the teammates the pass placed can reach it.
    /// Those teammates start toward the ball as they do toward a completed catch: the coverage from where it
    /// stood at the throw, the front from the line once it reads the throw. Spots are measured from the yard
    /// line of the tackle, toward the goal the interceptor attacks, and across from the middle of the field.
    /// The pass charts its widths from the snap, which is taken to be the middle of the field here.
    private static func strip(_ carrier: Athlete, by tackler: Chaser, at time: Double, forward: Double, across: Double,
                              gained: Int, spot: Int, momentum: (forward: Double, across: Double), air: Double,
                              chasers: [Chaser], teammates: Teammates, seed: UInt64) -> ContactFumble? {
        var draw = RandomSource(seed: seed ^ 0x3c79ac492ba7b653)
        let leverage = (tackler.athlete.skills.technique - carrier.skills.hands) * 0.012
        guard draw.unit() < 0.011 * min(1.65, max(0.55, 1 + leverage)) else { return nil }
        let draws = LooseBall.Draws(key: draw.next())
        let base = Double(gained)
        let contact = FieldPoint(depth: forward - base, width: across)
        // `defense` marks the carrier's opponents, here the passing team, as it does on any loose ball.
        var pool = [LooseBall.Contender(player: carrier, defense: false, role: .carrier, arrival: 0, approach: .run(from: contact, delay: 0)),
                    LooseBall.Contender(player: tackler.athlete, defense: true, role: .tackler, arrival: 0,
                                        approach: .run(from: contact, delay: 0))]
        func add(_ player: Athlete, defense: Bool, _ role: LooseBall.Role, _ time: @escaping (FieldPoint) -> Double) {
            guard !pool.contains(where: { $0.player.id == player.id }) else { return }
            let arrival = time(contact)
            guard arrival.isFinite else { return }
            pool.append(LooseBall.Contender(player: player, defense: defense, role: role, arrival: arrival, approach: .path(time)))
        }
        for chaser in chasers where chaser.athlete.id != tackler.athlete.id {
            // The updated chase path already includes any recovery time left after a miss.
            add(chaser.athlete, defense: true, chaser.misses > 0 ? .missedTackler : .arrived) { point in
                chaser.arrival(forward: base + point.depth, across: point.width, after: time) ?? .infinity
            }
        }
        if let coverage = teammates.coverage {
            let sinceThrow = coverage.flight + time
            for pursuer in coverage.pursuers where pursuer.defender.id != carrier.id {
                add(pursuer.defender, defense: false, .pursuer) { point in
                    LooseBall.arrival(.pursuit(pursuer, elapsed: sinceThrow), of: pursuer.defender,
                                      at: FieldPoint(depth: air - base - point.depth, width: point.width))
                }
            }
            let line = FieldPoint(depth: air - base, width: 0)
            for player in teammates.front where player.id != carrier.id {
                let start = ReceptionPursuer.reaction(player) - sinceThrow
                add(player, defense: false, .otherRusher) { LooseBall.arrival(.run(from: line, delay: start), of: player, at: $0) }
            }
        }
        return ContactFumble.settle(carrier: carrier, forcer: tackler.athlete, contenders: pool, contact: contact,
                                    momentum: (momentum.forward, momentum.across), spot: spot, draws: draws, snapOffset: 0)
    }

    /// Coordinates are yards towards the intercepting club's opponent and across from midfield.
    /// The intended target starts at the pass. The other players turn from their routes,
    /// the pocket or their actual protection duty when they recognize the change of possession.
    static func run(_ interceptor: Athlete, offense: [Athlete], event: PlayEvent, own: Int,
                    catchSeed: UInt64, chaseSeed: UInt64, screenEscort: Int? = nil,
                    situation: InterceptionSituation? = nil, teammates: Teammates = Teammates()) -> Outcome {
        var catchDraw = RandomSource(seed: catchSeed), pursuit = RandomSource(seed: chaseSeed)
        // A ball tipped at the line is secured where it was touched.
        let air = event.pass?.lineDeflection.map { $0.spot } ?? Double(event.pass?.targetAirYards ?? 0)
        let slot = offense.firstIndex { $0.id == event.targetID } ?? 9
        let side = slot == 7 || slot == 9 ? -1.0 : slot == 8 || slot == 10 ? 1.0 : (catchDraw.unit() < 0.5 ? -1 : 1)
        let nearBoundary = slot == 7 || slot == 8
        let pattern = event.pass?.secondRead?.targeted == true ? event.pass?.secondRead?.verticalPattern : event.pass?.firstVerticalPattern
        let width: Double
        let insideHook = interceptor.position == .lb && pattern != .corner &&
            event.pass?.screen != .perimeter && (event.pass?.target == .outlet || slot == 1 || slot == 9 || slot == 10)
        if insideHook { width = side * (0.8 + 9.5 * catchDraw.unit()) }
        else if pattern == .post { width = side * (1.0 + 10 * catchDraw.unit()) }
        else if pattern == .corner { width = side * (17 + 9.5 * (1 - pow(catchDraw.unit(), 1.45))) }
        else { width = side * (nearBoundary ? 6 + 20.5 * (1 - pow(catchDraw.unit(), 1.35)) : 2 + 15 * catchDraw.unit()) }
        let short = min(1, max(0, (18 - air) / 18))
        // The pass resolver charts where the receiver was when his own marker secured the ball.
        let start = event.pass?.interceptionStart.flatMap { $0.defenderID == interceptor.id ? $0 : nil }
        let undercutDraw = catchDraw.unit()
        let undercut = start?.undercut ?? (event.pass?.catchPointDefenderID != interceptor.id && undercutDraw < 0.32 + short * 0.23)
        let gathering = (undercut ? 0.13 : 0.26) + (undercut ? 0.45 : 0.85) * catchDraw.unit()
        let carryOut = (pattern == .corner || catchDraw.unit() < 0.42) ? 1.4 + 3.4 * catchDraw.unit() : 0
        let cut = min(1, max(0, (interceptor.skills.awareness - 45) / 55))
        let goesOutside = pursuit.unit() < 0.68 - 0.26 * cut * abs(width) / 26.67
        let angle = (goesOutside ? side : -side) * (0.10 + 0.42 * pursuit.unit())
        let reverseTime = pursuit.unit() < 0.055 && !undercut && own > 2 ? 0.40 + 0.46 * pursuit.unit() : 0
        let top = max(5.7, 8.45 + 0.051 * (interceptor.skills.speed - 68))
        let acceleration = max(3.1, 5.15 + 0.035 * (interceptor.skills.power - 68) + 0.020 * (interceptor.skills.speed - 68))
        let initialSpeed = undercut ? (1.1 + 2.4 * catchDraw.unit()) : 0.48 * catchDraw.unit()
        var chasers = [Chaser]()
        for (i, player) in offense.enumerated() {
            let target = player.id == event.targetID
            let x, y, delay: Double
            if target {
                let gap = (undercut ? 1.7 : 0.25) + pow(catchDraw.unit(),1.5) * (undercut ? 5.8 : 4.8)
                let bearing = 2 * Double.pi * catchDraw.unit()
                let wait = catchDraw.unit()
                if let start {
                    // He sees the ball taken in front of him, then has to stop his route before he can chase.
                    let braking = max(3, 4.65 + (player.skills.speed - 68) * 0.032)
                    let sees = 0.12 + 0.13 * min(3, hypot(start.receiverForward, start.receiverAcross))
                    let pace = start.receiverPace
                    x = start.receiverForward - pace * sees - pace * pace / (2 * braking)
                    y = width + (bearing < Double.pi ? 1 : -1) * start.receiverAcross
                    delay = sees + pace / braking
                } else {
                    x = (undercut ? cos(bearing) - 0.45 : cos(bearing)) * gap
                    y = width + sin(bearing) * gap
                    delay = (undercut ? 0.63 : 0.17) + wait * (undercut ? 1.0 : 0.56)
                }
            } else if player.id == screenEscort {
                x = -0.2 - 3.2 * catchDraw.unit()
                y = width - side * (0.5 + 2.4 * catchDraw.unit())
                delay = 0.20 + 0.7 * catchDraw.unit()
            } else if player.id == event.passerID {
                x = air + 4 + 3 * catchDraw.unit()
                y = (catchDraw.unit() - 0.5) * 4
                delay = 0.45 + 1.35 * catchDraw.unit() + (event.pass?.pressured == true ? 0.7 : 0)
            } else if (2...6).contains(i) || event.pass?.pickup?.playerID == player.id {
                x = air + 1.5 - min(5, max(0, air) * 0.2) * catchDraw.unit()
                y = (Double(i) - 4) * 1.55 + (catchDraw.unit() - 0.5) * 2.8
                delay = max(0.25, 0.85 + 1.4 * catchDraw.unit() - max(0, air) * 0.028)
            } else {
                let deep = player.id == event.firstReadID ? event.pass?.lookedDeep :
                    (event.pass?.secondRead?.receiverID == player.id ? event.pass?.secondRead?.deep : nil)
                let routeDepth = deep == true ? 12 + 12 * catchDraw.unit() :
                    (i == 1 ? -2 + 7 * catchDraw.unit() : 3 + 10 * catchDraw.unit())
                x = air - routeDepth
                let sign = i == 7 || i == 9 ? -1.0 : 1.0
                y = sign * ((i == 7 || i == 8) ? 10 + 14 * catchDraw.unit() : 2 + 11 * catchDraw.unit())
                delay = 0.50 + 1.75 * catchDraw.unit()
            }
            let skill = player.skills
            let fromBall = hypot(x, y - width)
            let sight = fromBall < 3 && !target ? min(delay, 0.12 + fromBall * 0.13) : delay
            chasers.append(Chaser(athlete: player, forward: x, across: y,
                reaction: max(0.05, sight + (68 - skill.awareness) * 0.006), topSpeed: max(5.1, 8.45 + (skill.speed - 68) * 0.051),
                acceleration: max(3, 4.65 + (skill.speed - 68) * 0.032), wrap: pursuit.unit()))
        }
        let targetAhead = chasers.contains { $0.athlete.id == event.targetID && $0.forward > 0.5 }
        let backstep = targetAhead ? reverseTime : 0
        var origin = own
        if let situation, own <= 4 {
            let closest = chasers.map { hypot($0.forward, $0.across - width) }.min() ?? 20
            let threats = chasers.filter { $0.forward > 0 && $0.forward < 8 && abs($0.across - width) < 4 }.count
            if own > 0 && !undercut && air >= 12 {
                // A defender running with a vertical route can secure it before his momentum stops.
                // A deliberate reversal after he turns is different and gets no momentum exception.
                let drift = catchDraw.unit() < 0.55 ? 0.4 + 4.1 * catchDraw.unit() : 0
                if drift >= Double(own) { origin = min(0, own - Int(drift.rounded())) }
            }
            if origin <= 0 {
                let leave = situation.bringItOut(interceptor, from: origin, closest: closest,
                    laneThreats: threats, towardsField: initialSpeed, decision: catchDraw.unit())
                if !leave {
                    return Outcome(yards: 0, chart: .init(fieldedAt: own, returnFrom: origin, attemptedFromEndZone: false,
                        finish: own > 0 ? .momentum : .touchback, pursuerID: nil, returnTenths: Int((gathering * 10).rounded())))
                }
            }
        }
        var t = 0.0
        let escorts = teammates.escorts(excluding: interceptor.id, air: air)
        var contested = Set<Int>(), engaged = Set<Int>(), blocks = [InterceptionRun.Block]()
        func result(_ gain: Int, _ finish: InterceptionRun.Finish, _ who: Int?) -> Outcome {
            let deadInEndZone = origin <= 0 && origin + gain <= 0
            return Outcome(yards: deadInEndZone ? 0 : gain,
                chart: .init(fieldedAt: own, returnFrom: origin == own && own > 0 ? nil : origin,
                    attemptedFromEndZone: origin <= 0 ? true : nil,
                    finish: deadInEndZone ? (own > 0 ? .momentum : .touchback) : finish,
                    pursuerID: who, returnTenths: Int((t * 10).rounded()), blocks: blocks.isEmpty ? nil : blocks))
        }
        // He always gains ground after turning upfield, so the run ends at a tackle, sideline or goal line.
        while true {
            let moving = max(0, t - gathering), running = max(0, moving - backstep)
            let building = min(running, (top - initialSpeed) / acceleration)
            let travel = initialSpeed * building + 0.5 * acceleration * building * building + top * (running - building)
            let retreat = min(backstep, moving) * 2.35
            let forward = max(origin > 0 ? Double(1 - origin) : 0, travel / hypot(1, angle) - retreat)
            let across = width + side * carryOut * min(t, gathering) + angle * min(26, travel)
            let yards = min(100 - origin, Int(forward.rounded()))
            if forward >= Double(100 - origin) {
                return result(100 - origin, .touchdown, nil)
            }
            if abs(across) >= 26.67 {
                return result(min(99 - origin, yards), .sideline, nil)
            }
            for index in chasers.indices {
                var chaser = chasers[index]
                guard chaser.canReach(forward: forward, across: across, at: t) else { continue }
                if !escorts.isEmpty, contested.insert(chaser.athlete.id).inserted,
                   let block = engage(chaser, toward: forward, across, by: t, escorts: escorts, engaged: &engaged, seed: chaseSeed) {
                    blocks.append(.init(blockerID: block.blocker.id, chaserID: chaser.athlete.id))
                    chasers[index] = block.held
                    chaser = block.held
                    guard chaser.canReach(forward: forward, across: across, at: t) else { continue }
                }
                let body = chaser.athlete.skills
                let balance = (body.power - interceptor.skills.power) * 0.0038 + (body.awareness - interceptor.skills.awareness) * 0.0018
                let held = (travel < 0.5 ? 0.97 : 0.72) + balance - min(0.12, travel * 0.006)
                if chaser.wrap < max(0.32,min(0.99,held)) {
                    var stopped = result(min(99 - origin, yards), .tackled, chaser.athlete.id)
                    // A ball knocked loose inside the end zone is not resolved here.
                    if stopped.chart.finish == .tackled {
                        stopped.chart.recoveredToTackle = chaser.misses > 0 ? true : nil
                        // His speed and heading along the return when he was hit.
                        let speed = running > 0 ? initialSpeed + acceleration * building : 0
                        let heading = (forward: 1 / hypot(1, angle), across: travel < 26 ? angle : 0)
                        let norm = max(1e-9, hypot(heading.forward, heading.across))
                        let gained = min(99 - origin, yards)
                        stopped.fumble = strip(interceptor, by: chaser, at: t, forward: forward, across: across,
                                               gained: gained, spot: origin + gained,
                                               momentum: (speed * heading.forward / norm, speed * heading.across / norm), air: air,
                                               chasers: chasers, teammates: teammates, seed: chaseSeed)
                    }
                    return stopped
                }
                chasers[index] = chaser.afterMiss(forward: forward, across: across, at: t, seed: chaseSeed)
            }
            t += 0.12
        }
    }
}
