/// An external head-coach appointment left the GM with an interim OC or DC.
public struct ActingCoordinator: Codable, Equatable, Identifiable {
    public let club, destination, year, interim: Int
    public let departedName: String
    public let role: StaffRole
    let offense: Attack
    let defense: Coverage

    public var id: Int { interim }
    public var abbreviation: String { role == .offense ? "OC" : "DC" }

    public func departure(in career: Career) -> String {
        "\(departedName) left for the head job at \(career.clubs[destination].name)"
    }

    public func coverage(in career: Career) -> String {
        guard let caretaker = career.staffMember(role, club: club) else { return "" }
        let staff = career.staffOffice
        if role == .offense, let head = staff?.offensiveCaller(at: club), head.role == .head {
            return "Acting OC · \(caretaker.name)\nHC \(head.name) calls \(head.attack.rawValue)"
        }
        let scheme = role == .offense ? caretaker.attack.rawValue : caretaker.defense.rawValue
        return "Acting \(abbreviation) · \(caretaker.name)\nCurrent scheme · \(scheme)"
    }
}

extension StaffOffice {
    func activeMember(_ role: StaffRole, at club: Int) -> StaffMember? {
        guard var member = staffs[club].first(where: { $0.role == role }) else { return nil }
        if let job = actingCoordinators?.first(where: { $0.club == club && $0.interim == member.id }) {
            if role == .offense { member.attack = job.offense }
            if role == .defense { member.defense = job.defense }
        }
        return member
    }

    mutating func coverDeparture(of coach: StaffMember, from club: Int, to destination: Int, year: Int, plan: StaffPlan) {
        guard [.offense, .defense].contains(coach.role), club != destination,
              let replacement = staffs[club].first(where: { $0.role == coach.role }),
              let record = appointments?.lastIndex(where: {
                  $0.year == year && $0.club == club && $0.person == replacement.id && $0.role == coach.role
              }) else { return }
        appointments?[record].acting = true
        if actingCoordinators == nil { actingCoordinators = [] }
        actingCoordinators?.removeAll { $0.club == club && $0.role == coach.role }
        actingCoordinators?.append(ActingCoordinator(club: club, destination: destination, year: year, interim: replacement.id,
            departedName: coach.name, role: coach.role, offense: plan.offense, defense: plan.defense))
    }

    /// On dismissal the club can continue with its existing, funded staff.
    mutating func takeOverActingAppointments(at club: Int, year: Int) {
        for job in (actingCoordinators ?? []) where job.club == club {
            if let member = staffs[club].first(where: { $0.id == job.interim }) {
                record(member, at: club, from: nil, year: year)
            }
        }
        actingCoordinators?.removeAll { $0.club == club }
    }
}

public extension Career {
    var actingCoordinatorJobs: [ActingCoordinator] {
        guard let club = userClub, let office = staffOffice, !office.retired else { return [] }
        return (office.actingCoordinators ?? []).filter { $0.club == club }
    }
}
