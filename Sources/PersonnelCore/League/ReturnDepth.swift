import Foundation

public struct ReturnDepthCandidate: Identifiable {
    public let player: Athlete
    public let depth, evidence: String
    public let workload: String?
    public var id: Int { player.id }
}

public extension GameClub {
    func returnerID(for duty: ReturnDuty) -> Int? {
        duty == .kickoff ? kickReturnerID : puntReturnerID
    }

    internal mutating func vacateReturns(_ player: Int) {
        if kickReturnerID == player { kickReturnerID = nil }
        if puntReturnerID == player { puntReturnerID = nil }
    }
}

public extension Career {
    func returnDepthCandidates(_ duty: ReturnDuty, for club: Int) -> [ReturnDepthCandidate] {
        var team = clubs[club]
        let appointment = team.returnerID(for: duty)
        team.kickReturnerID = nil
        team.puntReturnerID = nil
        let expected = (try? AvailableRoster(team))?.returner(for: duty).id
        var entries: [ReturnDepthCandidate] = []
        for position in ReturnDuty.positions {
            for (rank, player) in team.depth(at: position).enumerated() {
                var depth = "\(position.rawValue)\(rank + 1)"
                if player.weeksOut > 0 { depth += " · Out \(player.weeksOut) wk" }
                else if player.id == appointment { depth += " · \(duty.rawValue)1" }
                else if player.id == expected { depth += " · Coach’s choice" }
                let workload = latestStatSeason(for: player.id).map { "\($0.year) · \($0.line.snapSummary(at: player.position))" }
                let entry = ReturnDepthCandidate(player: player, depth: depth,
                                                 evidence: returnDepthEvidence(for: player, duty: duty), workload: workload)
                if player.id == appointment { entries.insert(entry, at: 0) }
                else if player.id == expected { entries.insert(entry, at: entries.first?.id == appointment && !entries.isEmpty ? 1 : 0) }
                else { entries.append(entry) }
            }
        }
        return entries
    }

    func returnDepthSelection(_ duty: ReturnDuty, for club: Int) -> String {
        let team = clubs[club]
        guard let assigned = team.returnerID(for: duty) else {
            return "Coach selects"
        }
        if let player = team.players.first(where: { $0.id == assigned }) {
            return player.name + (player.weeksOut > 0 ? " · Out \(player.weeksOut) wk" : "")
        }
        if let player = market?.reserves?.injured[club]?.first(where: { $0.id == assigned }) {
            return player.name + " · Injured reserve"
        }
        return "Coach selects"
    }

    mutating func setReturner(_ id: Int?, for duty: ReturnDuty, club: Int) throws {
        guard userClub == club, clubs.indices.contains(club) else { throw DealError.notEligible }
        if let id {
            guard clubs[club].players.contains(where: { $0.id == id && $0.weeksOut == 0 && ReturnDuty.positions.contains($0.position) })
            else { throw DealError.notEligible }
        }
        switch duty {
        case .kickoff: clubs[club].kickReturnerID = id
        case .punt: clubs[club].puntReturnerID = id
        }
    }

    func returnDepthEvidence(for player: Athlete, duty: ReturnDuty) -> String {
        func recorded(_ line: PlayerLine, year: Int) -> String? {
            let part = duty == .kickoff ? line.returnBreakdown?.kickoffs : line.returnBreakdown?.punts
            if let part, let sample = part.summary(duty.title) { return "\(year) · \(sample)" }
            if (line.returns ?? 0) > (line.returnBreakdown?.kickoffs.attempts ?? 0)
                + (line.returnBreakdown?.punts.attempts ?? 0) + (line.returnBreakdown?.interceptions.attempts ?? 0) {
                return "\(year) · Return type uncharted"
            }
            return nil
        }
        if let latest = latestStatSeason(for: player.id), let sample = recorded(latest.line, year: latest.year) { return sample }
        for season in priorSeasons(player.id).reversed() {
            if let sample = recorded(season.line, year: season.year) { return sample }
        }
        return duty == .kickoff ? "No recorded kick returns" : "No recorded punt returns"
    }
}
