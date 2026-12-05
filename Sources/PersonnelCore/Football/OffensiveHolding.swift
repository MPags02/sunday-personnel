import Foundation

/// A called live foul; some carries leave no identifiable engagement in the ball's path.
public struct OffensiveHolding: Codable, Equatable {
    public struct Block: Codable, Equatable {
        public let blockerID, defenderID: Int
        public let duty: String
    }

    public let block: Block?

    init(on snap: PlayEvent, frontRunBlock: RushAssignment?, draw: Double) {
        if let pass = snap.pass {
            block = Self.passBlock(on: snap, pass: pass, draw: draw)
        } else {
            block = Self.runBlock(on: snap, front: frontRunBlock, draw: draw)
        }
    }

    private static func passBlock(on snap: PlayEvent, pass: PassEvidence, draw: Double) -> Block? {
        var eligible = [(block: Block, weight: Double)]()
        func consider(_ blocker: Int?, _ defender: Int?, _ duty: String, _ weight: Double = 1) {
            guard let blocker, let defender,
                  !eligible.contains(where: { $0.block.blockerID == blocker && $0.block.defenderID == defender }) else { return }
            if let help = pass.pickup, help.playerID == blocker, help.opponentID == defender, !help.madeContact { return }
            eligible.append((Block(blockerID: blocker, defenderID: defender, duty: duty), weight))
        }
        // A helper who completely misses the rush never made this block. A free
        // rusher can produce a sack while another, separately engaged block draws the flag.
        if let pickup = pass.pickup, pickup.madeContact {
            consider(pickup.playerID, pickup.opponentID, "Protection help")
        }
        if let screen = pass.screenBlock {
            consider(screen.blockerID, screen.defenderID, "Screen block", screen.sealed ? 1 : 2)
        }
        consider(snap.blockerID, snap.rusherID, "Pass protection", pass.pressured ? 2 : 1)
        if let other = pass.otherRush { consider(other.blockerID, other.rusherID, "Pass protection") }
        if let trailing = pass.oppositeEdge { consider(trailing.blockerID, trailing.rusherID, "Pass protection") }
        if let trailing = pass.oppositeInterior { consider(trailing.blockerID, trailing.rusherID, "Pass protection") }
        if let blitz = pass.blitz {
            if !blitz.helperPicksUp { consider(blitz.blockerID, blitz.rusherID, "Blitz pickup") }
            if let line = blitz.displaced { consider(line.blockerID, line.rusherID, "Pass protection") }
        }
        var pick = draw * eligible.reduce(0) { $0 + $1.weight }
        for option in eligible {
            pick -= option.weight
            if pick < 0 { return option.block }
        }
        return eligible.last?.block
    }

    private static func runBlock(on snap: PlayEvent, front: RushAssignment?, draw: Double) -> Block? {
        if let sweep = snap.receiverMotion, sweep.handoff, let lead = sweep.blockerID, let force = sweep.forceID {
            return Block(blockerID: lead, defenderID: force, duty: "Perimeter lead")
        }
        if let sneak = snap.sneak {
            return Block(blockerID: draw < 0.5 ? sneak.centerID : sneak.guardID,
                         defenderID: sneak.defenderID, duty: "Sneak double team")
        }
        let read = snap.runRead
        if let first = read?.firstContact, let beaten = first.block {
            return Block(blockerID: beaten.blockerID, defenderID: first.defenderID, duty: "Entry block")
        }
        if let climb = read?.climbingBlock {
            return Block(blockerID: climb.blockerID, defenderID: climb.linebackerID, duty: "Climbing block")
        }
        if let front = snap.shortYardage, let blocker = front.blockerID, let defender = front.defenderID {
            return Block(blockerID: blocker, defenderID: defender, duty: "Short-yardage front")
        }
        if read?.fitTrack == .cutback, let back = read?.backsideBlock {
            return Block(blockerID: back.guardID, defenderID: back.tackleID, duty: "Cutback block")
        }
        if let front {
            return Block(blockerID: front.blockerID, defenderID: front.rusherID, duty: "Front-side block")
        }
        return nil
    }
}
