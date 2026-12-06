import Foundation

public struct BracketAssignment: Codable, Equatable {
    public let receiverID, safetyID: Int
    public var declinedOutlet = false
}

/// A safety commits to one receiver before the quarterback chooses his read.
struct ReceiverBracket {
    let receiver, safety: Athlete
    let cushion, insideOffset: Double

    func quarterbackSeesOutletTrap(_ passer: Athlete, release: Double, pressured: Bool, seed: UInt64) -> Bool {
        var draw = RandomSource(seed: seed ^ 0xfc7c97be35499d13)
        let scan = min(0.16, max(-0.18, (release - 2.1) * 0.16))
        let recognition = chance(0.66 + (passer.skills.awareness - 70) * 0.009 + scan - (pressured ? 0.18 : 0))
        return draw.unit() < recognition && draw.unit() > passer.style.risk
    }

    func inThrowingLane(for target: Athlete, airYards: Int, readTime: Double, seed: UInt64) -> Bool {
        guard target.id == receiver.id else { return false }
        return distanceToRoute(airYards: airYards, release: readTime, flight: 0, seed: seed) <= 1.15
    }

    func distanceToRoute(airYards: Int, release: Double, flight: Double, seed: UInt64) -> Double {
        approach(airYards: airYards, release: release, flight: flight, seed: seed).distance
    }

    /// The bracket is on the receiver's inside shoulder. Continue from the same approach used at the catch.
    func pursuitAtCatch(airYards: Int, catchWidth: Double, sign: Double, release: Double,
                        flight: Double, seed: UInt64) -> ReceptionPursuer {
        let position = approach(airYards: airYards, release: release, flight: flight, seed: seed)
        return ReceptionPursuer(defender: safety, width: (catchWidth - position.inside) * sign,
                                depth: Double(airYards) + position.forward, lateralSpeed: position.outwardSpeed * sign,
                                depthSpeed: position.downfieldSpeed, fromHigh: true, since: flight)
    }

    private func approach(airYards: Int, release: Double, flight: Double, seed: UInt64)
        -> (distance: Double, forward: Double, inside: Double, outwardSpeed: Double, downfieldSpeed: Double) {
        var read = RandomSource(seed: seed ^ 0xbac4bb7d18904231)
        let depth = Double(airYards)
        // The helper plays over the inside shoulder. An outside break takes the receiver away from him.
        let breakWidth = (read.unit() * 2 - 1) * min(7, 2.2 + max(0, depth) * 0.24)
        let carry = min(max(0, depth - cushion), max(0, release - 0.3) * (3.6 + (safety.skills.speed - 70) * 0.044))
        let forward = -(depth - cushion - carry), inside = -(breakWidth - insideOffset)
        let gap = hypot(forward, inside)
        let recognition = max(0.14, 0.30 + (receiver.skills.technique - safety.skills.awareness) * 0.003)
        let drive = min(1.35, max(0, release - max(0.2, min(release - 0.25, abs(depth) / 7.3)) - recognition))
        let acceleration = max(2.9, 4.65 + (safety.skills.speed - 68) * 0.027)
        let topSpeed = 7.7 + (safety.skills.speed - 68) * 0.045
        let elapsed = drive + max(0, flight)
        let accelerating = min(elapsed, topSpeed / acceleration)
        let closed = 0.5 * acceleration * accelerating * accelerating + topSpeed * (elapsed - accelerating)
        let distance = max(0.15, gap - closed)
        guard gap > 0 else { return (distance, 0, 0, 0, 0) }
        let fraction = distance / gap
        let speed = closed < gap ? min(topSpeed, elapsed * acceleration) : 0
        return (distance, forward * fraction, inside * fraction, inside / gap * speed, -forward / gap * speed)
    }
}

extension Formation {
    func bracketReceiver(duties: CoverageDuties, second: SecondRoute, boxSafety: Bool, rushing: Int?,
                         shell: Coverage, plan: StaffPlan, recent: [PlayEvent], seed: UInt64) -> ReceiverBracket? {
        var draw = RandomSource(seed: seed ^ 0x238a9245ec13212f)
        let preference = shell == .disguise ? 0.78 : (shell == .quarters ? 0.62 : 0.35)
        guard draw.unit() < preference * (plan.defensiveAdaptation ?? 0.5) else { return nil }
        func receivingThreat(_ player: Athlete) -> Double {
            let ability = player.skills.technique * 0.38 + player.skills.speed * 0.25 + player.skills.hands * 0.37
            let targets = recent.filter { $0.targetID == player.id }
            let conversions = targets.filter { $0.kind == .completion && $0.yards >= $0.toGo }
            return ability + Double(targets.count) * 2.5 + Double(conversions.count) * 2.5
        }
        let receivers = [back] + Array(offense[7...10])
        var eligible: [(Athlete, Double)] = receivers.map { player in (player, receivingThreat(player)) }
        eligible.sort { lhs, rhs in
            if lhs.1 == rhs.1 { return lhs.0.id < rhs.0.id }
            return lhs.1 > rhs.1
        }
        let (focus, score) = eligible[0]
        guard score >= 77, score - eligible[1].1 >= 3 else { return nil }
        let near = offense[7].id == focus.id || offense[9].id == focus.id ? 9 : 10
        let helper = defense[near]
        guard !(boxSafety && near == 9), helper.id != rushing, helper.id != duties.rotatingID,
              ![duties.short.id, duties.deep.id, duties.outlet.id, second.defender.id].contains(helper.id)
            else { return nil }
        let cushion = (shell == .quarters ? 7.0 : 4.3) + draw.unit() * 3.8
        return ReceiverBracket(receiver: focus, safety: helper, cushion: cushion, insideOffset: 1.5 + draw.unit() * 2.7)
    }
}
