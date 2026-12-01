import Foundation

struct InterceptionRun: Codable, Equatable {
    let fieldedAt: Int
    let finish: Finish
    let pursuerID: Int?
    let returnTenths: Int

    enum Finish: String, Codable {
        case tackled, sideline, touchdown
    }
}

struct InterceptionPursuit {
    struct Outcome {
        let yards: Int
        let chart: InterceptionRun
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
    }

    /// Coordinates are yards towards the intercepting club's opponent and across from midfield.
    /// The intended target starts at the pass. The other players turn from their routes,
    /// the pocket or their actual protection duty when they recognize the change of possession.
    static func run(_ interceptor: Athlete, offense: [Athlete], event: PlayEvent, own: Int,
                    catchSeed: UInt64, chaseSeed: UInt64, screenEscort: Int? = nil) -> Outcome {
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
        let undercut = event.pass?.catchPointDefenderID != interceptor.id && catchDraw.unit() < 0.32 + short * 0.23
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
                x = (undercut ? cos(bearing) - 0.45 : cos(bearing)) * gap
                y = width + sin(bearing) * gap
                delay = (undercut ? 0.63 : 0.17) + catchDraw.unit() * (undercut ? 1.0 : 0.56)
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
        var t = 0.0, beaten = Set<Int>()
        while t < 24 {
            let moving = max(0, t - gathering), running = max(0, moving - backstep)
            let building = min(running, (top - initialSpeed) / acceleration)
            let travel = initialSpeed * building + 0.5 * acceleration * building * building + top * (running - building)
            let retreat = min(backstep, moving) * 2.35
            let forward = max(Double(1 - own), travel / hypot(1, angle) - retreat)
            let across = width + side * carryOut * min(t, gathering) + angle * min(26, travel)
            let yards = min(100 - own, Int(forward.rounded()))
            if forward >= Double(100 - own) {
                return Outcome(yards: 100 - own, chart: .init(fieldedAt: own, finish: .touchdown, pursuerID: nil, returnTenths: Int((t * 10).rounded())))
            }
            if abs(across) >= 26.67 {
                return Outcome(yards: min(99 - own, yards), chart: .init(fieldedAt: own, finish: .sideline, pursuerID: nil, returnTenths: Int((t * 10).rounded())))
            }
            for chaser in chasers where !beaten.contains(chaser.athlete.id) {
                guard chaser.canReach(forward: forward, across: across, at: t) else { continue }
                let body = chaser.athlete.skills
                let balance = (body.power - interceptor.skills.power) * 0.0038 + (body.awareness - interceptor.skills.awareness) * 0.0018
                let held = (travel < 0.5 ? 0.97 : 0.72) + balance - min(0.12, travel * 0.006)
                if chaser.wrap < max(0.32,min(0.99,held)) {
                    return Outcome(yards: min(99 - own, yards), chart: .init(fieldedAt: own, finish: .tackled, pursuerID: chaser.athlete.id, returnTenths: Int((t * 10).rounded())))
                }
                beaten.insert(chaser.athlete.id)
            }
            t += 0.12
        }
        // At even the minimum running speed the ball crosses both goal lines within this time.
        preconditionFailure("Interception return exceeded the length of the field")
    }
}
