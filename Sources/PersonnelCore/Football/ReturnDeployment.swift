public enum ReturnDuty: String, CaseIterable {
    case kickoff = "KR", punt = "PR"

    public var title: String { self == .kickoff ? "Kick returns" : "Punt returns" }
    public static let positions: [Position] = [.wr, .rb, .cb, .s]

    func ability(of player: Athlete, nearGoal: Bool = false) -> Double {
        ability(of: player, skills: player.skills, nearGoal: nearGoal)
    }

    /// The same judgment from another club's read of the player's skills.
    func ability(of player: Athlete, skills s: Skills, nearGoal: Bool = false) -> Double {
        switch self {
        case .kickoff:
            // Read the first lane and carry speed through contact.
            let fit = 0.46 * s.speed + 0.23 * s.awareness + 0.19 * s.power + 0.12 * s.hands
            // Receivers and backs regularly track and carry the ball in the open field.
            switch player.position {
            case .wr: return fit + 8
            case .rb: return fit + 4
            case .s: return fit - 13
            default: return fit - 4
            }
        case .punt:
            // Track the descending ball and judge the closing coverage before turning upfield.
            let fit = nearGoal
                ? 0.16 * s.speed + 0.48 * s.hands + 0.30 * s.awareness + 0.06 * s.technique
                : 0.41 * s.speed + 0.34 * s.hands + 0.19 * s.awareness + 0.06 * s.technique
            switch player.position {
            case .wr: return fit + 15
            case .rb: return fit - 5
            case .s: return fit - 14
            default: return fit - 1
            }
        }
    }
}

private struct ReturnCandidate {
    let player: Athlete
    let value: Double
}

extension AvailableRoster {
    /// The staff can use a starter who is clearly better than the other healthy returners.
    /// Its next series also needs the players carrying the heaviest scrimmage assignments.
    func returner(for duty: ReturnDuty, wear: [Int: Double] = [:], nearGoal: Bool = false) -> Athlete {
        choices(for: duty, wear: wear, nearGoal: nearGoal).first.player
    }

    /// The kicking team aims away from the returner it judges more dangerous, through its own staff read.
    func kickoffReceivers(wear: [Int: Double], kicker: Athlete, kickingRead: [Int: Skills]? = nil,
                          seed: UInt64) -> (fielding: Athlete, partner: Athlete?) {
        let choices = choices(for: .kickoff, wear: wear, nearGoal: false)
        guard let second = choices.second, choices.first.value - second.value <= 10 else {
            return (choices.first.player, nil)
        }
        let lead = choices.first.player
        func judged(_ player: Athlete) -> Double {
            ReturnDuty.kickoff.ability(of: player, skills: kickingRead?[player.id] ?? player.skills)
        }
        let difference = judged(lead) - judged(second.player)
        let placement = 0.36 + (kicker.skills.technique - 65) * 0.002 + difference * 0.006
        var direction = RandomSource(seed: seed ^ 0x8d23c790f51ba64e)
        return direction.unit() < min(0.52, max(0.23, placement)) ? (second.player, lead) : (lead, second.player)
    }

    private func choices(for duty: ReturnDuty, wear: [Int: Double], nearGoal: Bool) -> (first: ReturnCandidate, second: ReturnCandidate?) {
        var first: ReturnCandidate?
        var second: ReturnCandidate?
        let requested = club.returnerID(for: duty)
        var assigned, tired: ReturnCandidate?
        for position in ReturnDuty.positions {
            let group = byPosition[position] ?? []
            for (rank, player) in group.enumerated() {
                let role: Double
                switch (position, rank) {
                case (.rb, 0):
                    let relief = group.dropFirst().first?.grade ?? 40
                    role = 22 + min(6, max(0, Double(player.grade - relief) * 0.25))
                case (.rb, 1): role = 4
                case (.wr, 0): role = 24
                case (.wr, 1): role = 20
                case (.wr, 2): role = club.plan.offense == .protected ? 7 : 14
                case (.cb, 0), (.cb, 1), (.s, 0), (.s, 1): role = 23
                case (.cb, 2): role = 6 + 10 * club.plan.baseNickelRate
                default: role = 0
                }
                let work = club.plan.scrimmageLoad?[player.id] ?? 0
                // A punt returner can protect the next series by signaling a fair catch.
                let seriesWork = role + 12 * work
                let deploymentCost = duty == .punt ? 0.78 * seriesWork : seriesWork
                let value = duty.ability(of: player, nearGoal: nearGoal) - deploymentCost - 5 * wear[player.id, default: 0]
                if player.id == requested {
                    let appointment = ReturnCandidate(player: player, value: value)
                    if wear[player.id, default: 0] < rotationThresholds[player.id, default: 0.85] { assigned = appointment }
                    else { tired = appointment }
                    continue
                }
                if value > (first?.value ?? -Double.infinity) {
                    second = first
                    first = ReturnCandidate(player: player, value: value)
                } else if value > (second?.value ?? -Double.infinity) {
                    second = ReturnCandidate(player: player, value: value)
                }
            }
        }
        if let assigned { return (assigned, first) }
        if let first { return (first, second) }
        if let tired { return (tired, nil) }
        let fieldPlayers = healthy.filter { !$0.position.protectOnEmergencyDuty }
        let cover = (fieldPlayers.isEmpty ? healthy : fieldPlayers).max { duty.ability(of: $0) < duty.ability(of: $1) }!
        return (ReturnCandidate(player: cover, value: duty.ability(of: cover)), nil)
    }
}
