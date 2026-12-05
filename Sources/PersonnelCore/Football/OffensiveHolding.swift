import Foundation

/// A called live foul; some carries leave no identifiable engagement in the ball's path.
public struct OffensiveHolding: Codable, Equatable {
    public struct Block: Codable, Equatable {
        public let blockerID, defenderID: Int
        public let duty: String
    }

    public let block: Block?

    private struct Candidate {
        let block: Block
        let weight: Double
    }

    init(on snap: PlayEvent, frontRunBlock: RushAssignment?, group: Formation? = nil, draw: Double) {
        let candidates = snap.pass.map { Self.passBlocks(on: snap, pass: $0, group: group) }
            ?? Self.runBlocks(on: snap, front: frontRunBlock, group: group, draw: draw)
        var pick = draw * candidates.reduce(0) { $0 + $1.weight }
        block = candidates.first { candidate in
            pick -= candidate.weight
            return pick < 0
        }?.block ?? candidates.last?.block
    }

    private static func weight(of block: Block, in group: Formation?, exposure: Double, outside: Bool) -> Double {
        guard let group, let blocker = group.offense.first(where: { $0.id == block.blockerID }),
              let defender = group.defense.first(where: { $0.id == block.defenderID }) else { return exposure }
        let footrace = outside ? 0.35 : 0.08
        let strength = 0.60 - footrace
        let edge = (defender.skills.speed - blocker.skills.speed) * footrace
            + (defender.skills.power - blocker.skills.power) * strength
            + (defender.skills.technique - blocker.skills.technique) * 0.40
        // A blocker reaching across a quicker opponent has less leverage than one who is still square.
        return exposure * min(2.4, max(0.45, 1 + edge * 0.036))
    }

    private static func passBlocks(on snap: PlayEvent, pass: PassEvidence, group: Formation?) -> [Candidate] {
        var eligible: [Candidate] = []
        let pressureRusher = snap.chartedPressureRusherID
        func consider(_ blocker: Int?, _ defender: Int?, _ duty: String, outside: Bool, exposure: Double = 1) {
            guard let blocker, let defender,
                  !eligible.contains(where: { $0.block.blockerID == blocker && $0.block.defenderID == defender }) else { return }
            if let help = pass.pickup, help.playerID == blocker, help.opponentID == defender, !help.madeContact { return }
            let losing = pressureRusher == defender
            let block = Block(blockerID: blocker, defenderID: defender, duty: duty)
            eligible.append(Candidate(block: block, weight: weight(of: block, in: group,
                exposure: exposure * (losing ? 2.9 : 1), outside: outside)))
        }
        // A missed pickup is no block. A free rusher can create a sack while another, engaged block draws the flag.
        if let pickup = pass.pickup, pickup.madeContact {
            consider(pickup.playerID, pickup.opponentID, "Protection help", outside: pickup.lane == .edge)
        }
        if let screen = pass.screenBlock {
            consider(screen.blockerID, screen.defenderID, "Screen block", outside: true, exposure: screen.sealed ? 1.25 : 2.8)
        }
        consider(snap.blockerID, snap.rusherID, "Pass protection", outside: pass.rushLane != .interior)
        if let other = pass.otherRush {
            consider(other.blockerID, other.rusherID, "Pass protection", outside: pass.rushLane == .interior)
        }
        if let trailing = pass.oppositeEdge {
            consider(trailing.blockerID, trailing.rusherID, "Pass protection", outside: true)
        }
        if let trailing = pass.oppositeInterior {
            consider(trailing.blockerID, trailing.rusherID, "Pass protection", outside: false)
        }
        if let blitz = pass.blitz {
            if !blitz.helperPicksUp { consider(blitz.blockerID, blitz.rusherID, "Blitz pickup", outside: blitz.lane == .edge) }
            if let line = blitz.displaced {
                consider(line.blockerID, line.rusherID, "Pass protection", outside: pass.rushLane != .interior)
            }
        }
        return eligible
    }

    private static func runBlocks(on snap: PlayEvent, front: RushAssignment?, group: Formation?, draw: Double) -> [Candidate] {
        var eligible: [Candidate] = []
        func consider(_ blocker: Int, _ defender: Int, _ duty: String, outside: Bool, exposure: Double) {
            guard !eligible.contains(where: { $0.block.blockerID == blocker && $0.block.defenderID == defender }) else { return }
            let block = Block(blockerID: blocker, defenderID: defender, duty: duty)
            eligible.append(Candidate(block: block, weight: weight(of: block, in: group, exposure: exposure, outside: outside)))
        }
        if let sweep = snap.receiverMotion, sweep.handoff, let lead = sweep.blockerID, let force = sweep.forceID {
            consider(lead, force, "Perimeter lead", outside: true, exposure: 1)
            return eligible
        }
        if let sneak = snap.sneak {
            consider(draw < 0.5 ? sneak.centerID : sneak.guardID, sneak.defenderID, "Sneak double team", outside: false, exposure: 1)
            return eligible
        }
        let read = snap.runRead
        if let first = read?.firstContact, let beaten = first.block {
            consider(beaten.blockerID, first.defenderID, "Entry block", outside: group?.edge.id == first.defenderID, exposure: 3.3)
        }
        if let climb = read?.climbingBlock {
            consider(climb.blockerID, climb.linebackerID, "Climbing block", outside: false, exposure: climb.blockerSealed ? 1 : 2.8)
        }
        if let receiver = read?.shedReceiverBlock {
            consider(receiver.receiverID, receiver.cornerID, "Perimeter block", outside: true, exposure: 5.8)
        }
        if let receiver = read?.receiverBlock {
            consider(receiver.receiverID, receiver.cornerID, "Perimeter block", outside: true, exposure: 2.7)
        }
        if let front = snap.shortYardage, let blocker = front.blockerID, let defender = front.defenderID {
            consider(blocker, defender, "Short-yardage front", outside: group?.edge.id == defender, exposure: 1.4)
        }
        if read?.fitTrack == .cutback, let back = read?.backsideBlock {
            consider(back.guardID, back.tackleID, "Cutback block", outside: false, exposure: back.guardSealed ? 1.1 : 2.4)
        }
        if let front {
            consider(front.blockerID, front.rusherID, "Front-side block", outside: group?.edge.id == front.rusherID, exposure: 1.1)
        }
        let runnerContact = read?.firstContact?.block?.contactTenths ?? 24
        for block in snap.runBlocks ?? [] {
            // Only early blocks in the runner's path can supply a holding call.
            let tightEnd = group?.offense.contains { $0.id == block.blockerID && $0.position == .te } == true
            let edgeSeal = block.kind == .edge || (tightEnd && (block.kind == .combo || block.kind == .cutoff))
            guard let contact = block.contactTenths, contact <= runnerContact,
                  edgeSeal || block.kind == .climb || block.climbsTo != nil else { continue }
            let shed = block.shedTenths.map { $0 - contact <= 11 } ?? false
            let opponent = block.climbTenths == nil ? block.defenderID : block.climbsTo ?? block.defenderID
            // A tight end isolated on the edge loses the runner's lane when he comes off his man.
            let exposure = shed ? (edgeSeal && tightEnd ? 2.45 : 1.65) : 0.55
            consider(block.blockerID, opponent, edgeSeal ? "Edge seal" : "Second-level block",
                     outside: edgeSeal, exposure: exposure)
        }
        return eligible
    }
}
