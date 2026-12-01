extension StaffRole {
    var isCoordinator: Bool { self == .offense || self == .defense || self == .special }
}

extension StaffMember {
    mutating func recordCoordinatorService(at club: Int) {
        guard role.isCoordinator, coordinatorService?[club] != role else { return }
        if coordinatorService == nil { coordinatorService = [:] }
        coordinatorService?[club] = role
    }
}

extension StaffOffice {
    /// An available former head may consider the coordinator job he previously worked here.
    public func returningRole(for person: StaffMember, at club: Int) -> StaffRole? {
        guard person.role == .head else { return nil }
        if let role = person.coordinatorService?[club] { return role }
        if person.defensiveCallRecords?.contains(where: { $0.club == club && $0.games > 0 }) == true {
            return .defense
        }
        // Older files can identify a named coordinator appointment followed by a head job in a later season.
        let jobs = (appointments ?? []).filter { $0.person == person.id }
        for (job, next) in zip(jobs, jobs.dropFirst()).reversed() {
            if job.club == club, job.role.isCoordinator, job.acting != true, next.year > job.year { return job.role }
        }
        return nil
    }

    public func coordinatorCandidates(for role: StaffRole, at club: Int) -> [StaffMember] {
        candidates.filter { $0.role == role || (role.isCoordinator && returningRole(for: $0, at: club) == role) }
    }
}
