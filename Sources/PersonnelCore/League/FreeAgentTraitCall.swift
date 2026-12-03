import Foundation

/// A free agent's strongest observed trait and the biggest open question in one club's report.
/// The trait is the club's read of the skill, among the skills its recent game film tests often.
/// The question is the skill the recent film tests least. Nothing here reads a hidden rating.
public struct FreeAgentTraitCall: Equatable {
    public struct Sample: Equatable {
        public let label: String
        public let count: Int
        public let unit: String
        var description: String { count == 0 ? "\(label) · not tested on recent film" : "\(label) · \(count) \(unit)" }
    }
    /// Nil when no skill has enough recent film to name a strength.
    public let strength: Sample?
    public let question: Sample?

    /// Film below this many charted chances leaves a skill an open question.
    static let establishedSample = 40

    public var lines: [String] {
        var out: [String] = []
        if let strength { out.append("Strongest observed trait · " + strength.description) }
        else { out.append("Strongest observed trait · Not enough recent film to name one") }
        if let question { out.append("Biggest open question · " + question.description) }
        return out
    }
}

extension PersonnelSkill {
    /// How many chances in a player's charted film test this skill at his position, and what they are.
    /// Lines recorded before a chart existed contribute nothing, so an older save shows only what it filed.
    func filmSample(at position: Position, in line: PlayerLine) -> (count: Int, unit: String) {
        let film = line.film
        let passBlocks = film?.passBlocks ?? 0
        let lineRunSnaps = max(0, line.snaps - (line.linePassSnaps ?? line.snaps))
        switch position {
        case .qb:
            switch self {
            case .power: return (film?.deepAttempts ?? 0, "deep throws")
            case .speed: return (line.rushes, "runs")
            default: return (line.attempts, "pass attempts")
            }
        case .wr, .te:
            switch self {
            case .hands: return (film?.catchableTargets ?? 0, "catchable throws")
            case .power where position == .te: return (passBlocks, "pass-blocking snaps")
            case .power: return (line.catches, "catches")
            default: return (film?.firstReads ?? 0, "charted first reads")
            }
        case .rb:
            switch self {
            case .hands: return (line.targets + line.rushes, "touches and targets")
            default: return (line.rushes, "carries")
            }
        case .ot, .og, .c:
            return self == .speed ? (lineRunSnaps, "run-blocking snaps") : (passBlocks, "charted pass blocks")
        case .edge, .dt:
            let rushes = film?.rushOpportunities ?? 0
            switch self {
            case .technique, .speed: return (rushes, "charted pass rushes")
            default: return (max(0, line.snaps - rushes), "run-defense snaps")
            }
        case .cb, .s, .lb:
            let reads = film?.coverageReads ?? 0
            switch self {
            case .power: return (line.runContacts?.contacts ?? 0, "charted run contacts")
            default: return (reads, "charted coverage snaps")
            }
        case .k, .p:
            return position == .k ? (line.fieldGoalAttempts, "field goal tries") : (line.snaps, "kicking snaps")
        }
    }
}

public extension Career {
    /// The club's trait-level call on a veteran, from the recent game film (this season and last) every club can study
    /// and the club's own read of each skill. A player on the club's roster last season is read exactly.
    func freeAgentTraitCall(for player: Athlete, observer: Int) -> FreeAgentTraitCall {
        let lines = [statistics[player.id], market?.lastSeason[player.id]].compactMap { $0 }
        let read = staffSkills(of: player, for: observer)
        let samples = PersonnelSkill.report(at: player.position).filter { $0.0 != .stamina }.map { skill, label in
            let counts = lines.map { skill.filmSample(at: player.position, in: $0) }
            return (skill: skill, sample: FreeAgentTraitCall.Sample(label: label, count: counts.reduce(0) { $0 + $1.count },
                                                                     unit: counts.first?.unit ?? skill.filmSample(at: player.position, in: PlayerLine()).unit))
        }
        let established = samples.filter { $0.sample.count >= FreeAgentTraitCall.establishedSample }
        let strength = established.max { lhs, rhs in
            let l = read[keyPath: lhs.skill.key], r = read[keyPath: rhs.skill.key]
            return l == r ? lhs.skill.rawValue > rhs.skill.rawValue : l < r
        }
        // A skill the club has already given a closer look is no longer its open question (#193).
        let studied = Set(closerLooks(by: observer, on: player.id).map(\.skill))
        let remaining = samples.filter { $0.skill != strength?.skill && !studied.contains($0.skill.rawValue) }
        let question = remaining.min { lhs, rhs in
            lhs.sample.count == rhs.sample.count ? lhs.skill.rawValue < rhs.skill.rawValue : lhs.sample.count < rhs.sample.count
        }
        return FreeAgentTraitCall(strength: strength?.sample, question: question?.sample)
    }
}
