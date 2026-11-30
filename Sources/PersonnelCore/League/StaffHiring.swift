import Foundation

private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

extension StaffMember {
    var baseBlitzRate: Double {
        (defense == .press ? 0.49 : 0.16) + Double(adaptation - 65) / 180
    }

    var baseNickelRate: Double {
        preferredNickelRate ?? generatedNickelRate
    }

    // A stable identity lets older unsigned coaches receive a preference without advancing the career's random state.
    var generatedNickelRate: Double {
        let identity = name.utf8.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        var choice = RandomSource(seed: identity ^ UInt64(bitPattern: Int64(id)))
        let preference = choice.unit() + choice.unit() - 1
        return (defense == .quarters ? 0.75 : 0.53) + preference * 0.19
    }

    var defensiveInstallStep: Double {
        0.07 + 0.014 * min(1, max(-1, Double(teaching - 70) / 24))
    }

    fileprivate func defensiveProfile(scheme: Coverage, blitz: Double, nickel: Double) -> String {
        "\(scheme.rawValue) · Base blitz \(percent(blitz)), nickel \(percent(nickel)) · Teaching \(teaching)"
    }
}

public extension StaffMember {
    private var sneakProfile: String {
        if sneakPreference < 0.22 { return " · Prefers the back in short yardage" }
        if sneakPreference > 0.78 { return " · Favors the QB sneak" }
        return ""
    }
    var jobProfile: String {
        switch role {
        case .head:
            let calls = callsOffense ? "Calls the \(attack.rawValue.lowercased()) offense" + sneakProfile
                : "Delegates offensive calls to the coordinator"
            if fourthDownWillingness > 0.78 { return calls + " · Goes for short fourth downs" }
            if fourthDownWillingness < 0.22 { return calls + " · Cautious on short fourth downs" }
            return calls + (callsOffense && !sneakProfile.isEmpty ? "" : ".")
        case .offense: return "\(attack.rawValue) · Adaptability \(adaptation)" + sneakProfile
        case .defense: return defensiveProfile(scheme: defense, blitz: baseBlitzRate, nickel: baseNickelRate)
        case .special: return directionalPunts ? "Directional punts and boundary coverage" : "Distance punts and open-field coverage"
        case .development: return "Teaching \(teaching) · \(specialty.rawValue) background"
        case .scouting: return "\(scoutingRegion) region · \(specialty.rawValue) specialist · Evaluation \(evaluation)"
        case .medical: return "Availability assessment \(evaluation)"
        }
    }
}

public enum StaffHireRoute {
    case available(Int, as: StaffRole)
    case promotion(Int, from: Int)

    public var role: StaffRole {
        if case let .available(_, as: role) = self { return role }
        return .head
    }

    var source: Int? {
        if case let .promotion(_, from: club) = self { return club }
        return nil
    }
}

struct PlannedStaffAppointment {
    var office: StaffOffice
    let hire: StaffMember
    let replacement: StaffMember?
    let blockedClub: Int?
}

extension StaffOffice {
    func payroll(at club: Int) -> Int { staffs[club].reduce(0) { $0 + $1.salary } }

    func offensiveCaller(at club: Int) -> StaffMember? {
        guard let head = staffs[club].first(where: { $0.role == .head }) else { return nil }
        return head.callsOffense ? head : staffs[club].first { $0.role == .offense }
    }

    func appointment(_ route: StaffHireRoute, at club: Int, year: Int) -> PlannedStaffAppointment? {
        var next = self
        var hire: StaffMember
        var replacement: StaffMember?
        switch route {
        case let .available(id, role):
            guard let i = candidates.firstIndex(where: { $0.id == id }) else { return nil }
            hire = candidates[i]
            guard hire.role == role || (role == .head && [.offense, .defense, .special].contains(hire.role)) else { return nil }
            hire.role = role
            next.candidates.remove(at: i)
        case let .promotion(id, source):
            guard staffs.indices.contains(source), let i = staffs[source].firstIndex(where: { $0.id == id }),
                  [.offense, .defense, .special].contains(staffs[source][i].role),
                  let head = staffs[source].first(where: { $0.role == .head }) else { return nil }
            hire = staffs[source][i]
            guard let assistant = candidates.filter({ $0.role == hire.role }).min(by: { $0.salary < $1.salary }) else { return nil }
            next.staffs[source][i] = assistant
            next.candidates.removeAll { $0.id == assistant.id }
            replacement = assistant
            hire.callsOffense = hire.role == .offense
            hire.role = .head
            hire.mentor = head.name
        }
        guard let slot = staffs[club].firstIndex(where: { $0.role == hire.role }) else { return nil }
        next.candidates.append(staffs[club][slot])
        next.staffs[club][slot] = hire
        next.record(hire, at: club, from: route.source, year: year)
        if let source = route.source, let replacement { next.record(replacement, at: source, from: nil, year: year) }
        let blocked = ([club] + [route.source].compactMap { $0 }).first { next.payroll(at: $0) > budgets[$0] }
        return PlannedStaffAppointment(office: next, hire: hire, replacement: replacement, blockedClub: blocked)
    }
}

