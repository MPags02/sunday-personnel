import Foundation

/// The loose ball moves once it is out. Each player reaches it where it is by then, and whoever
/// secures it first has it there. The ball can leave the field across a sideline or an end line first.
/// A player who secures it and is up before an opponent reaches him runs with it.
///
/// The ball leaves with part of the carrier's speed plus a pop in a random direction, then slows on the
/// ground. Those three values are assumptions: the engine records no ball path. The sidelines come from
/// the snap, which is between the hashes, so one sideline is 23.6 to 26.7 yards away and the other 26.7
/// to 29.7, as on any NFL field. Nobody blocks for a player running with a recovered fumble, and the
/// first opponent to reach him stops him.
extension LooseBall {
    /// The field around the fumble, in the same yards as `FieldPoint`.
    struct Field {
        /// The goal line the offense attacks and the one it defends, from the line of scrimmage.
        let goal, ownGoal: Double
        /// The sidelines, across from the snap.
        let left, right: Double

        init(spot: Int, snapOffset: Double) {
            goal = Double(100 - spot)
            ownGoal = Double(-spot)
            right = 26.67 - snapOffset
            left = -26.67 - snapOffset
        }

        func contains(_ point: FieldPoint) -> Bool {
            point.width > left && point.width < right && point.depth < goal + 10 && point.depth > ownGoal - 10
        }
    }

    struct Ball {
        let start: FieldPoint
        let depthSpeed, widthSpeed, slowing: Double

        func at(_ t: Double) -> FieldPoint {
            let speed = hypot(depthSpeed, widthSpeed)
            guard speed > 0, slowing > 0 else { return start }
            let moving = min(max(0, t), speed / slowing)
            let traveled = speed * moving - 0.5 * slowing * moving * moving
            return FieldPoint(depth: start.depth + depthSpeed / speed * traveled, width: start.width + widthSpeed / speed * traveled)
        }
    }

    enum Finish: Equatable {
        /// Secured `time` seconds after the ball came out, at `spot`.
        case recovered(spot: FieldPoint, time: Double)
        /// The ball crossed a sideline or an end line at `spot` before anyone secured it.
        case outOfBounds(spot: FieldPoint)
    }

    struct Race {
        let winner: Contender?
        let finish: Finish
    }

    /// The ball after it leaves a carrier running at `momentum` (depth and width speeds) at the contact.
    static func ball(from contact: FieldPoint, momentum: (depth: Double, width: Double), draws: Draws,
                     assuming a: Assumptions = Assumptions()) -> Ball {
        let pop = a.pop * draws.unit(.pop), angle = 2 * Double.pi * draws.unit(.direction)
        return Ball(start: contact, depthSpeed: a.carry * momentum.depth + pop * cos(angle),
                    widthSpeed: a.carry * momentum.width + pop * sin(angle), slowing: a.slowing)
    }

    /// The same order as `winner` on a ball that stays put: the earliest reach plus find-and-secure time
    /// wins, an exact tie goes to the lower player ID. The ball is where it is at that moment.
    static func race(_ contenders: [Contender], ball: Ball, field: Field, draws: Draws,
                     assuming a: Assumptions = Assumptions()) -> Race {
        func reached(_ c: Contender, by t: Double) -> Bool { c.arrival(at: ball.at(t), pace: a.pace) <= t }
        // Ratings can make the secure time a little shorter than the arrival, so look that far past the leader.
        let lookAhead = a.ratings * 0.5 + 0.05
        var best: (contender: Contender, time: Double)?
        var crossed: (time: Double, spot: FieldPoint)?
        var t = 0.0
        let step = 0.02, last = 12.0
        if !field.contains(ball.start) { crossed = (0, ball.start) }
        var waiting = contenders
        while t <= last && crossed == nil {
            if let best, best.time + lookAhead < t { break }
            var still = [Contender]()
            for c in waiting {
                guard reached(c, by: t) else { still.append(c); continue }
                // Find the moment he got there between the previous step and this one.
                var low = max(0, t - step), high = t
                if t > 0 && !reached(c, by: low) {
                    for _ in 0..<30 {
                        let middle = (low + high) / 2
                        if reached(c, by: middle) { high = middle } else { low = middle }
                    }
                } else { high = t > 0 ? low : 0 }
                let ability = (75 - c.player.skills.awareness) * 0.005 + (70 - c.player.skills.hands) * 0.003
                let secured = high + a.spread * draws.unit(.find, c.player.id) + a.ratings * ability
                if let current = best, secured > current.time || (secured == current.time && c.player.id > current.contender.player.id) { continue }
                best = (c, secured)
            }
            waiting = still
            t += step
            if !field.contains(ball.at(t)) {
                // Find where it went out.
                var low = t - step, high = t
                for _ in 0..<30 {
                    let middle = (low + high) / 2
                    if field.contains(ball.at(middle)) { low = middle } else { high = middle }
                }
                crossed = (high, ball.at(high))
            }
        }
        if let best, best.time < crossed?.time ?? .infinity {
            return Race(winner: best.contender, finish: .recovered(spot: ball.at(max(0, best.time)), time: max(0, best.time)))
        }
        if let crossed { return Race(winner: nil, finish: .outOfBounds(spot: crossed.spot)) }
        return Race(winner: nil, finish: .outOfBounds(spot: ball.at(last)))
    }

