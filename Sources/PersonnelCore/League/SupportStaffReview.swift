import Foundation

extension Career {
    /// Spring reviews of jobs with their own responsibilities and candidate pools.
    /// A new head can use the available budget. An established staff can make a
    /// stronger appointment at the same or lower pay after two completed seasons.
    func reviewSupportStaff(_ office: inout StaffOffice, newHeads: Set<Int>, protecting user: Int?, year: Int) -> Set<Int> {
        guard let finish = history.last else { return [] }
        let roles: [StaffRole] = [.special, .development, .scouting, .medical]
        var changed: Set<Int> = []
        for club in Standings.ranked(finish.standings).reversed().map(\.id) where club != user {
            let newHead = newHeads.contains(club)
            let youngReturners = clubs[club].players.filter { $0.age < 27 && returnsNextSeason($0.id) }
            let roomCounts = Dictionary(grouping: youngReturners, by: \.position).mapValues(\.count)
            for role in roles {
                guard let incumbent = office.staffs[club].first(where: { $0.role == role }),
                      office.appointments?.contains(where: { $0.year == year && $0.club == club && $0.role == role }) != true,
                      newHead || seasonsInJob(incumbent, at: club, office: office, through: finish.year) >= CoordinatorReview.seasonsBeforeReview
                else { continue }

                let room = office.budgets[club] - office.payroll(at: club) + incumbent.salary
                let limit = newHead ? room : min(room, incumbent.salary)
                let current = supportStaffOutlook(incumbent, youngPlayers: roomCounts, totalYoung: youngReturners.count)
                let ranked = office.candidates
                    .filter { $0.role == role && $0.salary <= limit }
                    .map { (member: $0, outlook: supportStaffOutlook($0, youngPlayers: roomCounts, totalYoung: youngReturners.count)) }
                guard let best = ranked.max(by: { first, second in
                    if first.outlook != second.outlook { return first.outlook < second.outlook }
                    if first.member.salary != second.member.salary { return first.member.salary > second.member.salary }
                    return first.member.id > second.member.id
                }), best.outlook > current,
                    let appointment = office.appointment(.available(best.member.id, as: role), at: club, year: year),
                    appointment.blockedClub == nil else { continue }
                office = appointment.office
                changed.insert(club)
            }
        }
        return changed
    }

    private func supportStaffOutlook(_ member: StaffMember, youngPlayers: [Position: Int], totalYoung: Int) -> Double {
        switch member.role {
        case .special:
            // Teaching supplies unit technique. Adaptation helps turn return film into instructions.
            return Double(member.teaching + member.adaptation) / 2
        case .development:
            // Development practice gives seven points of teaching to the coach's position group.
            let specialtyShare = Double(youngPlayers[member.specialty] ?? 0) / Double(max(1, totalYoung))
            return Double(member.teaching) + 7 * specialtyShare
        case .scouting, .medical:
            return Double(member.evaluation)
        case .head, .offense, .defense:
            return 0
        }
    }
}
