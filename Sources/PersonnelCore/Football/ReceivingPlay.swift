enum ReceivingPlay {
    static func outletDepth(receiver: Athlete, release: Double, draw: Double) -> Int {
        // A back starts behind the QB. An attached end can turn upfield sooner.
        let start = receiver.position == .rb ? -5.0 : -2.0
        let pace = 1.8 + max(0, receiver.skills.speed - 45) * 0.018
        return Int((start + max(0, release - 1.25) * pace + draw * 6 - 1.5).rounded())
    }

    /// Measured from the offense's goal line so a defender catching the ball there has already scored.
    static func interceptionSpot(from line: Int, airYards: Int) -> Int {
        min(100, max(0, line + airYards))
    }

    static func targetDepth(qb: Athlete, deep: Bool, backRelease: Bool, draw: Double) -> Int {
        if backRelease { return -3 + Int(draw * 10) }
        if !deep { return 1 + Int(draw * 12) }
        if draw <= 0.91 { return 13 + Int(draw * 20) }
        let reach = 12 + max(0, qb.skills.power - 40) * 0.40
        return 31 + Int((draw - 0.91) / 0.09 * reach)
    }

    static func afterCatch(speed: Double, pursuit: Double, open: Bool, nearLine: Bool, seed: UInt64) -> Int {
        var run = RandomSource(seed: seed ^ 0xaf29cac698d810c1)
        let advantage = speed - pursuit
        let room = open ? (nearLine ? 10.0 : 7.0) : 3.0
        let ordinary = Int(run.unit() * max(1, room + advantage * 0.06))
        let escape = max(0.006, min(0.05, 0.023 + advantage * 0.0008))
        guard open && run.unit() < escape else { return ordinary }
        let stride = run.unit()
        return ordinary + 9 + Int(stride * stride * (27 + speed * 0.38))
    }
}
