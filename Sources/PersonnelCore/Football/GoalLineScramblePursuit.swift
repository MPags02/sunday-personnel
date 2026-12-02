import Foundation

/// The high safety reached a scrambling quarterback in bounds before the run ended. Reaching him is
/// not a tackle: the quarterback can still slide, leave the field, beat him, score, or be stopped by
/// the underneath defender who held his pursuit. The finisher is recorded separately.
public struct ScrambleArrival: Codable, Equatable {
    public let safetyID: Int
    /// Yards past scrimmage where the safety reached him.
    public let yards: Int
    /// Where the underneath defender who held his pursuit met him: the same spot when they arrived
    /// together, farther on when the safety was first. Nil when the quarterback beat that defender.
    public let underneathYards: Int?
}

/// Field-side assignments at the snap, from the edge used by this protection.
struct ScrambleCoverageSide {
    let receiverIDs: Set<Int>
    let safetyID, backfieldID: Int
}

/// A defender must reach the runner before the runner reaches the plane. A player
/// still following a receiver starts with that assignment's width and needs time to turn.
struct GoalLineScramblePursuit {
    let underneath, high: Int?

    init?(matchup: PassMatchup, lane: RushLane, qbDepth: Double, firstRead: Athlete?,
          firstDeep: Bool, cover: Athlete?, safety: Athlete?, seed: UInt64) {
        guard matchup.yardsToGoal < 18, let side = matchup.scrambleSide,
              let duties = matchup.duties else { return nil }
        let goal = Double(matchup.yardsToGoal)
        let runner = matchup.quarterback
        let speed = max(4.8, 6.6 + (runner.skills.speed - 70) * 0.055)
        let laneWidth = lane == .interior ? 2.5 : 7.0
        var phase = RandomSource(seed: seed ^ 0xc23a7f19a516d08b)

        func meeting(_ defender: Athlete, depth: Double, offset: Double, reaction: Double) -> Int? {
            guard matchup.yardsToGoal > 1 else { return nil }
            let defenderSpeed = max(4.5, 6.4 + (defender.skills.speed - 70) * 0.058)
            for gain in 1..<matchup.yardsToGoal {
                let time = hypot(qbDepth + Double(gain), laneWidth) / speed
                let driving = max(0, time - reaction + (defender.skills.awareness - 70) * 0.004)
                let distance = defenderSpeed * (driving - 0.32 * (1 - exp(-driving / 0.32)))
                if hypot(depth - Double(gain), offset) <= distance + 0.55 { return gain }
            }
            return nil
        }

        func route(for defender: Athlete) -> (Athlete, ReceiverAlignment, Bool)? {
            if defender.id == firstRead?.id {
                return (matchup.receiver, matchup.primaryAlignment ?? .attached, firstDeep)
            }
            if let second = matchup.secondRoute, defender.id == second.defender.id {
                return (second.receiver, matchup.secondAlignment ?? .attached, second.deep)
            }
            if defender.id == duties.outlet.id && matchup.holdsOutlet != true {
                return (matchup.outlet, matchup.outletAlignment ?? .attached, false)
            }
            return nil
        }

        if let cover, cover.id != matchup.blitz?.rusher.id {
            let spread = phase.unit()
            var ordinaryDepth = 5.2 + 2.8 * spread
            let landmark = max(1.0, min(ordinaryDepth, goal - 1.0 + (spread - 0.5) * 3.6))
            var width = 1.0 + 5.0 * phase.unit()
            var depth = landmark
            var turn = 0.22 + 0.28 * phase.unit()
            if let (receiver, split, downfield) = route(for: cover) {
                let release = ThrowGeometry.pocket(airYards: downfield ? 15 : 5, alignment: split,
                                                   releaseTime: 2.5, seed: seed ^ UInt64(truncatingIfNeeded: receiver.id))
                // The back starts in the middle. A split receiver may draw his marker
                // across the formation from the lane the quarterback actually takes.
                let signed = side.receiverIDs.contains(receiver.id) || side.backfieldID == receiver.id ? 1.0 : -1.0
                width = abs(signed * release.lateralDistance - laneWidth)
                if downfield {
                    ordinaryDepth = 10.0
                    depth = min(goal + 3, ordinaryDepth)
                }
                turn += matchup.shell == .press ? 0.64 : 0.23
            }
            underneath = depth < ordinaryDepth ? meeting(cover, depth: depth, offset: width, reaction: turn) : nil
        } else { underneath = nil }

        if let safety, safety.id != cover?.id, safety.id != matchup.bracket?.safety.id,
           route(for: safety) == nil, safety.id != matchup.blitz?.rusher.id {
            let spread = phase.unit()
            let ordinaryDepth = (matchup.shell == .quarters ? 13.0 : matchup.shell == .disguise ? 15.0 : 17.0)
            let depth = min(ordinaryDepth, goal + (spread - 0.50) * 5.5)
            let near = safety.id == side.safetyID
            let offset = near ? abs(3 + 8 * phase.unit() - laneWidth) : 8 + laneWidth + 5 * phase.unit()
            let turn = 0.42 + 0.40 * phase.unit()
            high = depth < ordinaryDepth ? meeting(safety, depth: depth, offset: offset, reaction: turn) : nil
        } else { high = nil }
    }
}
