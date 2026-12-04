import Foundation

/// A blitz leaves pressure man behind it, and the quarterback knows that coverage at the snap (#312). A vertical
/// route that has beaten his man needs no safety rotation read: the ball goes when the receiver stacks his man,
/// leading him to the landmark, as a timing throw leads a receiver into his break at the marker.
enum ManCoverageShot {
    /// He has to see the man coverage first: a blitz can still show zone until the snap. Own seeded stream.
    static func recognized(_ matchup: PassMatchup, seed: UInt64) -> Bool {
        var draw = RandomSource(seed: seed ^ 0x6d1c_2f83_a54e_9b07)
        return draw.unit() < chance(0.50 + (matchup.quarterback.skills.awareness - 70) * 0.012)
    }

    static func window(_ usual: Double, matchup: PassMatchup, depth: Int, seed: UInt64) -> Double {
        guard matchup.shell == .press, matchup.screen == nil, recognized(matchup, seed: seed) else { return usual }
        let qb = matchup.quarterback, receiver = matchup.receiver
        // The same flight and anticipation as a throw to the marker.
        let flight = 0.36 + Double(depth) * 0.036
        let anticipation = min(0.88, max(0.08, 0.50 + (qb.skills.awareness - 70) * 0.009
            + (receiver.skills.technique - 70) * 0.005))
        // Winning the release and stacking the man takes as long as an underneath break.
        let stacked = Passing.routeWindow(receiver, deep: false, timing: 0.5)
        return min(usual, max(stacked, usual - flight * anticipation))
    }
}
