import Foundation

/// One box assignment on a designed handoff: who the call asks a blocker to take. The record does not change the
/// run; the engine still resolves the run from its own line battle. Older gamebooks did not chart assignments.
public struct RunBlock: Codable, Equatable {
    public enum Kind: String, Codable {
        /// A man-on block on an end: the playside tackle, or an attached end on the edge.
        case edge
        /// One of two blockers doubling a lineman. The one with a second-level target leaves for him.
        case combo
        /// A blocker working up to a second-level defender on his own.
        case climb
        /// The backside guard pulling to a playside linebacker on a downhill run.
        case pull
        /// A backside blocker keeping his man from chasing the play.
        case cutoff
        /// A brief hit on an end on the way to a second-level defender.
        case chip
    }
    public let blockerID, defenderID: Int
    public let kind: Kind
    /// Tenths of a second from the snap until the blocker reaches his man, and until the defender gets off the block.
    /// No shed time means he was still blocked six seconds after the snap. Plays charted before blocks were timed have neither.
    public var contactTenths: Int? = nil
    public var shedTenths: Int? = nil
    /// The second-level defender a double team's climber or a chipping end leaves for. Older plays have none.
    public var climbsTo: Int? = nil
}

/// The box assignments for a handoff, by rule from the formation, the called concept and the interior double team the run
/// already chose, as a staff's blocking rules assign them. No draw: the same formation and call always give the same jobs.
enum RunBlocking {
    /// `unblocked` names the defenders the call leaves alone on purpose: the read end on an option give, the backside end on a
    /// downhill run and, on wide zone, the backside second-level defender the runner reads for the cutback.
    static func assign(in group: Formation, zone: Bool, optionGive: Bool,
                       combination: RunFrontContact.Combination, safetyDown: Bool) -> (blocks: [RunBlock], unblocked: [Int]) {
        let left = group.tackle.id == group.offense[2].id
        let offense = group.offense, defense = group.defense
        let backsideGuard = offense[left ? 5 : 3], backsideTackle = offense[left ? 6 : 2]
        let backsideTackleDefender = defense[left ? 1 : 2], backsideEdge = defense[left ? 0 : 3]
        var blocks: [RunBlock] = [], unblocked: [Int] = []
        var taken = Set<Int>(), busy = Set<Int>()
        func block(_ blocker: Athlete, _ defender: Athlete, _ kind: RunBlock.Kind, climbsTo: Athlete? = nil, shared: Bool = false) {
            guard !busy.contains(blocker.id), shared || !taken.contains(defender.id) else { return }
            if let climbsTo, taken.contains(climbsTo.id) { return }
            taken.insert(defender.id)
            if let climbsTo { taken.insert(climbsTo.id) }
            busy.insert(blocker.id)
            blocks.append(RunBlock(blockerID: blocker.id, defenderID: defender.id, kind: kind, climbsTo: climbsTo?.id))
        }
        // Second-level defenders, playside first, as the run's fit places them.
        let side = RunFitArrival.playSide(group)
        let second = RunFitArrival.fitters(in: group, safetyDown: safetyDown)
            .filter { defense.indices.contains($0.slot) }
            .sorted { $0.width > $1.width }
            .map { (player: defense[$0.slot], width: $0.width * side) }
        func nextLevel() -> Athlete? { second.first { !taken.contains($0.player.id) }?.player }
        let personnel = group.personnel.offenseSlots
        func attachedEnd(_ slot: Int) -> Athlete? { personnel.indices.contains(slot) && personnel[slot] == .te ? offense[slot] : nil }
        let playsideEnd = attachedEnd(left ? 9 : 10), backsideEnd = attachedEnd(left ? 10 : 9)

        // The interior double team: the anchor stays on the shaded tackle and the climber leaves for the linebacker
        // nearest the double team.
        let inside = second.min { abs($0.width) < abs($1.width) }?.player
        block(combination.anchor, combination.tackle, .combo)
        block(combination.climber, combination.tackle, .combo, climbsTo: inside, shared: true)
        // The edge.
        if optionGive {
            // The read end is the quarterback's; the tackle works up to the next defender.
            unblocked.append(group.edge.id)
            taken.insert(group.edge.id)
            if let target = nextLevel() { block(group.tackle, target, .climb) }
        } else if let playsideEnd {
            if zone {
                // The end and tackle double the edge, and the tackle leaves for the playside linebacker.
                block(playsideEnd, group.edge, .combo)
                block(group.tackle, group.edge, .combo, climbsTo: nextLevel(), shared: true)
            } else {
                // The end takes the edge and the tackle works up.
                block(playsideEnd, group.edge, .edge)
                if let target = nextLevel() { block(group.tackle, target, .climb) }
            }
        } else {
            block(group.tackle, group.edge, .edge)
        }
        // The backside.
        if zone {
            block(backsideGuard, backsideTackleDefender, .cutoff)
            block(backsideTackle, backsideEdge, .cutoff)
            if let backsideEnd, let target = nextLevel() {
                // The end chips the backside end before working up.
                block(backsideEnd, backsideEdge, .chip, climbsTo: target, shared: true)
            }
            // The defender the runner reads for the cutback, if nobody was sent to him.
            if let cutback = second.last?.player, !taken.contains(cutback.id) {
                unblocked.append(cutback.id)
                taken.insert(cutback.id)
            }
        } else {
            if let target = nextLevel() { block(backsideGuard, target, .pull) }
            block(backsideTackle, backsideTackleDefender, .cutoff)
            if let backsideEnd { block(backsideEnd, backsideEdge, .cutoff) } else if !taken.contains(backsideEdge.id) {
                unblocked.append(backsideEdge.id)
                taken.insert(backsideEdge.id)
            }
        }
        return (blocks, unblocked)
    }

