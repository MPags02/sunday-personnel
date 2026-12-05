import Foundation

enum SpecialTeamsUnit {
    case kickProtection, kickRush, puntCoverage, puntReturn, kickoffCoverage, kickoffReturn

    var slots: [Position] {
        switch self {
        case .kickProtection: return [.k, .p, .c, .og, .og, .ot, .ot, .ot, .og, .te, .te]
        case .kickRush: return [.dt, .dt, .edge, .edge, .lb, .lb, .lb, .s, .s, .cb, .cb]
        case .puntCoverage: return [.p, .c, .cb, .wr, .lb, .lb, .te, .s, .rb, .edge, .te]
        case .puntReturn: return [.wr, .cb, .cb, .s, .s, .lb, .lb, .edge, .edge, .dt, .te]
        case .kickoffCoverage: return [.k, .cb, .cb, .s, .s, .lb, .lb, .lb, .wr, .te, .edge]
        case .kickoffReturn: return [.wr, .rb, .te, .te, .lb, .lb, .lb, .s, .s, .cb, .rb]
        }
    }

    static let puntGunnerSlots = 2...3
}

extension AvailableRoster {
    func specialTeams(_ duty: SpecialTeamsUnit, specialist: Athlete? = nil, partner: Athlete? = nil,
                      wear: [Int: Double] = [:], ordinaryKickoff: Bool = true) -> [Athlete] {
        var assigned: [Int: Athlete] = [:]
        if let specialist { assigned[0] = specialist }
        if duty == .kickProtection {
            let quarterbacks = byPosition[.qb] ?? []
            // The punter holds unless he is kicking. A reserve quarterback can handle the exchange.
            assigned[1] = byPosition[.p]?.first { $0.id != specialist?.id }
                ?? quarterbacks.dropFirst().first { $0.id != specialist?.id }
                ?? quarterbacks.first { $0.id != specialist?.id }
                ?? byPosition[.wr]?.first { $0.id != specialist?.id }
        }
        if duty == .kickProtection || duty == .puntCoverage {
            // Teams carry centers on the depth chart. The reserve center handles the long snaps.
            let available = (byPosition[.c] ?? []).filter { center in !assigned.values.contains { $0.id == center.id } }
            assigned[duty == .kickProtection ? 2 : 1] = available.dropFirst().first ?? available.first
        }
        if duty == .kickoffReturn, let partner { assigned[1] = partner }
        let traveling = duty != .kickProtection && duty != .kickRush
        let corners = byPosition[.cb] ?? []
        func cornerCost(_ rank: Int, _ player: Athlete) -> Double {
            // The two outside starters are due back on the next defensive series.
            // The third corner's actual work varies with the opponent and injuries.
            let nextSeries = rank < 2 ? 22.0 : (rank == 2 ? 3 : 0)
            let recent = club.plan.scrimmageLoad?[player.id] ?? 0
            return nextSeries + 6 * recent + 8 * wear[player.id, default: 0]
        }
        if duty == .puntCoverage {
            // Any corner or receiver can earn an outside job by beating the jam. Starters carry the same
            // next-series cost as a starting corner, so one plays out there only when his release clearly wins.
            var outside: [(player: Athlete, score: Double)] = []
            for position in [Position.cb, .wr] {
                let seats = position.startingJobs(in: club.plan)
                for (rank, player) in (byPosition[position] ?? []).enumerated()
                    where !assigned.values.contains(where: { $0.id == player.id }) {
                    let cost = position == .cb ? cornerCost(rank, player)
                        : (rank < seats ? 22 : 0) + 6 * (club.plan.scrimmageLoad?[player.id] ?? 0) + 8 * wear[player.id, default: 0]
                    outside.append((player, duty.cornerFit(player) - cost))
                }
            }
            outside.sort { $0.score == $1.score ? $0.player.id < $1.player.id : $0.score > $1.score }
            for (slot, gunner) in zip(SpecialTeamsUnit.puntGunnerSlots, outside) { assigned[slot] = gunner.player }
        }
        // The placekick rush also picks its corners by the outside rush and the next defensive series.
        if traveling || duty == .kickRush {
            var scores: [Int: Double] = [:]
            for (rank, player) in corners.enumerated() { scores[player.id] = duty.cornerFit(player) - cornerCost(rank, player) }
            var candidates = corners.filter { player in !assigned.values.contains { $0.id == player.id } }
            candidates.sort { scores[$0.id, default: 0] > scores[$1.id, default: 0] }
            for slot in duty.slots.indices where duty.slots[slot] == .cb && assigned[slot] == nil {
                if !candidates.isEmpty { assigned[slot] = candidates.removeFirst() }
            }
        }
        if duty == .kickoffReturn {
            let alreadyDeep = Set(assigned.values.map(\.id))
            // One setup blocker can cross-train when he can reach and block defenders in space.
            let eligible: [Position] = [.rb, .wr, .te, .lb, .s, .edge, .og, .ot]
            let reserves = eligible.flatMap { position in
                (byPosition[position] ?? []).dropFirst(position.startingJobs(in: club.plan))
            }.filter { !alreadyDeep.contains($0.id) }
            func openFieldBlocking(_ player: Athlete) -> Double {
                0.65 * player.skills.speed + 0.25 * player.skills.technique + 0.10 * player.skills.power
            }
            var blocker = reserves.max { openFieldBlocking($0) < openFieldBlocking($1) }
            var best = blocker.map(openFieldBlocking) ?? -.infinity
            for (rank, corner) in corners.enumerated() where !alreadyDeep.contains(corner.id) {
                let fit = openFieldBlocking(corner) - cornerCost(rank, corner)
                if fit > best { best = fit; blocker = corner }
            }
            assigned[10] = blocker
        }
        var players = unit(duty.slots, wear: [:], assigned: assigned, reservesFirst: traveling)
        if duty == .kickoffCoverage && ordinaryKickoff {
            fillKickoffCoverageLanes(in: &players, wear: wear)
        }
        // The coordinator teaches the unit's blocks, releases, lanes and leverage. The kicker,
        // punter and deep returners bring their own craft to the play.
        let lift = club.plan.specialTeamsTechnique
        let ownCraft = (specialist == nil ? 0 : 1) + (duty == .kickoffReturn && partner != nil ? 1 : 0)
        if lift != 0 {
            for slot in players.indices.dropFirst(ownCraft) {
                players[slot].skills.technique = min(100, max(0, players[slot].skills.technique + lift))
            }
        }
        return players
    }

