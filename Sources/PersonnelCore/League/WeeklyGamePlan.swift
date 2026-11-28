import Foundation

public struct WeeklyGamePlan {
    public let team: GameClub
    public let protectionNote, coverageNote: String
}

public extension Career {
    func weeklyPlan(for id: Int, against rival: Int) -> WeeklyGamePlan {
        var team = clubs[id]
        let opponent = clubs[rival]
        let adjustment = team.plan.adaptation ?? 0.5
        let coordinator = staffMember(.defense, club: id)
        let defensiveAdjustment = coordinator.map { Double($0.adaptation) / 100 } ?? team.plan.defensiveAdaptation ?? 0.5
        team.plan.defensiveAdaptation = defensiveAdjustment
        func starter(_ club: GameClub, _ position: Position) -> Athlete? {
            club.depth(at: position).first { $0.weeksOut == 0 }
        }

        var protection = "The staff plans to use its usual protection calls."
        var coverage = "The defense expects to use its normal pressure and coverage mix."
        if let quarterback = starter(team, .qb), let tackle = starter(team, .ot), let rusher = starter(opponent, .edge) {
            let chart = statistics[tackle.id]?.film
            let recentPressure = (chart?.passBlocks ?? 0) >= 25 &&
                Double(chart?.pressuresAllowed ?? 0) / Double(max(1, chart?.passBlocks ?? 0)) > 0.26
            let reach = rusher.skills.technique - tackle.skills.technique
            if recentPressure || reach > 5 {
                if team.plan.offense == .quick {
                    team.plan.verticalReadAdjustment = -0.10 * adjustment
                    team.plan.extraProtection = max(0.04, (team.plan.extraProtection ?? 0.2) - 0.09 * adjustment)
                    protection = "To help \(tackle.name) against \(rusher.name), the coach wants earlier throws and an available outlet."
                } else {
                    let extra = (quarterback.style.vertical > 0.55 ? 0.24 : 0.16) * adjustment
                    team.plan.extraProtection = min(0.94, (team.plan.extraProtection ?? 0.2) + extra)
                    protection = "The coach will keep a back or tight end in more often to help \(tackle.name) against \(rusher.name). That costs \(quarterback.name) an outlet."
                }
            } else if reach < -6 && quarterback.style.vertical > 0.55 {
                team.plan.verticalReadAdjustment = 0.09 * adjustment
                protection = "The staff trusts \(tackle.name) to hold this edge and gives \(quarterback.name) more downfield reads."
            }
        }
        if let passer = starter(opponent, .qb) {
            let film = statistics[passer.id]?.film
            let attempts = statistics[passer.id]?.attempts ?? 0
            let vertical = attempts >= 30 ? Double(film?.deepAttempts ?? 0) / Double(attempts) > 0.24 : passer.style.vertical > 0.64
            if vertical && team.plan.defense == .press {
                team.plan.blitzRate = min(0.85, (team.plan.blitzRate ?? 0.48) + 0.12 * defensiveAdjustment)
                coverage = "The coordinator wants a fifth rusher against \(passer.name)’s longer reads. Corners will face more isolated assignments."
            } else if vertical {
                team.plan.nickelRate = min(0.92, (team.plan.nickelRate ?? 0.55) + 0.16 * defensiveAdjustment)
                team.plan.blitzRate = max(0.06, (team.plan.blitzRate ?? 0.25) - 0.09 * defensiveAdjustment)
                coverage = "The coordinator wants another defensive back on the field against \(passer.name)’s vertical game."
            }
        }
        if let back = starter(opponent, .rb), let line = statistics[back.id], line.rushes >= 18, line.rushYards >= line.rushes * 5 {
            coverage += " \(back.name) has \(line.rushYards) yards on \(line.rushes) carries. If he keeps finding room, the staff can send a safety forward and leave less help over the top."
        }
        return WeeklyGamePlan(team: team, protectionNote: protection, coverageNote: coverage)
    }
}
