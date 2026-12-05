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
        let chance = room * min(0.10, max(0.015, 0.047 + force - restraint + risk))
        var contact = RandomSource(seed: seed ^ 0xe916abcd807b431d)
        guard contact.unit() < chance else { return nil }
        return Self(kind: .interference, offenderID: receiver.id, opponentID: marker.id, depth: Double(air))
    }

    static func rushedDiscard(qb: Athlete, rusher: Athlete, depth: Double, hasOutlet: Bool, seed: UInt64) -> Self? {
        // This discard is thrown before he starts his escape. A legal throw can still go toward an eligible outlet.
        guard !hasOutlet else { return nil }
        let rushed = min(0.27, max(0.05, 0.190 + (65 - qb.skills.awareness) * 0.002 + (qb.style.risk - 0.5) * 0.046))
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
        let eligible = jobs.blocks.compactMap { job -> (RunBlock, Athlete)? in
            guard job.kind == .climb || job.kind == .pull || job.climbsTo != nil,
                  !blockers.contains(job.blockerID),
                  let player = offense.first(where: { $0.id == job.blockerID }),
                  [.ot, .og, .c].contains(player.position) else { return nil }
            return (job, player)
        }
        guard !eligible.isEmpty else { return nil }
        let mesh = HandoffApproach(in: self, zone: zone, optionGive: false,
                                   underCenter: snap.personnel?.underCenter, tired: 0, random: &motion)
        // The run-side blocker leaves around the mesh. A combo releases later, and a lineman who
        // reads the quarterback well waits a beat longer when the decision stays in the pocket.
        return eligible.map { job, player in
            let comboDelay = job.climbsTo == nil ? 0.0 : 0.44
            let patience = max(0, 0.17 + (player.skills.awareness - 65) * 0.008 - (player.style.risk - 0.5) * 0.20)
            let starts = max(0.7, mesh.time + comboDelay + patience + (motion.unit() - 0.5) * 0.36)
            let stride = max(2, 3.2 + (player.skills.speed - 65) * 0.039)
            return OffensivePassFoul.ReleasingLineman(player: player, startsAt: starts, stride: stride)
        }.min { $0.startsAt + 1.75 / $0.stride < $1.startsAt + 1.75 / $1.stride }
    }
}