    private func fillKickoffCoverageLanes(in lineup: inout [Athlete], wear: [Int: Double]) {
        // The last three lanes are open to mobile reserves from either side of the ball.
        // Keep the kicker and the first seven coverage assignments in their usual lanes.
        let lanes = 8..<11
        let assigned = Set(lineup.prefix(lanes.lowerBound).map(\.id))
        let positions: [Position] = [.rb, .wr, .te, .edge, .lb, .s]
        let reserves = positions.flatMap { position in
            (byPosition[position] ?? []).dropFirst(position.startingJobs(in: club.plan))
        }.filter { !assigned.contains($0.id) }
        var choices: [(player: Athlete, score: Double)] = reserves.map { player in
            let skills = player.skills
            let pursuit = 0.30 * skills.speed + 0.15 * skills.awareness
            let blockShedding = 0.30 * skills.technique + 0.25 * skills.power
            let scrimmageLoad = club.plan.scrimmageLoad?[player.id] ?? 0.0
            let workload = 6 * scrimmageLoad + 8 * wear[player.id, default: 0.0]
            return (player, pursuit + blockShedding - workload)
        }
        var winners: [Athlete] = []
        for _ in lanes {
            guard let best = choices.indices.max(by: { lhs, rhs in
                let a = choices[lhs], b = choices[rhs]
                return a.score == b.score ? a.player.id > b.player.id : a.score < b.score
            }) else { break }
            let winner = choices.remove(at: best).player
            winners.append(winner)
            // Preserve a mix of pursuit and contact skills across the three jobs, with room for two
            // reserves from one room when their coverage advantage is clear.
            for index in choices.indices where choices[index].player.position == winner.position {
                choices[index].score -= 4
            }
        }
        let chosen = Set(winners.map(\.id))
        let cover: [Athlete] = lineup[lanes].filter { !chosen.contains($0.id) }
        lineup.replaceSubrange(lanes, with: (winners + cover).prefix(lanes.count))
    }
}

extension StaffPlan {
    /// Technique the special-teams coordinator's teaching adds to his coverage, return and kick units.
    /// An ordinary teacher (70) adds nothing; the best and weakest move a unit about seven points.
    var specialTeamsTechnique: Double { ((specialTeamsTeaching ?? 0.70) - 0.70) * 30 }

    static let ordinaryAdaptation = 0.70

    /// How far the special-teams game plan follows the weekly film: the kickoff and punt aim against the opposing
    /// returner and the punt-return call against the opposing gunners. An ordinary coordinator (70) uses the film as is;
    /// a rigid one leans on his usual plan (#258).
    var returnFilmWeight: Double { (specialTeamsAdaptation ?? Self.ordinaryAdaptation) / Self.ordinaryAdaptation }
}

private extension SpecialTeamsUnit {
    func cornerFit(_ player: Athlete) -> Double {
        let skills = player.skills
        switch self {
        case .puntCoverage: return 0.40 * skills.speed + 0.40 * skills.technique + 0.20 * skills.power
        case .puntReturn: return 0.50 * skills.technique + 0.30 * skills.power + 0.20 * skills.speed
        case .kickoffCoverage: return 0.60 * skills.speed + 0.25 * skills.awareness + 0.15 * skills.technique
        case .kickoffReturn: return 0.55 * skills.technique + 0.30 * skills.speed + 0.15 * skills.power
        case .kickRush: return 0.55 * skills.speed + 0.45 * skills.technique
        case .kickProtection: return 0
        }
    }
}

/// The try follows the touchdown as a second snap, including on a defensive score or a return.
public struct ExtraPointPersonnel: Codable, Equatable {
    public let kicking, rushing: [Int]
}