public struct StaffHirePreview {
    public let hire, caller, defensiveCoordinator: StaffMember
    public let replacement: StaffMember?
    public let replacementClub, blockedClub: String?
    public let payroll, change, budget: Int
    let installedPlan: StaffPlan
    public var canHire: Bool { blockedClub == nil }

    public var summary: [String] {
        func money(_ amount: Int) -> String { String(format: "$%.2fM", Double(amount) / 1_000) }
        let delta = change == 0 ? "no change" : (change > 0 ? "+" : "−") + money(abs(change))
        var lines = ["\(hire.role.rawValue) · \(money(hire.salary))/yr", "Staff payroll · \(money(payroll)) / \(money(budget)) (\(delta))"]
        if let blockedClub { lines.append("Over budget · \(blockedClub)") }
        if hire.role == .head || hire.role == .offense {
            let role = caller.role == .head ? "HC" : "OC"
            let change = installedPlan.offense != caller.attack
            let install = schemeRead(changing: change, familiarity: installedPlan.offensiveFamiliarity)
            lines.append("Offense · \(caller.attack.rawValue) (\(install)) · \(role) \(caller.name) calls plays")
        }
        if hire.role == .head || hire.role == .defense {
            let change = installedPlan.defense != defensiveCoordinator.defense
            let install = schemeRead(changing: change, familiarity: installedPlan.defensiveFamiliarity,
                                     weeklyStep: defensiveCoordinator.defensiveInstallStep)
            lines.append("Defense · \(defensiveCoordinator.defense.rawValue) (\(install)) · DC \(defensiveCoordinator.name)")
        }
        if let replacement, let replacementClub {
            lines.append("\(replacement.role.rawValue) · \(replacement.name) at \(replacementClub)")
        }
        return lines
    }

    private func schemeRead(changing: Bool, familiarity: Double?, weeklyStep: Double? = nil) -> String {
        let start = changing ? StaffPlan.newSchemeFamiliarity : familiarity ?? 1
        let status = "\(changing ? "new scheme" : "same scheme"), \(percent(start)) familiar"
        guard start < 1, let weeklyStep else { return status }
        let weeks = Int(ceil((1 - start) / weeklyStep - 1e-9))
        return "\(status), ~\(weeks) \(weeks == 1 ? "week" : "weeks") to install"
    }
}

extension Career {
    public func staffProfile(for coach: StaffMember, at club: Int) -> String {
        guard clubs.indices.contains(club), let front = staffOffice else { return coach.jobProfile }
        let plan = clubs[club].plan
        if staffMember(.defense, club: club)?.id == coach.id {
            let base = coach.defensiveProfile(scheme: plan.defense, blitz: plan.baseBlitzRate, nickel: plan.baseNickelRate)
            return "\(base) · \(percent(plan.defensiveFamiliarity ?? 1)) familiar"
        }
        if front.offensiveCaller(at: club)?.id == coach.id {
            return "\(coach.jobProfile) · \(percent(plan.offensiveFamiliarity ?? 1)) familiar"
        }
        return coach.jobProfile
    }

    private func plannedStaffJob(_ route: StaffHireRoute) throws -> PlannedStaffAppointment {
        guard let club = userClub, let front = staffOffice else { throw StaffError.unavailable }
        if let source = route.source {
            guard clubs.indices.contains(source),
                  source == club || [.retention, .freeAgency, .draft, .camp].contains(market?.phase ?? .season) else { throw StaffError.unavailable }
        }
        guard let change = front.appointment(route, at: club, year: year) else {
            throw route.source == nil ? StaffError.unavailable : StaffError.budget
        }
        return change
    }

    public func previewStaffHire(_ route: StaffHireRoute) -> StaffHirePreview? {
        guard let club = userClub, let front = staffOffice, let plan = try? plannedStaffJob(route),
              let caller = plan.office.offensiveCaller(at: club),
              let dc = plan.office.staffs[club].first(where: { $0.role == .defense }) else { return nil }
        let payroll = plan.office.payroll(at: club)
        return StaffHirePreview(hire: plan.hire, caller: caller, defensiveCoordinator: dc, replacement: plan.replacement,
            replacementClub: route.source.map { clubs[$0].name }, blockedClub: plan.blockedClub.map { clubs[$0].name },
            payroll: payroll, change: payroll - front.payroll(at: club), budget: front.budgets[club], installedPlan: clubs[club].plan)
    }

    public mutating func fillStaffJob(_ route: StaffHireRoute) throws {
        guard let club = userClub else { throw StaffError.unavailable }
        var plan = try plannedStaffJob(route)
        guard plan.blockedClub == nil else { throw StaffError.budget }
        prepareSeasonInstruction()
        plan.office.replenish(random: &random)
        staffOffice = plan.office
        if let source = route.source, source != club { refreshScheme(source) }
        refreshScheme(club)
        let verb = route.source == nil ? "hired" : "appointed"
        market?.appendNews("\(clubs[club].name) \(verb) \(plan.hire.name) as \(plan.hire.role.rawValue.lowercased()).")
    }
}
