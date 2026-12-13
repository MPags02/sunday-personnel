import Foundation

/// How a rival front office weighs a coordinator for next season. Every input is something the
/// club can know: coach grades and salaries, its own installed plan, and the film record of the
/// systems its returning players have worked in. Never a player's true ratings or simulated results.
/// Weights are expected scoring margin per game next season, measured from paired next-season
/// replays of every club (#160 study: grades, opening familiarity, and each system at equal
/// familiarity, regressed on the returning players' film). An offensive coordinator's weights
/// apply only when he calls plays. Scheme main effects are left out deliberately: a league-wide
/// preference for one system would make every club converge on it.
struct CoordinatorOutlook {
    let adaptation, teaching, familiarity, rosterFit: Double

    static func weights(for role: StaffRole) -> CoordinatorOutlook? {
        switch role {
        case .offense: return CoordinatorOutlook(adaptation: 0.0017, teaching: 0.0011, familiarity: 0.66, rosterFit: 0.29)
        case .defense: return CoordinatorOutlook(adaptation: 0.0165, teaching: 0, familiarity: 1.30, rosterFit: 0.11)
        default: return nil
        }
    }

    /// Margin per game that $1K a year of staff budget room buys through the club's later staff
    /// hires (head searches, coordinator searches and reviews), measured from saved springs. Budgets
    /// rarely bind, so price mostly settles near ties; affordability is a hard limit.
    static let marginPerThousand = 0.00001

    /// Forecast the mean familiarity at kickoff after each week of practice.
    static func seasonFamiliarity(opening: Double, weeklyGain: Double = 0.07, preseasonWeeks: Int = 0) -> Double {
        (0..<17).reduce(0) { $0 + min(1, opening + weeklyGain * Double(preseasonWeeks + $1)) } / 17
    }
}

extension StaffRole {
    var filmPrefix: String? {
        switch self {
        case .offense: return "offense/"
        case .defense: return "defense/"
        default: return nil
        }
    }
}

extension Career {
    /// Whether a player on the roster is under contract for next season, as his club knows it.
    func returnsNextSeason(_ player: Int) -> Bool {
        guard let market else { return true }
        let years = market.contracts[player]?.years ?? 0
        if market.phase == .season || market.phase == .review {
            return years > 1 || market.extensions[player] != nil
        }
        return years > 0
    }

    /// Last season's recorded system snaps by club and unit, including players who have since left.
    func coordinatorSeasonSnaps(in year: Int, at club: Int? = nil) -> [Int: [StaffRole: Int]] {
        let hasTeamLines = teamStatistics != nil
        let prefixes = [StaffRole.offense, .defense].compactMap { role in
            role.filmPrefix.map { (role, $0) }
        }
        var totals: [Int: [StaffRole: Int]] = [:]
        forEachPlayerHistory(in: year) { _, lines in
            guard let season = lines.last(where: { $0.year == year }),
                  let work = season.workByClub(in: year, hasTeamLines: hasTeamLines) else { return }
            for (team, line) in work where club == nil || team == club {
                for (system, snaps) in line.schemeSnaps ?? [:] {
                    for (role, prefix) in prefixes where system.hasPrefix(prefix) {
                        totals[team, default: [:]][role, default: 0] += snaps
                    }
                }
            }
        }
        return totals
    }

    /// Returning players' recorded snaps in each system of a unit over the last `seasons` completed
    /// seasons at any club, per season, as a share of the club's unit snaps last season.
    func returningSystemWork(for role: StaffRole, at club: Int, seasons: Int = 3,
                             lastSeasonUnitSnaps: Int? = nil) -> [String: Double] {
        guard let prefix = role.filmPrefix, let last = history.last?.year, clubs.indices.contains(club) else { return [:] }
        let unit = lastSeasonUnitSnaps ?? coordinatorSeasonSnaps(in: last, at: club)[club]?[role] ?? 0
        guard unit > 0 else { return [:] }
        var work: [String: Int] = [:]
        for player in clubs[club].players where returnsNextSeason(player.id) {
            for season in priorSeasons(player.id) where season.year > last - seasons && season.year <= last {
                for (system, snaps) in season.line.schemeSnaps ?? [:] where system.hasPrefix(prefix) {
                    work[system, default: 0] += snaps
                }
            }
        }
        return work.mapValues { Double($0) / Double(seasons) / Double(unit) }
    }

