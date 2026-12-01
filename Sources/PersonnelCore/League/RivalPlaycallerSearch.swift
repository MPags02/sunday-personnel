extension Career {
    /// At a rival's spring vacancy, compare the work a caller would actually do and
    /// the system the players already under contract have played. The cheapest
    /// willing coach is the owner's alternative when an upgrade cannot earn its price.
    func rivalPlaycaller(for outgoing: StaffMember, at club: Int, office: StaffOffice) -> StaffMember? {
        let job = outgoing.role
        guard job == .defense || (job == .offense && office.offensiveCaller(at: club)?.id == outgoing.id) else { return nil }
        let room = office.budgets[club] - office.payroll(at: club) + outgoing.salary
        let available = office.coordinatorCandidates(for: job, at: club).filter { $0.salary(as: job) <= room }
        guard let low = available.min(by: { $0.salary(as: job) < $1.salary(as: job) }) else { return nil }

        var film = [String: Int]()
        for player in clubs[club].players {
            guard (market?.contracts[player.id]?.years ?? 0) > 1 || market?.extensions[player.id] != nil else { continue }
            for (scheme, snaps) in statistics[player.id]?.schemeSnaps ?? [:] { film[scheme, default: 0] += snaps }
        }
        // A full unit-season is eleven starters taking the club's busiest player's
        // workload. A fragment from an inherited save can only carry its actual weight.
        let clubLines = teamStatistics?[club]?.values.map(\.snaps) ??
            clubs[club].players.compactMap { statistics[$0.id]?.snaps }
        let fullUnit = Double(11 * max(60, clubLines.max() ?? 0))
        func scheme(_ coach: StaffMember) -> String {
            job == .offense ? coach.attack.playedFilmKey : coach.defense.playedFilmKey
        }
        let installed = scheme(outgoing)
        // A successful club can buy continuity for an actual returning unit. Coaching
        // grades alone do not show which new philosophy suits a different roster.
        guard scheme(low) != installed, Double(film[installed] ?? 0) >= 0.5 * fullUnit else { return low }
        func preparation(_ coach: StaffMember) -> Double {
            let known = min(1, Double(film[scheme(coach)] ?? 0) / fullUnit)
            // The game discounts protection and coverage by nine points at zero familiarity.
            // A new installation starts partly familiar, so only the remaining gap matters.
            return Double(coach.teaching + coach.adaptation) + 9 * (1 - StaffPlan.newSchemeFamiliarity) * known
        }
        func workedHere(_ coach: StaffMember) -> Bool {
            coach.coordinatorService?[club] == job || office.returningRole(for: coach, at: club) == job
        }
        let floor = preparation(low)
        let comparable = available.filter { coach in
            guard coach.id == low.id || scheme(coach) == installed else { return false }
            let premium = coach.salary(as: job) - low.salary(as: job)
            // Use the league's listed price per point of coaching ability. Scouting
            // evaluation contributes to a coach's quote but does not call these plays.
            return Double(premium * 150) <= (preparation(coach) - floor) * Double(job.base)
        }
        return comparable.max { a, b in
            if preparation(a) != preparation(b) { return preparation(a) < preparation(b) }
            if workedHere(a) != workedHere(b) { return workedHere(b) }
            if a.salary(as: job) != b.salary(as: job) { return a.salary(as: job) > b.salary(as: job) }
            return a.id > b.id
        }
    }
}
