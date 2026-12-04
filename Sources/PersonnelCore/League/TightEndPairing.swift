import Foundation

/// Clubs build the tight end room as a pair: a receiving end beside an in-line blocker (#305). The second end plays
/// mostly in two-tight-end personnel, where the coordinator splits the two jobs (#104), so the club values him for the
/// job the lead end does not fill. Every read here is the observing club's: true ratings for its own players (#237),
/// its staff or scouting read for anyone else.
enum TightEndPair {
    static let jobs = PlayerRole.options(at: .te)
    static var inline: PlayerRole { jobs[0] }
    static var receiving: PlayerRole { jobs[1] }

    /// How much better this end fits the receiving job than the in-line job, in rating points, from the given read.
    static func receivingEdge(of player: Athlete, read: Skills) -> Double {
        var seen = player
        seen.skills = read
        return receiving.execution(on: seen) - inline.execution(on: seen)
    }

    /// The job the second end fills beside a lead end with this read.
    static func partnerRole(beside lead: Athlete, read: Skills) -> PlayerRole {
        receivingEdge(of: lead, read: read) >= 0 ? inline : receiving
    }

    /// How much the partner job matters to the offense: it plays mostly in two-tight-end personnel.
    static func weight(in plan: StaffPlan) -> Double { 0.6 + 0.6 * plan.twoTightEndRate }
}

/// The club's lead end, the job a partner fills beside him and how well its current room fills that job.
struct TightEndPairing {
    let lead: Int
    let partner: PlayerRole
    /// The club's best estimate for the partner job among its other ends. 43 (the league's vacancy baseline) when none.
    let current: Int
    let weight: Double

    /// The partner's value for a candidate the club reads at `fit` for the partner job, in the draft's value units.
    /// A candidate who would only match the current partner adds nothing.
    func draftValue(fit: Int) -> Double {
        let value = DraftCapital.competition(grade: fit, at: .te, seats: 2, incumbent: current, veteran: nil)
        return value > 0 ? value * weight : value
    }
}

extension Career {
    /// A club's tight end pairing from its own room. The lead is its best end for the scheme's preferred job.
    func tightEndPairing(for club: GameClub, room: [Athlete]) -> TightEndPairing? {
        let ends = room.filter { $0.position == .te }
        guard !ends.isEmpty else { return nil }
        let preferred = PlayerRole.preferred(at: .te, in: club.plan)
        let reads = Dictionary(uniqueKeysWithValues: ends.map { ($0.id, staffSkills(of: $0, for: club.id)) })
        let grades = Dictionary(uniqueKeysWithValues: ends.map { ($0.id, staffGrade(of: $0, for: club.id)) })
        func fit(_ role: PlayerRole, _ player: Athlete) -> Int {
            role.estimate(player, baseline: grades[player.id]!, read: reads[player.id]!)
        }
        let lead = ends.max { a, b in
            let x = fit(preferred, a), y = fit(preferred, b)
            return x == y ? a.id > b.id : x < y
        }!
        let partner = TightEndPair.partnerRole(beside: lead, read: reads[lead.id]!)
        let current = ends.filter { $0.id != lead.id }.map { fit(partner, $0) }.max() ?? 43
        return TightEndPairing(lead: lead.id, partner: partner, current: current, weight: TightEndPair.weight(in: club.plan))
    }
}
