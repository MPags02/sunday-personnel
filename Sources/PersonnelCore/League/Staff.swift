import Foundation

public enum StaffRole: String, Codable, CaseIterable, Identifiable {
    case head = "Head coach", offense = "Offensive coordinator", defense = "Defensive coordinator"
    case special = "Special teams", development = "Player development", scouting = "Scouting director", medical = "Medical director"
    public var id: Self { self }
    var base: Int {
        switch self { case .head: return 3_500; case .offense,.defense: return 1_300; default: return 550 }
    }
}

public struct StaffMember: Identifiable, Equatable, Codable {
    public var id: Int
    public var name: String
    public var role: StaffRole
    public var attack: Attack
    public var defense: Coverage
    public var teaching, adaptation, evaluation: Int
    public var specialty: Position
    public var callsOffense: Bool
    public var directionalPunts: Bool
    public var mentor: String?
    public var scoutingRegion: String { ["North", "West", "South", "East"][id % 4] }
    public var wins = 0, games = 0
    public var salary: Int { role.base + (teaching + adaptation + evaluation - 150) * role.base / 150 }

    static func generate(_ id: Int, _ role: StaffRole, random: inout RandomSource) -> Self {
        StaffMember(id: id, name: RosterFactory.name(using: &random), role: role,
                   attack: Attack.allCases[random.integer(0...3)], defense: Coverage.allCases[random.integer(0...2)],
                   teaching: random.integer(46...93), adaptation: random.integer(46...93), evaluation: random.integer(46...93),
                   specialty: Position.allCases[random.integer(0...(Position.allCases.count - 1))],
                   callsOffense: random.unit() < 0.45, directionalPunts: random.unit() < 0.5)
    }
}

public struct StaffOffice: Codable, Equatable {
    public var staffs: [[StaffMember]]
    public var candidates: [StaffMember]
    public var budgets: [Int]
    public var nextID: Int
    public var pressure: [Int] = Array(repeating: 0, count: 32)
    public var jobs: [String] = []
    public var secureJob = false
    public var retired = false

    init(clubs: [GameClub], offices: [JobOpening], random: inout RandomSource) {
        var staffs: [[StaffMember]] = []
        var budgets: [Int] = []
        var nextID = 1
        for club in clubs {
            var staff = StaffRole.allCases.map { role -> StaffMember in
                defer { nextID += 1 }
                return StaffMember.generate(nextID, role, random: &random)
            }
            staff[0].name = offices[club.id].coach
            for i in staff.indices {
                if [.head,.offense].contains(staff[i].role) { staff[i].attack = club.plan.offense }
                if staff[i].role == .defense { staff[i].defense = club.plan.defense }
            }
            staffs.append(staff)
            budgets.append(staff.reduce(0) { $0 + $1.salary } + random.integer(1_000...3_700))
        }
        self.staffs = staffs
        self.budgets = budgets
        self.candidates = []
        self.nextID = nextID
        replenish(random: &random)
    }

    mutating func replenish(random: inout RandomSource) {
        for role in StaffRole.allCases {
            let vacancies = max(0, 4 - candidates.filter { $0.role == role }.count)
            for _ in 0..<vacancies {
                candidates.append(StaffMember.generate(nextID, role, random: &random))
                nextID += 1
            }
        }
    }
}

public enum StaffError: String, LocalizedError {
    case budget = "The staff budget cannot cover this hire."
    case unavailable = "The candidate is unavailable for this job."
    public var errorDescription: String? { rawValue }
}

public extension Career {
    func staffMember(_ role: StaffRole, club: Int) -> StaffMember? {
        staffOffice?.staffs[club].first { $0.role == role }
    }

    mutating func hire(_ candidate: Int, for role: StaffRole) throws {
        guard let club = userClub, var front = staffOffice else { throw StaffError.unavailable }
        guard let index = front.candidates.firstIndex(where: { $0.id == candidate }),
              let slot = front.staffs[club].firstIndex(where: { $0.role == role }) else { throw StaffError.unavailable }
        var member = front.candidates[index]
        guard member.role == role || (role == .head && [.offense,.defense,.special].contains(member.role)) else { throw StaffError.unavailable }
        member.role = role
        let payroll = front.staffs[club].reduce(0) { $0 + $1.salary }
        let incumbent = front.staffs[club][slot]
        guard payroll - incumbent.salary + member.salary <= front.budgets[club] else { throw StaffError.budget }
        front.candidates.remove(at: index)
        front.candidates.append(incumbent)
        front.staffs[club][slot] = member
        front.replenish(random: &random)
        staffOffice = front
        refreshScheme(club)
        market?.appendNews("\(clubs[club].name) hired \(member.name) as \(role.rawValue.lowercased()).")
    }

