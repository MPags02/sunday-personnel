import Foundation

private func percent(_ share: Double) -> String { "\(Int((share * 100).rounded()))%" }

extension StaffMember {
    var baseBlitzRate: Double {
        (defense == .press ? 0.49 : 0.16) + Double(adaptation - 65) / 180
    }

    /// The coordinator's own lean toward five defensive backs, kept separate from his teaching (#74).
    /// It travels with him between jobs. Older careers record the rate their incumbents already used.
    var baseNickelRate: Double {
        Self.schemeNickelRate(defense) + (nickelLean ?? identityNickelLean) * Self.nickelLeanSpread
    }

    static let nickelLeanSpread = 0.17

    static func schemeNickelRate(_ scheme: Coverage) -> Double { scheme == .quarters ? 0.75 : 0.53 }

    /// A separate seeded stream, so reading it never moves the career's random state.
    var identityNickelLean: Double {
        var taste = RandomSource(seed: UInt64(bitPattern: Int64(id)) ^ 0x4e1c_6e15_74d0_c0a7)
        return taste.unit() + taste.unit() - 1
    }

    /// How much of a new defense the coordinator installs each football week. A stronger teacher
    /// gets a new scheme on the field sooner; average teaching keeps the former nine-week install.
    var defensiveInstallStep: Double { Self.installStep(teaching: Double(teaching)) }

    private static func ratingEffect(_ rating: Double) -> Double {
        min(1, max(-1, (rating - 70) / 24))
    }

    static func installStep(teaching: Double) -> Double { 0.07 + 0.014 * ratingEffect(teaching) }

    /// An adaptable head coach follows the existing situational fourth-down read more consistently.
    var fourthDownDecisionScale: Double { 1 + 0.12 * Self.ratingEffect(Double(adaptation)) }