    /// The expected margin a coordinator would add next season in this club's job, before pay.
    func coordinatorOutlook(_ coach: StaffMember, as role: StaffRole, at club: Int, office: StaffOffice,
                            systemWork: [String: Double]) -> Double {
        guard let w = CoordinatorOutlook.weights(for: role) else { return 0 }
        // Under a head coach who calls the offense, the coordinator's grades and system never reach the field.
        if role == .offense && office.staffs[club].first(where: { $0.role == .head })?.callsOffense == true { return 0 }
        let plan = clubs[club].plan
        let install = SchemeInstallation(from: plan, offense: role == .offense ? coach.attack : plan.offense,
                                         defense: role == .defense ? coach.defense : plan.defense,
                                         lastPractice: office.lastPracticeBeforeInstall?[club])
        let opening = (role == .offense ? install.offense : install.defense).familiarity ?? 1
        let familiarity: Double
        if role == .defense {
            // In spring the new coach gets all three exhibitions. In camp he gets the ones still to play.
            let preseasonWeeks = market?.phase == .camp ? remainingPreseasonGames : MedicalCalendar.exhibitions
            familiarity = CoordinatorOutlook.seasonFamiliarity(opening: opening, weeklyGain: coach.defensiveInstallStep,
                                                               preseasonWeeks: preseasonWeeks)
        } else {
            familiarity = CoordinatorOutlook.seasonFamiliarity(opening: opening, weeklyGain: coach.installStep)
        }
        let system = (role.filmPrefix ?? "") + (role == .offense ? coach.attack.rawValue : coach.defense.rawValue)
        return w.adaptation * Double(coach.adaptation) + w.teaching * Double(coach.teaching)
            + w.familiarity * familiarity
            + w.rosterFit * (systemWork[system] ?? 0)
    }

    /// A coordinator's full evaluation for this club's job: his outlook less what his pay costs the club.
    func coordinatorValue(_ coach: StaffMember, as role: StaffRole, at club: Int, office: StaffOffice,
                          systemWork: [String: Double]) -> Double {
        coordinatorOutlook(coach, as: role, at: club, office: office, systemWork: systemWork)
            - CoordinatorOutlook.marginPerThousand * Double(coach.salary(as: role))
    }

    /// The best-valued coach the club can pay with `room`. Ties go to a coach who worked this job
    /// here, then the cheaper coach, then the earlier id.
    func bestCoordinator(for role: StaffRole, at club: Int, room: Int, in office: StaffOffice,
                         systemWork: [String: Double]) -> (coach: StaffMember, value: Double)? {
        let pool = office.coordinatorCandidates(for: role, at: club).filter { $0.salary(as: role) <= room }
        let ranked = pool.map { coach -> (coach: StaffMember, value: Double, returning: Bool) in
            (coach, coordinatorValue(coach, as: role, at: club, office: office, systemWork: systemWork),
             office.returningRole(for: coach, at: club) == role)
        }
        let best = ranked.max { a, b in
            if a.value != b.value { return a.value < b.value }
            if a.returning != b.returning { return !a.returning }
            let pa = a.coach.salary(as: role), pb = b.coach.salary(as: role)
            if pa != pb { return pa > pb }
            return a.coach.id > b.coach.id
        }
        return best.map { ($0.coach, $0.value) }
    }

    /// The candidate a rival hires when another club takes its offensive or defensive coordinator.
    /// It weighs who calls plays, its returning players' work in each system, the installed system,
    /// the coach's grades and his price. Nil leaves the old rule: the cheapest qualified coach.
    /// The GM's own staff is never chosen here.
    func rivalSuccessor(replacing coach: StaffMember, at club: Int, in office: StaffOffice, headUndecided: Bool = false) -> Int? {
        guard club != userClub, !headUndecided, coach.role == .offense || coach.role == .defense,
              office.staffs.indices.contains(club),
              let head = office.staffs[club].first(where: { $0.role == .head }) else { return nil }
        // A head coach who calls the offense keeps it. The subordinate job stays at the minimum.
        if coach.role == .offense && head.callsOffense { return nil }
        let room = office.budgets[club] - office.payroll(at: club) + coach.salary(as: coach.role)
        return bestCoordinator(for: coach.role, at: club, room: room, in: office,
                               systemWork: returningSystemWork(for: coach.role, at: club))?.coach.id
    }
}
