import Foundation

/// A sight adjustment against a fifth rusher the protection left free (#28).
///
/// When nobody blocks the blitzer, the quarterback and his first read must both see it at the snap. The receiver
/// breaks his route off into the area the blitzer left and the ball comes out before the rusher can arrive. A
/// defense that rotated a replacement into the vacated job can still close that short answer.
struct HotAnswer {
    /// The extra separation from a throwing lane nobody replaced.
    static let vacatedLane = 0.14

    /// Whether both players saw the free rusher and converted the route. Uses its own stream so no shared draw moves.
    static func converts(_ matchup: PassMatchup, seed: UInt64) -> Bool {
        guard let blitz = matchup.blitz, blitz.blocker == nil, !blitz.helperPicksUp,
              matchup.screen == nil, matchup.duties != nil else { return false }
        var draw = RandomSource(seed: seed ^ 0x2b8e41d7c09a5f63)
        let qb = matchup.quarterback.skills.awareness, receiver = matchup.receiver.skills.awareness
        let rusher = blitz.rusher.skills.awareness
        // Both the passer and the receiver have to agree, and a disguised look hides who is coming.
        let agree = 0.50 + (qb - 65) * 0.010 + (receiver - 65) * 0.006 - (rusher - 65) * 0.003
            - (matchup.shell == .disguise ? 0.12 : 0)
        return draw.unit() < chance(agree)
    }

    /// The broken-off route is ready before the ordinary short route.
    static func window(receiver: Athlete, timing: Double) -> Double {
        0.98 + timing * 0.34 - (receiver.skills.technique - 65) * 0.004
    }

    /// A sight adjustment stays short: a slant, a quick out or a stop route into the vacated area.
    static func depth(draw: Double) -> Int { 2 + Int(draw * 5) }

    /// The short defender's grade against the hot route. A replacement who rotated into the vacated job was
    /// moving toward that throw by design, so he pays no travel cost here.
    static func cover(_ duties: CoverageDuties, shell: Coverage) -> Double {
        var designed = duties
        designed.rotatingID = nil
        return designed.grade(duties.short, in: shell)
    }

    /// How much the vacated lane helps: none once a replacement rotated into the blitzer's job.
    static func laneBonus(_ duties: CoverageDuties?) -> Double {
        duties?.rotatingID == nil ? vacatedLane : 0
    }
}
