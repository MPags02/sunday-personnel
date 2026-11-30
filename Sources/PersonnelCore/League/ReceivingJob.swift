public extension Career {
    func receivingJob(for position: Position, at club: Int) -> (role: String, offense: String)? {
        guard position == .wr || position == .te, clubs.indices.contains(club) else { return nil }
        let plan = clubs[club].plan
        let role = PlayerRole.preferred(at: position, in: plan).name
        guard let staff = staffOffice, staff.staffs.indices.contains(club),
              let caller = staff.offensiveCaller(at: club) else { return (role, plan.offense.rawValue) }
        let title = caller.role == .head ? "HC" : "OC"
        return (role, "\(plan.offense.rawValue) · \(title) \(caller.name)")
    }
}
