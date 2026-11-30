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
    func specialTeams(_ duty: SpecialTeamsUnit, specialist: Athlete? = nil, partner: Athlete? = nil) -> [Athlete] {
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
        if duty == .kickoffReturn {
            if let partner { assigned[1] = partner }
            let alreadyDeep = Set(assigned.values.map(\.id))
            // One setup blocker can cross-train when he can reach and block defenders in space.
            let eligible: [Position] = [.rb, .wr, .te, .lb, .s, .cb, .edge, .og, .ot]
            let reserves = eligible.flatMap { position in
                (byPosition[position] ?? []).dropFirst(position.startingJobs(in: club.plan))
            }.filter { !alreadyDeep.contains($0.id) }
            func openFieldBlocking(_ player: Athlete) -> Double {
                0.65 * player.skills.speed + 0.25 * player.skills.technique + 0.10 * player.skills.power
            }
            assigned[10] = reserves.max { openFieldBlocking($0) < openFieldBlocking($1) }
        }
        return unit(duty.slots, wear: [:], assigned: assigned,
                    reservesFirst: duty != .kickProtection && duty != .kickRush)
    }
}

/// The try follows the touchdown as a second snap, including on a defensive score or a return.
public struct ExtraPointPersonnel: Codable, Equatable {
    public let kicking, rushing: [Int]
}
