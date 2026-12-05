/// After losing his footing, a defender must gather and read the runner again before accelerating.
/// Each miss has its own recovery and wrap draws, independent of the original chase.
struct TackleRecovery {
    let delay, wrap: Double

    init(_ player: Athlete, seed: UInt64, miss: Int) {
        var draw = RandomSource(seed: seed ^ (UInt64(truncatingIfNeeded: player.id) &* 0x5d3a_b9a9_e175_3e29)
            ^ (UInt64(miss) &* 0x9638_a1e9_d40a_76fd))
        delay = 0.45 + 0.8 * draw.unit() + ReceptionPursuer.reaction(player)
        wrap = draw.unit()
    }
}
