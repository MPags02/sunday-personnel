import Foundation

/// The tackle that ends a punt return can knock the ball loose, with the same contact risk as the tackle
/// on a catch or an interception return. The loose ball then moves, can leave the field and can be
/// returned like any other (LooseBall). The players the return charts near the ball can reach it: the
/// returner, his tackler, the other gunner, who was behind the first by the gap the release charted, a
/// gunner or cover man who missed the returner earlier and gets up first, and the blocker the cover man
/// shed to make the tackle. The rest of both units is not placed. Spots are measured from the yard line
/// of the tackle, upfield toward the goal the returner attacks, and across from the middle of the field.
enum PuntReturnStrip {
    struct Nearby {
        /// The other gunner and how many yards he trailed the first when the ball came down.
        var trailingGunner: (player: Athlete, yards: Double)?
        /// Players who reached the returner and missed, and how many yards behind the tackle that was.
        var missed: [(player: Athlete, yards: Double)] = []
        /// The return blocker who was engaged with the tackler.
        var shed: Athlete?
    }

    /// `spot` is the tackle's yard line from the returner's own goal. `width` is the tackle's distance across from
    /// the middle of the field and `slope` the returner's yards across per yard upfield as he was hit.
    static func resolve(runner: Athlete, tackler: Athlete, spot: Int, width: Double, slope: Double, nearby: Nearby,
                        seed: UInt64) -> ContactFumble? {
        var draw = RandomSource(seed: seed ^ 0x5e2b7c0d94a1f368)
        let leverage = (tackler.skills.technique - runner.skills.hands) * 0.012
        guard draw.unit() < 0.011 * min(1.65, max(0.55, 1 + leverage)) else { return nil }
        let draws = LooseBall.Draws(key: draw.next())
        let contact = FieldPoint(depth: 0, width: width)
        let pool = contenders(runner: runner, tackler: tackler, width: width, nearby: nearby, draws: draws)
        let speed = RushApproach.topSpeed(runner), norm = hypot(1, slope)
        return ContactFumble.settle(carrier: runner, forcer: tackler, contenders: pool, contact: contact,
                                    momentum: (speed / norm, speed * slope / norm), spot: spot, draws: draws, snapOffset: 0)
    }

    static func contenders(runner: Athlete, tackler: Athlete, width: Double, nearby: Nearby, draws: LooseBall.Draws,
                           assuming a: LooseBall.Assumptions = LooseBall.Assumptions()) -> [LooseBall.Contender] {
        func drawn(_ range: ClosedRange<Double>, _ purpose: LooseBall.Draws.Purpose, _ id: Int) -> Double {
            range.lowerBound + (range.upperBound - range.lowerBound) * draws.unit(purpose, id)
        }
        let contact = FieldPoint(depth: 0, width: width)
        // `defense` marks the returner's opponents, the kicking team, as on any loose ball.
        var pool = [LooseBall.Contender(player: runner, defense: false, role: .carrier, arrival: 0, approach: .run(from: contact, delay: 0)),
                    LooseBall.Contender(player: tackler, defense: true, role: .tackler, arrival: 0, approach: .run(from: contact, delay: 0))]
        func add(_ player: Athlete, defense: Bool, _ role: LooseBall.Role, from origin: FieldPoint, delay: Double) {
            guard !pool.contains(where: { $0.player.id == player.id }) else { return }
            let approach = LooseBall.Approach.run(from: origin, delay: delay)
            pool.append(LooseBall.Contender(player: player, defense: defense, role: role,
                                            arrival: LooseBall.arrival(approach, of: player, at: contact), approach: approach))
        }
        if let (gunner, trailing) = nearby.trailingGunner {
            // Still closing at a gunner's speed from the release, he is placed where that run takes him.
            let speed = max(5, 8.40 + (gunner.skills.speed - 65) * 0.048)
            let time = max(0, trailing - LooseBall.reach) / speed
            let away = LooseBall.reach + RushApproach.runDistance(time, gunner)
            add(gunner, defense: true, .chaser, from: FieldPoint(depth: away, width: width), delay: 0)
        }
        for (player, yards) in nearby.missed {
            // He is that far behind the tackle and gets up before he chases.
            add(player, defense: true, .missedTackler, from: FieldPoint(depth: -max(0, yards) - LooseBall.reach, width: width),
                delay: drawn(a.getUp, .getUp, player.id))
        }
        if let blocker = nearby.shed {
            add(blocker, defense: false, .engagedBlocker, from: contact, delay: drawn(a.turn, .turn, blocker.id))
        }
        return pool
    }
}