    /// How surely a chaser brings down a man running with a recovered ball. Defenders tackle for a living.
    /// Backs, receivers and tight ends do it a few times a season, linemen and quarterbacks rarely, and a
    /// faster runner is harder for anyone to get hold of (#295).
    static func tackleChance(_ chaser: Athlete, on runner: Athlete) -> Double {
        let trade: Double
        switch chaser.position {
        case .edge, .dt, .lb, .cb, .s: trade = 0.85
        case .rb, .wr, .te: trade = 0.65
        case .qb, .ot, .og, .c: trade = 0.50
        case .k, .p: trade = 0.35
        }
        return min(0.95, max(0.15, trade - (runner.skills.speed - chaser.skills.speed) * 0.006))
    }

    /// Yards the recoverer gains toward the goal his team attacks, and whether he scores. With an opponent on
    /// top of him he falls on the ball where he secured it. With room he scoops it on the move. A teammate who
    /// got to the ball with him can pick up the nearest chaser, and each chaser who reaches him gets one try at
    /// the tackle. The carrier and his tacklers went to the ground in the tackle, so they get up before they chase.
    static func runBack(_ recoverer: Contender, from spot: FieldPoint, at time: Double, among contenders: [Contender],
                        field: Field, draws: Draws, assuming a: Assumptions = Assumptions()) -> (yards: Double, touchdown: Bool) {
        let direction = recoverer.defense ? -1.0 : 1.0
        let line = recoverer.defense ? field.ownGoal : field.goal
        let room = (line - spot.depth) * direction
        guard room > 0 else { return (0, false) }
        func getUp(_ id: Int) -> Double {
            a.getUp.lowerBound + (a.getUp.upperBound - a.getUp.lowerBound) * draws.unit(.getUp, id)
        }
        func grounded(_ c: Contender) -> Bool { [.carrier, .tackler].contains(c.role) }
        // The man who fumbled is at the bottom of the tackle, so he is the last one back on his feet.
        var chasers = contenders.filter { $0.defense != recoverer.defense }.map { chaser in
            (chaser, grounded(chaser) ? getUp(chaser.player.id) + (chaser.role == .carrier ? a.pinned : 0) : 0)
        }
        // A recoverer who went to the ground in the tackle has to get up first, with nobody on him by then.
        let rise = grounded(recoverer) ? a.getUp.lowerBound + (a.getUp.upperBound - a.getUp.lowerBound) * draws.unit(.rise, recoverer.player.id) : a.scoopRoom
        if chasers.contains(where: { $0.0.arrival(at: spot, pace: a.pace) + $0.1 <= time + rise }) { return (0, false) }
        // Teammates on their feet at the ball each look for the nearest chaser, in the order they arrived.
        let escorts = contenders.filter {
            $0.defense == recoverer.defense && $0.player.id != recoverer.player.id && !grounded($0)
                && $0.arrival(at: spot, pace: a.pace) <= time + a.scoopRoom
        }.sorted { ($0.arrival(at: spot, pace: a.pace), $0.player.id) < ($1.arrival(at: spot, pace: a.pace), $1.player.id) }
        for escort in escorts where draws.unit(.escort, escort.player.id) < a.escort {
            guard let nearest = chasers.indices.min(by: {
                (chasers[$0].0.arrival(at: spot, pace: a.pace) + chasers[$0].1, chasers[$0].0.player.id)
                    < (chasers[$1].0.arrival(at: spot, pace: a.pace) + chasers[$1].1, chasers[$1].0.player.id)
            }) else { break }
            chasers.remove(at: nearest)
        }
        let gather = a.gather.lowerBound + (a.gather.upperBound - a.gather.lowerBound) * draws.unit(.rise, recoverer.player.id)
        var start = time + (grounded(recoverer) ? rise : gather)
        var t = start
        while true {
            t += 0.02
            let gained = RushApproach.runDistance(max(0, t - start) / a.pace, recoverer.player)
            if gained >= room { return (room, true) }
            let here = FieldPoint(depth: spot.depth + direction * gained, width: spot.width)
            var index = 0
            while index < chasers.count {
                let chaser = chasers[index]
                guard chaser.0.arrival(at: here, pace: a.pace) + chaser.1 <= t else { index += 1; continue }
                let chance = a.tackle ?? tackleChance(chaser.0.player, on: recoverer.player)
                if draws.unit(.tackle, chaser.0.player.id) < chance { return (gained, false) }
                // He slipped the tackle. That chaser is beaten, and the stumble costs the runner a step.
                chasers.remove(at: index)
                start += a.stumble
            }
        }
    }
}
