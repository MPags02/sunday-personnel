import Foundation

struct InterceptionRun: Codable, Equatable {
    let fieldedAt: Int
    var returnFrom: Int?
    var attemptedFromEndZone: Bool?
    let finish: Finish
    let pursuerID: Int?
    let returnTenths: Int

    enum Finish: String, Codable {
        case tackled, sideline, touchdown, touchback, momentum
    }
}

struct InterceptionPursuit {
    struct Outcome {
        let yards: Int
        let chart: InterceptionRun
        /// The tackle knocked the ball loose. The carrier is the interceptor, so `lost` means the passing team recovered.
        var fumble: ContactFumble? = nil
    }

    private struct Chaser {
        let athlete: Athlete
        let forward, across, reaction, topSpeed, acceleration, wrap: Double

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

    /// The tackler can knock the ball loose with the same contact risk as on a completed catch.
    /// The interceptor and the passing team's chasers, whose paths the return tracks, can recover it.
    /// The interceptor's teammates are not placed on the return, so none of them can. The ball does not
    /// travel and cannot go out of bounds. Recovery ends the play at the tackle.
    private static func strip(_ carrier: Athlete, by tackler: Chaser, at time: Double, forward: Double, across: Double,
                              chasers: [Chaser], missed: Set<Int>, seed: UInt64) -> ContactFumble? {
        var draw = RandomSource(seed: seed ^ 0x3c79ac492ba7b653)
        let leverage = (tackler.athlete.skills.technique - carrier.skills.hands) * 0.012
        guard draw.unit() < 0.011 * min(1.65, max(0.55, 1 + leverage)) else { return nil }
        let draws = LooseBall.Draws(key: draw.next())
        let getUp = LooseBall.Assumptions().getUp
        // `defense` marks the carrier's opponents, here the passing team, as it does on any loose ball.
        var pool = [LooseBall.Contender(player: carrier, defense: false, role: .carrier, arrival: 0),
                    LooseBall.Contender(player: tackler.athlete, defense: true, role: .tackler, arrival: 0)]
        for chaser in chasers where chaser.athlete.id != tackler.athlete.id {
            guard var arrival = chaser.arrival(forward: forward, across: across, after: time) else { continue }
            let beaten = missed.contains(chaser.athlete.id)
            // He already reached the runner and missed, so he gets up before going after the ball.
            if beaten { arrival += getUp.lowerBound + (getUp.upperBound - getUp.lowerBound) * draws.unit(.getUp, chaser.athlete.id) }
            pool.append(LooseBall.Contender(player: chaser.athlete, defense: true,
                                            role: beaten ? .missedTackler : .arrived, arrival: arrival))
        }
        guard let winner = LooseBall.winner(pool, draws: draws) else { return nil }
        return ContactFumble(carrierID: carrier.id, forcedBy: tackler.athlete.id, recoveredBy: winner.player.id, lost: winner.defense)
    }

    /// Coordinates are yards towards the intercepting club's opponent and across from midfield.
    /// The intended target starts at the pass. The other players turn from their routes,
    /// the pocket or their actual protection duty when they recognize the change of possession.
    static func run(_ interceptor: Athlete, offense: [Athlete], event: PlayEvent, own: Int,
                    catchSeed: UInt64, chaseSeed: UInt64, screenEscort: Int? = nil,
                    situation: InterceptionSituation? = nil) -> Outcome {
        var catchDraw = RandomSource(seed: catchSeed), pursuit = RandomSource(seed: chaseSeed)
        let air = Double(event.pass?.targetAirYards ?? 0)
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
        var t = 0.0, beaten = Set<Int>()
        func result(_ gain: Int, _ finish: InterceptionRun.Finish, _ who: Int?) -> Outcome {
            let deadInEndZone = origin <= 0 && origin + gain <= 0
            return Outcome(yards: deadInEndZone ? 0 : gain,
                chart: .init(fieldedAt: own, returnFrom: origin == own && own > 0 ? nil : origin,
                    attemptedFromEndZone: origin <= 0 ? true : nil,
                    finish: deadInEndZone ? (own > 0 ? .momentum : .touchback) : finish,
                    pursuerID: who, returnTenths: Int((t * 10).rounded())))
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
            for chaser in chasers where !beaten.contains(chaser.athlete.id) {
                guard chaser.canReach(forward: forward, across: across, at: t) else { continue }
                let body = chaser.athlete.skills
                let balance = (body.power - interceptor.skills.power) * 0.0038 + (body.awareness - interceptor.skills.awareness) * 0.0018
                let held = (travel < 0.5 ? 0.97 : 0.72) + balance - min(0.12, travel * 0.006)
                if chaser.wrap < max(0.32,min(0.99,held)) {
                    var stopped = result(min(99 - origin, yards), .tackled, chaser.athlete.id)
                    // A ball knocked loose inside the end zone is not resolved here.
                    if stopped.chart.finish == .tackled {
                        stopped.fumble = strip(interceptor, by: chaser, at: t, forward: forward, across: across,
                                               chasers: chasers, missed: beaten, seed: chaseSeed)
                    }
                    return stopped
                }
                beaten.insert(chaser.athlete.id)
            }
            t += 0.12
        }
    }
}
