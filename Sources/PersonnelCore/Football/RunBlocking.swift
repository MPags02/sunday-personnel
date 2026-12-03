import Foundation

/// One box assignment on a designed handoff: who the call asks a blocker to take. The record does not change the
/// run; the engine still resolves the run from its own line battle. Older gamebooks did not chart assignments.
public struct RunBlock: Codable, Equatable {
    public enum Kind: String, Codable {
        /// The playside tackle on the end, the matchup the engine already resolves.
        case edge
        /// The interior double team's anchor on the shaded tackle.
        case combo
        /// A blocker working up to a second-level defender: the double team's climber, an uncovered tackle or an end.
        case climb
        /// The backside guard pulling to a playside linebacker on a downhill run.
        case pull
        /// A backside blocker keeping his man from chasing the play.
        case cutoff
    }
    public let blockerID, defenderID: Int
    public let kind: Kind
    /// Tenths of a second from the snap until the blocker reaches his man, and until the defender gets off the block.
    /// No shed time means he was still blocked six seconds after the snap. Plays charted before blocks were timed have neither.
    public var contactTenths: Int? = nil
    public var shedTenths: Int? = nil
}

/// The box assignments for a handoff, from the formation, the called concept and the interior double team the run
/// already chose. No draw: the same formation and call always give the same assignments.
enum RunBlocking {
    static func assign(in group: Formation, zone: Bool, optionGive: Bool,
                       combination: RunFrontContact.Combination, safetyDown: Bool) -> [RunBlock] {
        let left = group.tackle.id == group.offense[2].id
        let offense = group.offense, defense = group.defense
        let backsideGuard = offense[left ? 5 : 3], backsideTackle = offense[left ? 6 : 2]
        let backsideTackleDefender = defense[left ? 1 : 2], backsideEdge = defense[left ? 0 : 3]
        var blocks: [RunBlock] = []
        var taken = Set<Int>()
        func block(_ blocker: Athlete, _ defender: Athlete, _ kind: RunBlock.Kind) {
            guard !taken.contains(defender.id), !blocks.contains(where: { $0.blockerID == blocker.id }) else { return }
            taken.insert(defender.id)
            blocks.append(RunBlock(blockerID: blocker.id, defenderID: defender.id, kind: kind))
        }
        // Second-level defenders, playside first, as the run's fit places them.
        let side = RunFitArrival.playSide(group)
        let second = RunFitArrival.fitters(in: group, safetyDown: safetyDown)
            .filter { defense.indices.contains($0.slot) }
            .sorted { $0.width > $1.width }
            .map { (player: defense[$0.slot], width: $0.width * side) }
        func climb(_ blocker: Athlete, _ kind: RunBlock.Kind) {
            guard let target = second.first(where: { !taken.contains($0.player.id) }) else { return }
            block(blocker, target.player, kind)
        }

        // The read end on an option give is left unblocked by design; the tackle climbs instead.
        if !optionGive { block(group.tackle, group.edge, .edge) }
        block(combination.anchor, combination.tackle, .combo)
        // The climber works to the linebacker nearest the double team.
        if let inside = second.min(by: { abs($0.width) < abs($1.width) }) { block(combination.climber, inside.player, .climb) }
        if optionGive { climb(group.tackle, .climb) }
        let personnel = group.personnel.offenseSlots
        func attachedEnd(_ slot: Int) -> Athlete? { personnel.indices.contains(slot) && personnel[slot] == .te ? offense[slot] : nil }
        let playsideEnd = attachedEnd(left ? 9 : 10), backsideEnd = attachedEnd(left ? 10 : 9)
        if zone {
            if let playsideEnd { climb(playsideEnd, .climb) }
            block(backsideGuard, backsideTackleDefender, .cutoff)
            block(backsideTackle, backsideEdge, .cutoff)
        } else {
            climb(backsideGuard, .pull)
            if let playsideEnd { climb(playsideEnd, .climb) }
            block(backsideTackle, backsideTackleDefender, .cutoff)
        }
        if let backsideEnd { block(backsideEnd, backsideEdge, .cutoff) }
        return blocks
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
            if let climb = read?.climbingBlock, climb.blockerID == blocker.id, climb.linebackerID == defender.id {
                // A sealed climb has no linebacker contact, so it is never shed.
                shed = climb.contactTenths.map { min(shed ?? .infinity, Double($0) / 10) }
            }
            timed.contactTenths = Int((contact * 10).rounded())
            if let value = shed, value <= 6 { timed.shedTenths = max(timed.contactTenths ?? 0, Int((value * 10).rounded())) }
            return timed
        }
    }
}