    /// Where a box player lines up, yards off the ball and yards across from the center (positive to the offense's right).
    static func alignment(of player: Athlete, in group: Formation, safetyDown: Bool) -> FieldPoint? {
        if let slot = group.offense.firstIndex(where: { $0.id == player.id }) {
            let widths: [Int: Double] = [2: -4.4, 3: -2.2, 4: 0, 5: 2.2, 6: 4.4, 9: -6.6, 10: 6.6]
            return widths[slot].map { FieldPoint(depth: -0.6, width: $0) }
        }
        guard let slot = group.defense.firstIndex(where: { $0.id == player.id }) else { return nil }
        let front: [Int: Double] = [0: 5.6, 1: 1.6, 2: -1.6, 3: -5.6]
        if let width = front[slot] { return FieldPoint(depth: 0.8, width: width) }
        let side = RunFitArrival.playSide(group)
        return RunFitArrival.fitters(in: group, safetyDown: safetyDown).first { $0.slot == slot }
            .map { FieldPoint(depth: $0.depth, width: $0.width * side) }
    }

    /// When each blocker reaches his man and when the man gets off, from the same line duel the front uses, each on the
    /// blocker's own stream. Where the run recorded the outcome (a defender who beat his block to the runner, a climbing
    /// block that sealed or did not), the record follows the run.
    static func time(_ blocks: [RunBlock], in group: Formation, read: RunRead?, safetyDown: Bool, zone: Bool, seed: UInt64) -> [RunBlock] {
        let players = group.offense + group.defense
        func player(_ id: Int) -> Athlete? { players.first { $0.id == id } }
        return blocks.map { block in
            var timed = block
            guard let blocker = player(block.blockerID), let defender = player(block.defenderID),
                  let from = alignment(of: blocker, in: group, safetyDown: safetyDown),
                  let to = alignment(of: defender, in: group, safetyDown: safetyDown) else { return timed }
            var draw = RandomSource(seed: seed ^ (UInt64(truncatingIfNeeded: blocker.id) &* 0x9fb21c651e98df25))
            let level = block.kind == .climb || block.kind == .pull
            let speed = 3.4 + blocker.skills.speed * 0.025
            let start = block.kind == .pull ? 0.6 : level ? 0.35 : 0.25
            let contact = start + max(0, from.distance(to: to) - LooseBall.reach) / speed
            let line = blocker.skills, front = defender.skills
            let edge = block.kind == .edge || level
            let anchor = edge && zone ? line.speed * 0.36 + line.technique * 0.64 : line.power * 0.50 + line.technique * 0.50
            let rush = edge ? front.speed * 0.39 + front.technique * 0.40 + front.power * 0.21
                : front.power * 0.46 + front.technique * 0.42 + front.speed * 0.12
            var shed: Double? = contact + max(0.2, 0.84 + (anchor - rush) * 0.008 + draw.unit() * 1.83)
            if let beat = read?.firstContact?.block, beat.blockerID == blocker.id, read?.firstContact?.defenderID == defender.id {
                shed = min(shed ?? .infinity, Double(beat.contactTenths) / 10)
            }
            if let climb = read?.climbingBlock, climb.blockerID == blocker.id, climb.linebackerID == (block.climbsTo ?? defender.id) {
                // A sealed climb has no linebacker contact, so it is never shed.
                shed = climb.contactTenths.map { min(shed ?? .infinity, Double($0) / 10) }
            }
            timed.contactTenths = Int((contact * 10).rounded())
            if let value = shed, value <= 6 { timed.shedTenths = max(timed.contactTenths ?? 0, Int((value * 10).rounded())) }
            return timed
        }
    }
}
