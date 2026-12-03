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
}