    mutating func promoteCoordinator(_ role: StaffRole) throws {
        guard let club = userClub, var front = staffOffice, [.offense,.defense,.special].contains(role),
              let oldHead = front.staffs[club].firstIndex(where: { $0.role == .head }),
              let assistant = front.staffs[club].firstIndex(where: { $0.role == role }),
              let replacement = front.candidates.filter({ $0.role == role }).min(by: { $0.salary < $1.salary }),
              let source = front.candidates.firstIndex(where: { $0.id == replacement.id }) else { throw StaffError.unavailable }
        var promoted = front.staffs[club][assistant]
        let former = front.staffs[club][oldHead]
        promoted.mentor = former.name
        promoted.role = .head
        promoted.callsOffense = role == .offense
        let others = front.staffs[club].filter { $0.role != .head && $0.role != role }.reduce(0) { $0 + $1.salary }
        guard others + promoted.salary + replacement.salary <= front.budgets[club] else { throw StaffError.budget }
        front.staffs[club][oldHead] = promoted
        front.staffs[club][assistant] = replacement
        front.candidates.remove(at: source)
        front.candidates.append(former)
        staffOffice = front
        refreshScheme(club)
        market?.appendNews("\(clubs[club].name) promoted \(promoted.name) to head coach.")
    }

    mutating func refreshScheme(_ id: Int) {
        guard let head = staffMember(.head, club: id), let oc = staffMember(.offense, club: id),
              let dc = staffMember(.defense, club: id) else { return }
        let caller = head.callsOffense ? head : oc
        if clubs[id].plan.offense != caller.attack { clubs[id].plan.offensiveFamiliarity = 0.4 }
        if clubs[id].plan.defense != dc.defense { clubs[id].plan.defensiveFamiliarity = 0.4 }
        clubs[id].plan.offense = caller.attack
        clubs[id].plan.defense = dc.defense
        clubs[id].plan.adaptation = Double(caller.adaptation) / 100
        clubs[id].plan.directionalPunts = staffMember(.special, club: id)?.directionalPunts
        clubs[id].plan.recovery = Double(staffMember(.medical, club: id)?.evaluation ?? 65) / 100
        clubs[id].plan.extraProtection = min(0.93, (caller.attack == .protected ? 0.66 : 0.16) + Double(caller.teaching - 60) / 180)
        clubs[id].plan.blitzRate = (dc.defense == .press ? 0.49 : 0.16) + Double(dc.adaptation - 65) / 180
        clubs[id].plan.nickelRate = (dc.defense == .quarters ? 0.73 : 0.51) + Double(dc.teaching - 65) / 200
        offices[id].coach = head.name
    }

    /// Owner decisions use the original mandate and patience. The GM's old league keeps running.
    mutating func reviewOffices() {
        guard let user = userClub, var front = staffOffice, let finish = history.last else { return }
        var vacancies: [Int] = []
        for row in finish.standings {
            let id = row.id
            for slot in front.staffs[id].indices {
                front.staffs[id][slot].wins += row.wins
                front.staffs[id][slot].games += 17
            }
            let gap = offices[id].targetWins - row.wins
            front.pressure[id] = gap > 2 ? front.pressure[id] + 1 : max(0, front.pressure[id] - 1)
            if front.pressure[id] >= offices[id].patience && !(id == user && front.secureJob) {
                vacancies.append(id)
                front.pressure[id] = 0
                offices[id].reason = "Ownership opened the job after a \(row.label) season."
            }
        }
        if vacancies.contains(user) {
            front.jobs.append("\(year) · Dismissed by \(clubs[user].name) after finishing \(finish.standings[user].label).")
            userClub = nil
            let available = vacancies.filter { $0 != user }
            openings = Array(available.prefix(3))
            for id in Standings.ranked(finish.standings).reversed().map(\.id) where openings.count < 3 && id != user && !openings.contains(id) {
                offices[id].reason = "The incumbent's contract ended after the season."
                openings.append(id)
            }
        }
        for id in vacancies where id != user {
            guard let head = front.staffs[id].firstIndex(where: { $0.role == .head }),
                  let candidateIndex = front.candidates.firstIndex(where: { $0.role == .head }) else { continue }
            let former = front.staffs[id][head]
            front.staffs[id][head] = front.candidates.remove(at: candidateIndex)
            front.candidates.append(former)
        }
        front.replenish(random: &random)
        staffOffice = front
        for id in vacancies { refreshScheme(id) }
    }
}
