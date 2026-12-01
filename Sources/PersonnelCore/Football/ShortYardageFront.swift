import Foundation

/// The defense aligns before the staff's run/pass choice. The runner's track is
/// recorded only on a carry, and the option's unblocked end is never given a blocker.
public struct ShortYardageFront: Codable, Equatable {
    public enum Track: String, Codable { case inside = "Inside", outside = "Outside" }
    public let yardsToGoal: Int
    public let shortDown, pinched, adjusted: Bool
    public var goalLine: Bool { yardsToGoal <= 10 }
    public private(set) var track: Track?
    public private(set) var blockerID, defenderID: Int?
    public struct PerimeterBlock: Codable, Equatable {
        public let blockerID, defenderID: Int

        func leverage(in group: Formation) -> Double {
            guard let attached = group.offense.first(where: { $0.id == blockerID }),
                  let force = group.defense.first(where: { $0.id == defenderID }) else { return 0 }
            let seal = attached.skills.power * 0.45 + attached.skills.technique * 0.35 + attached.skills.speed * 0.20
            let shed = force.skills.power * 0.45 + force.skills.awareness * 0.35 + force.skills.speed * 0.20
            return min(0.16, max(-0.16, (seal - shed) * 0.005))
        }
    }
    public private(set) var perimeterBlock: PerimeterBlock?

    static func applies(down: Int, distance: Int, spot: Int) -> Bool {
        (down >= 3 && (1...2).contains(distance)) || spot >= 90
    }

    /// With room beyond the sticks the defense can play at its ordinary depth.
    /// In goal-to-go the front closes progressively as the end line comes nearer.
    private var proximity: Double { goalLine ? 1 / Double(max(1, yardsToGoal)) : 0 }
    var alignmentWeight: Double {
        shortDown ? 1 : min(1, max(0, Double(11 - yardsToGoal) / 7))
    }

    init(yardsToGoal: Int, shortDown: Bool, group: Formation, plan: StaffPlan, recent: ArraySlice<PlayEvent>, offenseID: Int, draw: Double) {
        self.yardsToGoal = yardsToGoal
        self.shortDown = shortDown
        let compression = yardsToGoal <= 10 ? 1 / Double(max(1, yardsToGoal)) : 0
        let base = 0.44 + compression * 0.13 + (group.personnel.twoTightEnds ? 0.10 : 0)
            + (group.personnel.nickel ? -0.03 : 0.05) + (plan.defense == .press ? 0.05 : 0)
        var gains = 0
        for play in recent where play.offenseID == offenseID && (play.firstDown || (play.scoringTeam == offenseID && play.points >= 6)) {
            if let track = play.shortYardage?.track { gains += track == .inside ? 1 : -1 }
        }
        let adjustment = Double(max(-2, min(2, gains))) * 0.13 * (plan.defensiveAdaptation ?? 0.5)
        pinched = draw < min(0.94, max(0.08, base + adjustment))
        adjusted = pinched != (draw < base)
    }

    mutating func assign(in group: Formation, zone: Bool, option: ReadOption?, draw: Double) {
        perimeterBlock = nil
        blockerID = nil
        defenderID = nil
        let back = group.back.skills, end = group.edge
        let width = end.style.vertical
        let outsideShare = (zone ? 0.45 : 0.25) + (pinched ? 0.10 : 0)
            + (back.speed - back.power) * 0.003 - (width - 0.5) * 0.16
        let outside = option.map(\.kept) ?? (draw < min(0.72, max(0.12, outsideShare)))
        track = outside ? .outside : .inside
        guard option?.kept != true else { return }
        if outside {
            blockerID = group.tackle.id
            defenderID = end.id
            if option == nil && group.personnel.twoTightEnds {
                let left = group.tackle.id == group.offense[2].id
                let attached = group.offense[left ? 9 : 10]
                // Use the same playside shoulder as the second-level run fit.
                let shoulder = left ? 5 : (group.personnel.nickel ? 4 : 6)
                let force = group.defense[shoulder]
                if attached.position == .te, [.lb, .s, .cb].contains(force.position) {
                    perimeterBlock = PerimeterBlock(blockerID: attached.id, defenderID: force.id)
                }
            }
        } else {
            let left = end.id == group.defense[3].id
            blockerID = group.offense[left ? 3 : 5].id
            defenderID = group.defense[left ? 2 : 1].id
        }
    }

    mutating func assignSneak(_ gap: QuarterbackSneak.Gap) {
        perimeterBlock = nil
        track = .inside
        blockerID = gap.center.id
        defenderID = gap.tackle.id
    }

    /// Replace the usual whole-line average with the block at the runner's track.
    func lane(in group: Formation) -> Double {
        if track == .outside {
            let tackle = group.tackle.skills, end = group.edge.skills
            let reach = tackle.speed * 0.45 + tackle.technique * 0.55
            let contain = end.power * 0.55 + end.speed * 0.45
            return (reach - contain) * 0.008 + (group.back.skills.speed - end.speed) * 0.002
                - 0.09 - proximity * 0.11 - (group.edge.style.vertical - 0.5) * 0.34 + (pinched ? 0.05 : 0)
                + (perimeterBlock?.leverage(in: group) ?? 0)
        }
        let left = group.edge.id == group.defense[3].id
        let guardSkills = group.offense[left ? 3 : 5].skills, center = group.offense[4].skills
        let tackle = group.defense[left ? 2 : 1].skills, linebacker = group.defense[left ? 5 : 4].skills
        let drive = center.power * 0.23 + center.technique * 0.20 + guardSkills.power * 0.34 + guardSkills.technique * 0.23
        let hold = tackle.power * 0.49 + tackle.technique * 0.23 + linebacker.power * 0.17 + linebacker.awareness * 0.11
        let padLevel = (group.back.skills.power - tackle.power) * 0.0025
        return (drive - hold) * 0.009 + padLevel - 0.055 - proximity * 0.12 - (pinched ? 0.16 : 0)
    }

    var contactDepthCost: Double {
        let space = 0.64 + proximity * 1.14
        return alignmentWeight * (space + (pinched ? (track == .inside ? 0.55 : -0.20) : 0))
    }

    func keeperSpace(against edge: ReadOption.Edge, scraped: Bool) -> Double {
        let compression = 0.55 + proximity * 1.25
        if edge == .contain { return alignmentWeight * (-compression - 0.85) }
        if scraped { return alignmentWeight * (-compression - 0.35) }
        return alignmentWeight * (-compression + (pinched ? 0.95 : 0))
    }
}
