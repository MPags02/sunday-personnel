import Foundation

/// A quarterback's check from a called pass to a handoff behind his two tight ends (or, since #420, any heavier group)
/// when he counts fewer defenders in the box than he has blockers (#31). The coordinator's call stays the pass; the check is a run the staff installs
/// with it, and the quarterback decides at the line. The run is then resolved like any other handoff: the light box
/// helps only through the fits the engine already gives the defense on the field. Older gamebooks have no checks.
public struct RunCheck: Codable, Equatable {
    /// Defenders the quarterback had to account for in the box: the front, the linebackers and a safety walked down.
    public let box: Int
    /// The front was not light. The quarterback took a walked-out linebacker or a late safety for a light box.
    public let misread: Bool
    /// The playside tight end and the defender the run's block chart gave him, once the run is charted.
    public internal(set) var endID: Int?
    public internal(set) var defenderID: Int?
    /// Whether that end kept his man off the runner. Nil when the end had no charted man.
    public internal(set) var sealed: Bool?

    /// Blockers on a handoff from two tight ends: five linemen and both ends.
    static let blockers = 7

    /// Blockers on a handoff from a heavier group (#420): five linemen, each attached end and a lead back. Nil for a
    /// group with three receivers, or when an emergency fill leaves a slot without its own position.
    static func blockers(in group: Formation) -> Int? {
        let slots = group.personnel.offenseSlots
        guard group.personnel.twoReceivers, group.back.position == .rb else { return nil }
        let extra = (8...10).filter { slots[$0] == .te || slots[$0] == .rb }
        guard extra.allSatisfy({ group.offense[$0].position == slots[$0] }) else { return nil }
        return 5 + extra.count
    }

    /// Early downs in a game still played on its merits. A two-minute chase or a big late deficit keeps the pass.
    static func applies(quarter: Int, seconds: Int, margin: Int, down: Int, distance: Int) -> Bool {
        let chasing = (quarter == 2 || quarter >= 4) && seconds <= 120 && margin <= 0
        let lateDeficit = quarter >= 4 && margin <= -9
        return down <= 2 && distance >= 3 && distance <= 12 && !chasing && !lateDeficit
    }

    static func box(in group: Formation, safetyDown: Bool) -> Int {
        let front = group.personnel.defenseSlots.filter { $0 == .edge || $0 == .dt || $0 == .lb }.count
        return front + (safetyDown ? 1 : 0)
    }

    /// The quarterback's check on a called pass, from his own stream. Nil keeps the pass.
    /// - Recognition: the quarterback's own awareness, judged exactly as his club judges him.
    /// - Authority: how much freedom the coordinator gives at the line, from his adaptability, and how many of his
    ///   pass calls carry a run check at all, from his system.
    /// - Value: the staff's read of the run matchup it would check into, the line against the opponent's inside
    ///   pursuit (as the staff reads those defenders) and its own back.
    /// A quarterback who misjudges a full box can still check, more often when his awareness is low.
    static func call(group: Formation, safetyDown: Bool, staff: StaffPlan, draw: Double) -> RunCheck? {
        guard let blockers = blockers(in: group) else { return nil }
        let count = box(in: group, safetyDown: safetyDown)
        let light = count < blockers
        let recognition = min(0.95, max(0.15, 0.55 + (group.passer.skills.awareness - 75) * 0.02))
        let authority = 0.40 + 0.50 * (staff.adaptation ?? 0.5)
        let read = [1, 2, 4, 5].map { group.offenseRead(group.defense[$0]) }
        let pursuit = ((read[0].power + read[1].technique) / 2 + read[2].awareness + read[3].speed) / 3
        let back = group.back.skills
        let runner = back.technique * 0.4 + back.speed * 0.3 + back.awareness * 0.3
        let value = min(0.90, max(0.10, 0.50 + (group.runBlock - pursuit) * 0.02 + (runner - 72) * 0.01))
        // Not every pass in the plan carries a run check. A run-first system tags more of them.
        let tagged: Double
        switch staff.offense {
        case .zone: tagged = 0.45
        case .protected: tagged = 0.40
        case .quick: tagged = 0.30
        case .spread: tagged = 0.25
        }
        let chance = (light ? recognition : (1 - recognition) * 0.12) * authority * value * tagged
        guard draw < chance else { return nil }
        return RunCheck(box: count, misread: !light)
    }

    /// Follow the playside end on the run's block chart. With no second-level defender left for him, the end has no
    /// charted man. Otherwise his man is sealed when he neither made first contact nor the tackle.
    mutating func trace(_ play: PlayEvent, in group: Formation) {
        let left = group.tackle.id == group.offense[2].id
        // In 22 the wing is the right end; in 21 the lead back takes the right end's place (#420).
        let slots = group.personnel.offenseSlots
        let right = slots[10] == .rb && slots[8] == .te ? 8 : 10
        let end = group.offense[left ? 9 : right]
        endID = end.id
        guard let block = play.runBlocks?.first(where: { $0.blockerID == end.id }) else { return }
        // A chipping end's man is the second-level defender he leaves for.
        let man = block.climbsTo ?? block.defenderID
        defenderID = man
        let reached = play.runRead?.firstContact?.defenderID == man
            || play.tackle?.playerID == man || play.tackle?.assistID == man
        sealed = !reached
    }
}