    /// A better film staff relies less on the ordinary baseline once it has charted the match-up.
    func gameFilmPrior(_ neutral: Double, assistedBy head: StaffMember?) -> Double {
        let review = head.map { 0.75 * Double(evaluation) + 0.25 * Double($0.evaluation) } ?? Double(evaluation)
        return neutral * (1 - 0.20 * Self.ratingEffect(review))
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
    case confirmActing(Int, as: StaffRole)

    public var role: StaffRole {
        switch self {
        case let .available(_, role), let .confirmActing(_, role): return role
        case .promotion: return .head
        }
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
        return head.callsOffense ? head : activeMember(.offense, at: club)
    }

    /// The caller leads the installation and the other offensive coach helps teach it.
    func offensiveInstallStep(at club: Int, caller proposed: StaffMember? = nil) -> Double {
        guard let caller = proposed ?? offensiveCaller(at: club) else { return 0.07 }
        let assistant = activeMember(caller.role == .head ? .offense : .head, at: club)
        let teaching = assistant.map { 0.75 * Double(caller.teaching) + 0.25 * Double($0.teaching) } ?? Double(caller.teaching)
        return StaffMember.installStep(teaching: teaching)
    }

    /// `successor` is the source club's own choice for the seat a promotion empties. Without one,
    /// or when he is no longer available, the cheapest qualified coach covers it.
    func appointment(_ route: StaffHireRoute, at club: Int, year: Int, successor: Int? = nil) -> PlannedStaffAppointment? {
        var next = self
        var hire: StaffMember
        var replacement: StaffMember?
        switch route {
        case let .available(id, role):
            guard let i = candidates.firstIndex(where: { $0.id == id }) else { return nil }
            hire = candidates[i]
            guard hire.role == role || (role == .head && hire.role.isCoordinator)
                || returningRole(for: hire, at: club) == role else { return nil }
            next.candidates.remove(at: i)
        case let .confirmActing(id, role):
            guard actingCoordinators?.contains(where: { $0.club == club && $0.role == role && $0.interim == id }) == true,
                  let caretaker = staffs[club].first(where: { $0.id == id && $0.role == role }) else { return nil }
            hire = caretaker
        case let .promotion(id, source):
            guard staffs.indices.contains(source), let i = staffs[source].firstIndex(where: { $0.id == id }),
                  [.offense, .defense, .special].contains(staffs[source][i].role),
                  let head = staffs[source].first(where: { $0.role == .head }) else { return nil }
            hire = staffs[source][i]
            let eligible = coordinatorCandidates(for: hire.role, at: source)
            let chosen = eligible.first { $0.id == successor }
            guard var assistant = chosen ?? eligible.min(by: { $0.salary(as: hire.role) < $1.salary(as: hire.role) }) else { return nil }
            assistant.role = hire.role
            next.actingCoordinators?.removeAll { $0.club == source && $0.role == hire.role }
            next.staffs[source][i] = assistant
            next.candidates.removeAll { $0.id == assistant.id }
            replacement = assistant
            hire.mentor = head.name
        }
        if route.role == .head, hire.role != .head, hire.role != .offense {
            let coachedOffense = appointments?.contains { $0.person == hire.id && $0.role == .offense } == true
            hire.callsOffense = hire.callsOffense && coachedOffense
        }
        hire.role = route.role
        guard let slot = staffs[club].firstIndex(where: { $0.role == hire.role }) else { return nil }
        next.actingCoordinators?.removeAll { $0.club == club && $0.role == hire.role }
        let outgoing = staffs[club][slot]
        if outgoing.id != hire.id { next.candidates.append(outgoing) }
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
    let install: SchemeInstallation
    let offensiveInstallStep: Double
    public var canHire: Bool { blockedClub == nil }

    public var summary: [String] {
        func money(_ amount: Int) -> String { String(format: "$%.2fM", Double(amount) / 1_000) }
        let delta = change == 0 ? "no change" : (change > 0 ? "+" : "−") + money(abs(change))
        var lines = ["\(hire.role.rawValue) · \(money(hire.salary))/yr", "Staff payroll · \(money(payroll)) / \(money(budget)) (\(delta))"]
        if let blockedClub { lines.append("Over budget · \(blockedClub)") }
        if hire.role == .head || hire.role == .offense {
            let role = caller.role == .head ? "HC" : "OC"
            var status = install.offense.summary
            if let start = install.offense.familiarity, start < 1 {
                let weeks = Int(ceil((1 - start) / offensiveInstallStep - 1e-9))
                status += ", ~\(weeks) \(weeks == 1 ? "week" : "weeks") to install"
            }
            lines.append("Offense · \(caller.attack.rawValue) (\(status)) · \(role) \(caller.name) calls plays")
        }
        if hire.role == .head || hire.role == .defense {
            var status = install.defense.summary
            if let start = install.defense.familiarity, start < 1 {
                let weeks = Int(ceil((1 - start) / defensiveCoordinator.defensiveInstallStep - 1e-9))
                status += ", ~\(weeks) \(weeks == 1 ? "week" : "weeks") to install"
            }
            lines.append("Defense · \(defensiveCoordinator.defense.rawValue) (\(status)) · DC \(defensiveCoordinator.name)")
        }
        if let replacement, let replacementClub {
            lines.append("\(replacement.role.rawValue) · \(replacement.name) at \(replacementClub)")
        }
        return lines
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
        if let caller = front.offensiveCaller(at: club), caller.id == coach.id {
            return "\(caller.jobProfile) · \(percent(plan.offensiveFamiliarity ?? 1)) familiar"
        }
        return coach.jobProfile
    }

    private func plannedStaffJob(_ route: StaffHireRoute) throws -> PlannedStaffAppointment {
        guard let club = userClub, let front = staffOffice, !front.retired else { throw StaffError.unavailable }
        if let source = route.source {
            guard clubs.indices.contains(source),
                  source == club || [.retention, .freeAgency, .draft, .camp].contains(market?.phase ?? .season) else { throw StaffError.unavailable }
        }
        var successor: Int?
        if case let .promotion(id, source) = route, source != club,
           let coach = front.staffs[source].first(where: { $0.id == id }) {
            successor = rivalSuccessor(replacing: coach, at: source, in: front)
        }
        guard let change = front.appointment(route, at: club, year: year, successor: successor) else {
            throw route.source == nil ? StaffError.unavailable : StaffError.budget
        }
        return change
    }

    public func previewStaffHire(_ route: StaffHireRoute) -> StaffHirePreview? {
        guard let club = userClub, let front = staffOffice, let plan = try? plannedStaffJob(route),
              let caller = plan.office.offensiveCaller(at: club),
              let dc = plan.office.activeMember(.defense, at: club) else { return nil }
        let payroll = plan.office.payroll(at: club)
        let install = SchemeInstallation(from: clubs[club].plan, offense: caller.attack, defense: dc.defense,
                                         lastPractice: front.lastPracticeBeforeInstall?[club])
        return StaffHirePreview(hire: plan.hire, caller: caller, defensiveCoordinator: dc, replacement: plan.replacement,
            replacementClub: route.source.map { clubs[$0].name }, blockedClub: plan.blockedClub.map { clubs[$0].name },
            payroll: payroll, change: payroll - front.payroll(at: club), budget: front.budgets[club], install: install,
            offensiveInstallStep: plan.office.offensiveInstallStep(at: club, caller: caller))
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
