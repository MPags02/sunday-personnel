import Foundation

/// A foul judged from the action at the break, the line at release or the passer's discard.
public struct OffensivePassFoul: Codable, Equatable {
    public enum Kind: String, Codable {
        case interference, ineligibleDownfield, grounding

        var call: String {
            switch self {
            case .interference: return "Offensive pass interference"
            case .ineligibleDownfield: return "Ineligible player downfield"
            case .grounding: return "Intentional grounding"
            }
        }
    }

    public let kind: Kind
    public let offenderID: Int
    /// The defender impeded on a route, or the rusher provoking a discard.
    public var opponentID: Int? = nil
    /// Negative behind the line of scrimmage. A grounding spot is the place of release.
    public let depth: Double
    public var declined = false

    func enforcedYards(from spot: Int) -> Int {
        switch kind {
        case .interference: return -min(10, spot / 2)
        case .ineligibleDownfield: return -min(5, spot / 2)
        case .grounding:
            if -depth >= Double(spot) { return -spot }
            return -max(min(10, spot / 2), Int((-depth).rounded(.down)))
        }
    }

    static func pushOff(receiver: Athlete, marker: Athlete, distanceAtBreak: Double, air: Int,
                        seed: UInt64) -> Self? {
        guard air > 1, distanceAtBreak < 1.65, [.te, .wr].contains(receiver.position) else { return nil }
        // A defender within an arm's length leaves the receiver a chance to extend at the break.
        let room = distanceAtBreak < 1.05 ? 1.0 : (1.65 - distanceAtBreak) / 0.60
        let force = (receiver.skills.power - marker.skills.power) * 0.0004
        let restraint = (receiver.skills.technique - 65) * 0.00038
        let risk = (receiver.style.risk - 0.5) * 0.015
        let chance = room * min(0.045, max(0.004, 0.022 + force - restraint + risk))
        var contact = RandomSource(seed: seed ^ 0xe916abcd807b431d)
        guard contact.unit() < chance else { return nil }
        return Self(kind: .interference, offenderID: receiver.id, opponentID: marker.id, depth: Double(air))
    }

    static func rushedDiscard(qb: Athlete, rusher: Athlete, depth: Double, hasOutlet: Bool, seed: UInt64) -> Self? {
        // This discard is thrown before he starts his escape. A legal throw can still go toward an eligible outlet.
        guard !hasOutlet else { return nil }
        let rushed = min(0.16, max(0.025, 0.079 + (65 - qb.skills.awareness) * 0.0015 + (qb.style.risk - 0.5) * 0.040))
        var reaction = RandomSource(seed: seed ^ 0xacf91d87f0362b47)
        guard reaction.unit() < rushed else { return nil }
        return Self(kind: .grounding, offenderID: qb.id, opponentID: rusher.id, depth: -depth)
    }

    struct ReleasingLineman {
        let player: Athlete
        let startsAt: Double
        let stride: Double

        /// The entire blocker has crossed the limit when the ball leaves the hand.
        func downfield(at release: Double) -> OffensivePassFoul? {
            let advance = max(0, release - startsAt) * stride
            let depth = advance - 0.75
            guard depth > 1 else { return nil }
            return OffensivePassFoul(kind: .ineligibleDownfield, offenderID: player.id, depth: depth)
        }
    }
}

extension Formation {
    /// An early-down pass can show the same mesh as the called run. Only a free second-level run
    /// assignment can advance early. A tackle or guard with a protection duel stays in the pocket.
    func runLookLineman(on snap: PlayEvent, attack: Attack, keeping blockers: Set<Int>, safetyDown: Bool,
                       seed: UInt64) -> OffensivePassFoul.ReleasingLineman? {
        guard snap.down <= 2, snap.toGo <= 10, back.position == .rb,
              attack == .zone || attack == .spread else { return nil }
        var motion = RandomSource(seed: seed ^ 0x862ce5f3a8df10bb)
        let runLookShare = attack == .zone ? 0.16 : 0.11
        guard motion.unit() < runLookShare else { return nil }
        let zone = runConcept == .wideZone
        let combo = RunFrontContact.Combination(in: self, random: &motion)
        let jobs = RunBlocking.assign(in: self, zone: zone, optionGive: false, combination: combo, safetyDown: safetyDown)
        guard let job = jobs.blocks.first(where: {
            ($0.kind == .climb || $0.kind == .pull || $0.climbsTo != nil) && !blockers.contains($0.blockerID)
        }), let player = offense.first(where: { $0.id == job.blockerID }), [.ot, .og, .c].contains(player.position)
        else { return nil }
        // He should leave when the back actually takes the ball. A quick first step or a missed
        // keep read can send him upfield before a quarterback who has kept it releases.
        let haste = min(0.33, max(0.04, 0.16 + (65 - player.skills.awareness) * 0.005
            + (player.style.risk - 0.5) * 0.12))
        guard motion.unit() < haste else { return nil }
        let separation = job.climbsTo == nil ? 0.90 : 1.45
        let starts = separation + motion.unit() * 0.66
        let stride = max(1.6, 2.15 + (player.skills.speed - 65) * 0.032)
        return OffensivePassFoul.ReleasingLineman(player: player, startsAt: starts, stride: stride)
    }
}
