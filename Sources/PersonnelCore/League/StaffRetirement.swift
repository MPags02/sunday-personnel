import Foundation

/// Coaches age, retire and are replaced by new people (#574). Every draw here comes from a stream seeded by the
/// league, the season and the coach, never from a shared stream.
extension StaffMember {
    static let retirementAge = 60

    /// The age a coach is taken to be when the league first files one for him.
    static func openingAge(id: Int, leagueSeed: UInt64) -> Int {
        var random = RandomSource(seed: leagueSeed ^ 0x41c6_4e6d_a3b1_95f7 ^ (UInt64(bitPattern: Int64(id)) &* 0x9e37_79b9_7f4a_7c15))
        return random.integer(32...62)
    }

    /// The chance a coach of this age steps away after a season: 8% at 60, rising five points a year.
    static func retirementChance(age: Int) -> Double {
        age < retirementAge ? 0 : min(0.7, 0.08 + 0.05 * Double(age - retirementAge))
    }

    /// A newcomer to the candidate pool, early in his coaching career.
    static func newcomer(_ id: Int, _ role: StaffRole, year: Int, leagueSeed: UInt64) -> Self {
        var random = RandomSource(seed: leagueSeed ^ 0x7f4a_7c15_d2b7_4407 ^ (UInt64(bitPattern: Int64(id)) &* 0xbf58_476d_1ce4_e5b9))
        var person = generate(id, role, random: &random)
        person.born = year - random.integer(role == .head ? 38...50 : 31...45)
        return person
    }
}

extension StaffOffice {
    /// Files a birth year for everyone who has none: a new league's first staffs, coaches from an older save at
    /// their first spring review, and men who joined the pool during a season.
    mutating func fileAges(year: Int, leagueSeed: UInt64) {
        func stamp(_ person: inout StaffMember) {
            if person.born == nil { person.born = year - StaffMember.openingAge(id: person.id, leagueSeed: leagueSeed) }
        }
        for club in staffs.indices { for index in staffs[club].indices { stamp(&staffs[club][index]) } }
        for index in candidates.indices { stamp(&candidates[index]) }
    }
}

public extension Career {
    /// A coach's age this season. Before his first spring review files a birth year, it is the age that review will use.
    func age(of coach: StaffMember) -> Int {
        coach.born.map { year - $0 } ?? StaffMember.openingAge(id: coach.id, leagueSeed: leagueSeed)
    }

    /// His record line with his age in front.
    func recordSummary(for coach: StaffMember) -> String { "Age \(age(of: coach)) · " + coach.recordSummary }
}

extension Career {
    static let candidatesKeptPerRole = 8

    /// After the spring reviews: rival coaches of retirement age may step away, with the club appointing the best
    /// man it can afford, and the out-of-work pool loses its oldest and gains a newcomer at every job.
    /// The GM's staff is his to change, so it is never touched here. Returns the clubs whose staff changed.
    func retireStaff(_ front: inout StaffOffice, protecting user: Int?, year: Int) -> Set<Int> {
        let seed = leagueSeed
        front.fileAges(year: year, leagueSeed: seed)

        func retires(_ person: StaffMember, idle: Bool) -> Bool {
            guard let age = person.born.map({ year - $0 }), age >= StaffMember.retirementAge else { return false }
            var random = RandomSource(seed: seed ^ 0x2545_f491_4f6c_dd1d ^ (UInt64(year) &* 0x94d0_49bb_1331_11eb)
                ^ (UInt64(bitPattern: Int64(person.id)) &* 0x9e37_79b9_7f4a_7c15))
            return random.unit() < StaffMember.retirementChance(age: age) * (idle ? 2 : 1)
        }

        // Out-of-work coaches go first, so nobody is hired this spring and gone before the season.
        front.candidates.removeAll { retires($0, idle: true) }

        var changed: Set<Int> = []
        for club in front.staffs.indices where club != user {
            for role in StaffRole.allCases {
                guard let coach = front.staffs[club].first(where: { $0.role == role }),
                      front.actingCoordinators?.contains(where: { $0.club == club && $0.interim == coach.id }) != true,
                      front.appointments?.contains(where: { $0.year == year && $0.club == club && $0.person == coach.id }) != true,
                      retires(coach, idle: false) else { continue }
                let room = front.budgets[club] - front.payroll(at: club) + coach.salary(as: role)
                let pick: Int?
                switch role {
                case .offense, .defense:
                    pick = bestCoordinator(for: role, at: club, room: room, in: front,
                                           systemWork: returningSystemWork(for: role, at: club))?.coach.id
                default:
                    pick = front.candidates.filter { $0.role == role && $0.salary <= room }.max { a, b in
                        let first = a.teaching + a.adaptation + (role == .head ? 0 : a.evaluation)
                        let second = b.teaching + b.adaptation + (role == .head ? 0 : b.evaluation)
                        return first != second ? first < second : a.id > b.id
                    }?.id
                }
                // With nobody affordable to take the job, he stays another year.
                guard let pick, let change = front.appointment(.available(pick, as: role), at: club, year: year),
                      change.blockedClub == nil else { continue }
                front = change.office
                front.candidates.removeAll { $0.id == coach.id }
                changed.insert(club)
            }
        }

        for role in StaffRole.allCases {
            front.candidates.append(StaffMember.newcomer(front.nextID, role, year: year, leagueSeed: seed))
            front.nextID += 1
            // A crowded pool loses the men who have been coaching longest.
            let pool = front.candidates.filter { $0.role == role }.sorted { a, b in
                let first = a.born ?? year, second = b.born ?? year
                return first != second ? first < second : a.id < b.id
            }
            let surplus = Set(pool.prefix(max(0, pool.count - Self.candidatesKeptPerRole)).map(\.id))
            front.candidates.removeAll { surplus.contains($0.id) }
        }
        return changed
    }
}
