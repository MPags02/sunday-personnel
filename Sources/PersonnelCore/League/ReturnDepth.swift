import Foundation

public struct ReturnDepthCandidate: Identifiable {
    public let player: Athlete
    public let depth, evidence: String
    public let otherReturnEvidence, workload: String?
    public var id: Int { player.id }
}

private extension ReturnDuty {
    func sample(from line: PlayerLine) -> String? {
        let part = self == .kickoff ? line.returnBreakdown?.kickoffs : line.returnBreakdown?.punts
        guard var result = part?.summary(title) else { return nil }
        if self == .punt, let handling = line.puntMuffs, handling.fumbles > 0 {
            result += " · \(handling.fumbles) \(handling.fumbles == 1 ? "muff" : "muffs"), \(handling.lost) lost"
        }
        return result
    }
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
        returnDepthCandidates(duty, for: club, projection: returnDepthProjection(for: club), checkingCancellation: {})
    }

    func returnDepthCandidates(for club: Int, checkingCancellation: () throws -> Void)
        rethrows -> [ReturnDuty: [ReturnDepthCandidate]] {
        try checkingCancellation()
        let projection = returnDepthProjection(for: club)
        var candidates: [ReturnDuty: [ReturnDepthCandidate]] = [:]
        for duty in ReturnDuty.allCases {
            candidates[duty] = try returnDepthCandidates(duty, for: club, projection: projection,
                                                         checkingCancellation: checkingCancellation)
        }
        return candidates
    }

    private func returnDepthProjection(for club: Int) -> (team: GameClub, weeklyPlan: Bool, available: AvailableRoster?) {
        var team = clubs[club]
        let fixture = market?.phase == .season ? schedule.first { !$0.played && $0.week >= week && $0.includes(club) } : nil
        if let fixture {
            team = weeklyPlan(for: club, against: fixture.home == club ? fixture.away : fixture.home).team
        }
        team.kickReturnerID = nil
        team.puntReturnerID = nil
        return (team, fixture != nil, try? AvailableRoster(team))
    }

    private func returnDepthCandidates(_ duty: ReturnDuty, for club: Int,
                                       projection: (team: GameClub, weeklyPlan: Bool, available: AvailableRoster?),
                                       checkingCancellation: () throws -> Void) rethrows -> [ReturnDepthCandidate] {
        let appointment = clubs[club].returnerID(for: duty)
        let expected = projection.available?.returner(for: duty).id
        var entries: [ReturnDepthCandidate] = []
        for position in ReturnDuty.positions {
            for (rank, player) in projection.team.depth(at: position).enumerated() {
                try checkingCancellation()
                var depth = "\(position.rawValue)\(rank + 1)"
                if player.weeksOut > 0 { depth += " · Out \(player.weeksOut) wk" }
                else if player.id == appointment { depth += " · \(duty.rawValue)1" }
                else if player.id == expected { depth += projection.weeklyPlan ? " · Coach’s choice" : " · Staff projection" }
                let latest = latestStatSeason(for: player.id)
                let workload = latest.map { "\($0.year) · \($0.line.snapSummary(at: player.position))" }
                let regular = regularReturnEvidence(for: player, duty: duty, latest: latest)
                let camp = exhibitionReturnEvidence(for: player, duty: duty)
                let samples = (market?.phase == .camp ? [camp, regular] : [regular, camp]).compactMap { $0 }
                let evidence = samples.first ?? (duty == .kickoff ? "No recorded kick returns" : "No recorded punt returns")
                let entry = ReturnDepthCandidate(player: player, depth: depth, evidence: evidence,
                                                 otherReturnEvidence: samples.dropFirst().first, workload: workload)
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

    private func exhibitionReturnEvidence(for player: Athlete, duty: ReturnDuty) -> String? {
        guard let phase = market?.phase, [.camp, .season, .review].contains(phase),
              let line = preseasonStatistics?[player.id] else { return nil }
        guard let summary = duty.sample(from: line) else { return nil }
        return "\(phase == .camp ? year + 1 : year) preseason · \(summary)"
    }

    private func regularReturnEvidence(for player: Athlete, duty: ReturnDuty,
                                       latest: (year: Int, line: PlayerLine)?) -> String? {
        func recorded(_ line: PlayerLine, year: Int) -> String? {
            if let sample = duty.sample(from: line) { return "\(year) regular season · \(sample)" }
            if (line.returns ?? 0) > (line.returnBreakdown?.kickoffs.attempts ?? 0)
                + (line.returnBreakdown?.punts.attempts ?? 0) + (line.returnBreakdown?.interceptions.attempts ?? 0) {
                return "\(year) regular season · Return type uncharted"
            }
            return nil
        }
        if let latest, let sample = recorded(latest.line, year: latest.year) { return sample }
        for season in priorSeasons(player.id).reversed() {
            if let sample = recorded(season.line, year: season.year) { return sample }
        }
        if let recent = market?.lastSeason[player.id] {
            return recorded(recent, year: market?.phase.preparesNextSeason == true ? year : year - 1)
        }
        return nil
    }
}
