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
        /// A second back in 21 personnel leading the ball carrier through the hole onto a second-level defender (#420).
        case lead
    }
    public let blockerID, defenderID: Int
    public let kind: Kind
    /// Tenths of a second from the snap until the blocker reaches his man, and until the defender gets off the block.
    /// No shed time means he was still blocked six seconds after the snap. Plays charted before blocks were timed have neither.
    public var contactTenths: Int? = nil
    public var shedTenths: Int? = nil
    /// The second-level defender a double team's climber or a chipping end leaves for. Older plays have none.
    public var climbsTo: Int? = nil
    /// When he leaves the man he is charted on for that defender. His contact and shed times are then with the second-level
    /// defender. Plays charted before double teams were timed have none.
    public var climbTenths: Int? = nil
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
        // Second-level defenders, playside first, as the run's fit places them. The fit's widths are across the field
        // (positive to the offense's right), so the play side orders them.
        let side = RunFitArrival.playSide(group)
        let second = RunFitArrival.fitters(in: group, safetyDown: safetyDown)
            .filter { defense.indices.contains($0.slot) }
            .sorted { $0.width * side > $1.width * side }
            .map { (player: defense[$0.slot], width: $0.width) }
        func nextLevel() -> Athlete? { second.first { !taken.contains($0.player.id) }?.player }
        let personnel = group.personnel.offenseSlots
        func attachedEnd(_ slot: Int) -> Athlete? { personnel.indices.contains(slot) && personnel[slot] == .te ? offense[slot] : nil }
        // The right end is the second tight end, or in 22 personnel the wing, who sets up there (#420). In 13 personnel
        // the wing is a third blocker on the right.
        let rightEnd = attachedEnd(10) ?? attachedEnd(8)
        let wing = rightEnd?.id == offense[8].id ? nil : attachedEnd(8)
        let playsideEnd = left ? attachedEnd(9) : rightEnd, backsideEnd = left ? rightEnd : attachedEnd(9)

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
        // A wing end on the play side climbs to the next second-level defender (#420).
        if !optionGive, !left, let wing, let target = nextLevel() {
            block(wing, target, .climb)
        }
        // A lead back in 21 personnel takes the playside second-level defender the front side left, ahead of any
        // backside puller (#420).
        if !optionGive, let slot = group.personnel.leadBackSlot, let target = nextLevel() {
            block(offense[slot], target, .lead)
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
            // A lead back sets up behind the quarterback, in front of the ball carrier.
            if slot == group.personnel.leadBackSlot { return FieldPoint(depth: -4.2, width: 0) }
            let widths: [Int: Double] = [2: -4.4, 3: -2.2, 4: 0, 5: 2.2, 6: 4.4, 9: -6.6, 10: 6.6]
            // A wing end sets up off the right end's outside hip, or on the line where he is the right end (#420).
            let slots = group.personnel.offenseSlots
            if slot == 8 && slots[8] == .te {
                return slots[10] == .te ? FieldPoint(depth: -1.0, width: 8.6) : FieldPoint(depth: -0.6, width: 6.6)
            }
            return widths[slot].map { FieldPoint(depth: -0.6, width: $0) }
        }
        guard let slot = group.defense.firstIndex(where: { $0.id == player.id }) else { return nil }
        let front: [Int: Double] = [0: 5.6, 1: 1.6, 2: -1.6, 3: -5.6]
        if let width = front[slot] { return FieldPoint(depth: 0.8, width: width) }
        // The fit's alignments are already across the field.
        return RunFitArrival.fitters(in: group, safetyDown: safetyDown).first { $0.slot == slot }
            .map { FieldPoint(depth: $0.depth, width: $0.width) }
    }

    /// When each blocker reaches his man and when the man gets off, from the same line duel the front uses, each on the
    /// blocker's own stream. Where the run recorded the outcome (a defender who beat his block to the runner, a climbing
    /// block that sealed or did not), the record follows the run.
    static func time(_ blocks: [RunBlock], in group: Formation, read: RunRead?, safetyDown: Bool, zone: Bool, seed: UInt64) -> [RunBlock] {
        let players = group.offense + group.defense
        func player(_ id: Int) -> Athlete? { players.first { $0.id == id } }
        func spot(_ athlete: Athlete) -> FieldPoint? { alignment(of: athlete, in: group, safetyDown: safetyDown) }
        func stream(_ blocker: Athlete) -> RandomSource { RandomSource(seed: seed ^ (UInt64(truncatingIfNeeded: blocker.id) &* 0x9fb21c651e98df25)) }
        func speed(_ blocker: Athlete) -> Double { 3.4 + blocker.skills.speed * 0.025 }
        // The same line duel the front uses: how long the defender needs to get off once the blocker is on him.
        func anchor(_ blocker: Athlete, edge: Bool) -> Double {
            let line = blocker.skills
            return edge && zone ? line.speed * 0.36 + line.technique * 0.64 : line.power * 0.50 + line.technique * 0.50
        }
        func rush(_ defender: Athlete, edge: Bool) -> Double {
            let front = defender.skills
            return edge ? front.speed * 0.39 + front.technique * 0.40 + front.power * 0.21
                : front.power * 0.46 + front.technique * 0.42 + front.speed * 0.12
        }
        func hold(_ anchor: Double, _ rush: Double, reaction: Double) -> Double { max(0.2, 0.84 + (anchor - rush) * 0.008 + reaction * 1.83) }
        func reach(_ blocker: Athlete, _ defender: Athlete, start: Double) -> Double? {
            guard let from = spot(blocker), let to = spot(defender) else { return nil }
            return start + max(0, from.distance(to: to) - LooseBall.reach) / speed(blocker)
        }
        /// A climber stays on the double team until his linebacker commits (his read) and at least until the first step is
        /// stopped; a chipping end hits briefly. Then he works up to the linebacker. Each from the blocker's own stream.
        struct Climb { let leave, contact, shed: Double }
        func climb(_ block: RunBlock) -> Climb? {
            guard let blocker = player(block.blockerID), let onLine = player(block.defenderID), let target = block.climbsTo.flatMap(player),
                  let first = reach(blocker, onLine, start: 0.25), let from = spot(onLine), let to = spot(target) else { return nil }
            var draw = stream(blocker)
            let reaction = draw.unit(), read = draw.unit()
            let leave = block.kind == .chip ? first + 0.3 + read * 0.3
                : max(first + 0.4, HandoffGapRead.trigger(target, unit: read))
            let contact = leave + max(0, from.distance(to: to) - LooseBall.reach) / speed(blocker)
            return Climb(leave: leave, contact: contact, shed: contact + hold(anchor(blocker, edge: true), rush(target, edge: true), reaction: reaction))
        }
        return blocks.map { block in
            var timed = block
            guard let blocker = player(block.blockerID), let defender = player(block.defenderID) else { return timed }
            var contact: Double, shed: Double?
            var secondLevel = defender
            if let up = climb(block) {
                timed.climbTenths = Int((up.leave * 10).rounded())
                (contact, shed) = (up.contact, up.shed)
                secondLevel = block.climbsTo.flatMap(player) ?? defender
            } else {
                let level = block.kind == .climb || block.kind == .pull || block.kind == .lead
                guard let reached = reach(blocker, defender, start: block.kind == .pull ? 0.6 : level ? 0.35 : 0.25) else { return timed }
                contact = reached
                var draw = stream(blocker)
                let edge = block.kind == .edge || level
                let own = anchor(blocker, edge: edge), against = rush(defender, edge: edge), reaction = draw.unit()
                shed = contact + hold(own, against, reaction: reaction)
                // A double team: the pair holds him together until the partner leaves, then the anchor is alone.
                if block.kind == .combo, let partner = blocks.first(where: { $0.defenderID == block.defenderID && $0.climbsTo != nil
                                                                                 && $0.blockerID != block.blockerID }),
                   let helper = player(partner.blockerID), let leaves = climb(partner)?.leave {
                    let help = anchor(helper, edge: edge)
                    let alone = hold(own, against, reaction: reaction)
                    let doubled = hold(max(own, help) + 0.5 * min(own, help), against, reaction: reaction)
                    // While doubled he gets off only as fast as the pair lets him: the anchor's own hold over the pair's.
                    let progress = max(0, leaves - contact) * alone / doubled
                    shed = contact + doubled <= leaves ? contact + doubled : leaves + max(0.2, alone - progress)
                }
            }
            if let beat = read?.firstContact?.block, beat.blockerID == blocker.id, read?.firstContact?.defenderID == secondLevel.id {
                shed = min(shed ?? .infinity, Double(beat.contactTenths) / 10)
            }
            if let up = read?.climbingBlock, up.blockerID == blocker.id, up.linebackerID == secondLevel.id {
                // A sealed climb has no linebacker contact, so it is never shed.
                shed = up.contactTenths.map { min(shed ?? .infinity, Double($0) / 10) }
            }
            timed.contactTenths = max(timed.climbTenths ?? 0, Int((contact * 10).rounded()))
            if let value = shed, value <= 6 { timed.shedTenths = max(timed.contactTenths ?? 0, Int((value * 10).rounded())) }
            return timed
        }
    }
}
