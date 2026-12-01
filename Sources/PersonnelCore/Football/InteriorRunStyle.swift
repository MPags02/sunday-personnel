import Foundation

extension Athlete {
    /// Older careers have no stored fourth tendency. Keep the same individual
    /// preference when the player changes teams, trains or moves on the chart.
    var gapAttackPreference: Double {
        if let value = style.gapAttack { return value }
        var origin = RandomSource(seed: UInt64(truncatingIfNeeded: id) ^ 0xbfe3d572065abc19)
        return origin.unit()
    }
}

struct BacksideRunBlock: Codable, Equatable {
    enum Approach: String, Codable { case shoot, square }
    let tackleID, guardID: Int
    let approach: Approach
    let guardSealed: Bool

    struct Decision {
        let block: BacksideRunBlock
        /// A successful seal makes the cut more attractive to a back pressing
        /// the front side. A tackle who stays in the lane discourages that cut.
        let cutbackChange: Double
    }

    static func read(in group: Formation, zone: Bool, runner: RunRead, assigned: Bool, seed: UInt64) -> Decision? {
        guard zone, !assigned, runner.pressed, runner.lane == .developing else { return nil }
        let left = group.tackle.id == group.offense[2].id
        let tackle = group.defense[left ? 1 : 2], guardPlayer = group.offense[left ? 5 : 3]
        guard tackle.position == .dt else { return nil }
        var draw = RandomSource(seed: seed ^ 0xc24fb1e9db576028)
        let approach: Approach = draw.unit() < 0.12 + 0.76 * tackle.gapAttackPreference ? .shoot : .square
        let blocker = guardPlayer.skills, defender = tackle.skills
        let shoulder = 0.50 + draw.unit() * 0.85
        let step = draw.unit() - 0.5
        let exposure: Double
        switch approach {
        case .shoot:
            // The guard reaches across the defender's face while the tackle
            // works past the near shoulder. Whoever arrives first owns the gap.
            let guardTime = 0.18 + shoulder / (1.6 + blocker.speed * 0.020) + (70 - blocker.technique) * 0.003
            let tackleTime = 0.18 + (1.80 - shoulder) / (1.6 + defender.speed * 0.020)
                + (70 - defender.technique) * 0.003 + step * 0.22
            exposure = (tackleTime - guardTime) * 1.15
        case .square:
            // A square tackle keeps both shoulders in the gap until displaced.
            // Strong hands and a firm base matter more than a footrace here.
            let guardDrive = blocker.power * 0.60 + blocker.technique * 0.40
            let anchor = defender.power * 0.62 + defender.technique * 0.38
            exposure = (guardDrive - anchor) * 0.007 + (0.90 - shoulder) * 0.12 + step * 0.18
        }
        let block = BacksideRunBlock(tackleID: tackle.id, guardID: guardPlayer.id,
                                     approach: approach, guardSealed: exposure > 0)
        return Decision(block: block, cutbackChange: max(-0.24, min(0.24, exposure)))
    }
}

struct InteriorRunWork: Codable, Equatable {
    var shot = 0, square = 0

    var styleNote: String? {
        let reps = shot + square
        guard reps >= 8 else { return nil }
        let label = shot * 4 >= reps * 3 ? "Shoots gaps" : square * 4 >= reps * 3 ? "Holds the point" : "Mixes run techniques"
        return "\(label) · shot the gap on \(shot)/\(reps) backside blocks"
    }
}
