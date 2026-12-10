import Foundation

/// A rival's spring review of its offensive and defensive coordinators (#133). A club shops a sitting
/// coordinator when a new head coach takes over, or when, over his seasons in the job (at least two,
/// the last three at most), his unit finished below its personnel on average: points scored (OC) or
/// allowed (DC) against the club's own staff read of the players who did the work. It then compares
/// his full evaluation (the #160 outlook less price, his installed system counting for him) with the
/// best affordable candidate's, after charging him for the shortfall, and hires the candidate only if
/// he comes out ahead. A coordinator whose unit performs is never shopped by his own head coach, however
/// long he holds the job. The other specialists have a separate spring review (#398).
enum CoordinatorReview {
    static let seasonsBeforeReview = 2
    /// Margin per game a shopped coordinator is charged for each unit of standing (a share of the league,
    /// 0 last to 1 first) by which his unit's mean result fell below its personnel. Set so rival
    /// coordinator turnover lands a little below the NFL's (#133 decision).
    static let resultsCredit = 10.0

    /// Season results in the job, oldest first: result standing less personnel standing.
    static func shopsTheJob(_ results: [Double]) -> Bool {
        results.count >= seasonsBeforeReview && results.reduce(0, +) < 0
    }

    /// What a shopped coordinator is charged for his unit's results.
    static func shortfall(_ results: [Double]) -> Double {
        results.isEmpty ? 0 : max(0, -results.reduce(0, +) / Double(results.count))
    }
}

extension StaffRole {
    var unitPositions: Set<Position> {
        switch self {
        case .offense: return [.qb, .rb, .wr, .te, .ot, .og, .c]
        case .defense: return [.edge, .dt, .lb, .cb, .s]
        default: return []
        }
    }
}

extension Career {
    /// Completed seasons a coach has held this job at this club, counting the original staff from the first season.
    func seasonsInJob(_ coach: StaffMember, at club: Int, office: StaffOffice, through season: Int) -> Int {
        let start = (office.appointments ?? []).last { $0.person == coach.id && $0.club == club && $0.role == coach.role }
            .map { $0.year + 1 } ?? (history.first?.year ?? season)
        return max(0, season - start + 1)
    }

    /// Who did each club's unit work in a completed season: (player, club, snaps at his position there).
    /// Players no longer in the league are left out.
    func unitWork(_ role: StaffRole, season: Int, people: [Int: (player: Athlete, club: Int)]) -> [(player: Athlete, club: Int, snaps: Double)] {
        let positions = role.unitPositions
        var out: [(player: Athlete, club: Int, snaps: Double)] = []
        for id in people.keys.sorted() {
            guard let athlete = people[id]?.player, let line = filedSeasons(for: id)?.last(where: { $0.year == season }),
                  let work = line.workByClub(in: season, hasTeamLines: teamStatistics != nil) else { continue }
            let position = line.position ?? athlete.position
            guard positions.contains(position) else { continue }
            for club in work.keys.sorted() where clubs.indices.contains(club) {
                let snaps = Double(work[club]!.positionSnaps(at: position))
                if snaps > 0 { out.append((athlete, club, snaps)) }
            }
        }
        return out
    }

    /// Each club's unit personnel: the snap-weighted staff read, by `observer`, of the players who did the work.
    func unitPersonnel(_ work: [(player: Athlete, club: Int, snaps: Double)], observer: Int, reads: inout [Int: Int]) -> [Int: Double] {
        var total: [Int: Double] = [:], weight: [Int: Double] = [:]
        for row in work {
            let grade: Int
            if let known = reads[row.player.id] { grade = known } else {
                grade = staffGrade(of: row.player, for: observer)
                reads[row.player.id] = grade
            }
            total[row.club, default: 0] += row.snaps * Double(grade)
            weight[row.club, default: 0] += row.snaps
        }
        return weight.reduce(into: [:]) { $0[$1.key] = total[$1.key]! / $1.value }
    }

    /// The share of the league a club finished ahead of on a measure (ties count half).
    static func standing(of club: Int, in values: [Int: Double]) -> Double? {
        guard let mine = values[club], values.count > 1 else { return nil }
        let ahead = values.values.reduce(0.0) { $0 + ($1 < mine ? 1 : $1 == mine ? 0.5 : 0) } - 0.5
        return ahead / Double(values.count - 1)
    }

    /// The unit's result standing (points scored, or points allowed) less its personnel standing,
    /// as the club reads it, for each season. `film` caches each season's unit work.
    func unitResults(_ role: StaffRole, at club: Int, seasons: [Int], people: [Int: (player: Athlete, club: Int)],
                     film: inout [Int: [(player: Athlete, club: Int, snaps: Double)]]) -> [Double]? {
        var reads: [Int: Int] = [:]
        var out: [Double] = []
        for season in seasons {
            guard let finish = history.first(where: { $0.year == season }) else { return nil }
            var points: [Int: Double] = [:]
            for row in finish.standings where row.wins + row.losses + row.ties > 0 {
                points[row.id] = role == .offense ? Double(row.pointsFor) : -Double(row.pointsAgainst)
            }
            if film[season] == nil { film[season] = unitWork(role, season: season, people: people) }
            let personnel = unitPersonnel(film[season]!, observer: club, reads: &reads)
            guard let result = Self.standing(of: club, in: points), let talent = Self.standing(of: club, in: personnel) else { return nil }
            out.append(result - talent)
        }
        return out
    }

    /// The unit's results in this coordinator's job (up to his last three seasons), oldest first.
    func unitRecord(_ coach: StaffMember, at club: Int, office: StaffOffice, people: [Int: (player: Athlete, club: Int)],
                    film: inout [Int: [(player: Athlete, club: Int, snaps: Double)]]) -> [Double] {
        guard let last = history.last?.year else { return [] }
        let held = seasonsInJob(coach, at: club, office: office, through: last)
        guard held > 0 else { return [] }
        let seasons = Array((last - min(3, held) + 1)...last)
        return unitResults(coach.role, at: club, seasons: seasons, people: people, film: &film) ?? []
    }

    /// The candidate the club would hire over its sitting coordinator, if one beats him on the full evaluation.
    /// The sitting coordinator's installed system counts for him.
    func reviewReplacement(for coach: StaffMember, at club: Int, in office: StaffOffice, shortfall: Double = 0,
                           lastSeasonUnitSnaps: Int? = nil) -> Int? {
        let role = coach.role
        let room = office.budgets[club] - office.payroll(at: club) + coach.salary(as: role)
        let work = returningSystemWork(for: role, at: club, lastSeasonUnitSnaps: lastSeasonUnitSnaps)
        guard let best = bestCoordinator(for: role, at: club, room: room, in: office, systemWork: work),
              best.value > coordinatorValue(coach, as: role, at: club, office: office, systemWork: work)
                - CoordinatorReview.resultsCredit * shortfall else { return nil }
        return best.coach.id
    }

    /// Rivals review their offensive (when he calls plays) and defensive coordinators, worst finish first.
    /// The GM's staff is never reviewed here. Returns the clubs whose staff changed.
    func reviewCoordinators(_ front: inout StaffOffice, newHeads: Set<Int>, year: Int) -> Set<Int> {
        guard let finish = history.last else { return [] }
        let people = currentPersonnel()
        var film: [StaffRole: [Int: [(player: Athlete, club: Int, snaps: Double)]]] = [.offense: [:], .defense: [:]]
        var unitSnaps: [Int: [StaffRole: Int]]?
        var changed: Set<Int> = []
        for club in Standings.ranked(finish.standings).reversed().map(\.id) where club != userClub {
            guard let head = front.staffs[club].first(where: { $0.role == .head }) else { continue }
            for role in [StaffRole.offense, .defense] {
                // Under a head coach who calls the offense, the unit's results are his. Only a new head
                // reviews that coordinator, and with nothing on the field at stake, only on price.
                let headCalls = role == .offense && head.callsOffense
                if headCalls && !newHeads.contains(club) { continue }
                guard let coach = front.staffs[club].first(where: { $0.role == role }),
                      front.appointments?.contains(where: { $0.year == year && $0.club == club && $0.person == coach.id }) != true
                else { continue }
                let record = headCalls ? [] : unitRecord(coach, at: club, office: front, people: people, film: &film[role]!)
                let shortfall = CoordinatorReview.shortfall(record)
                guard newHeads.contains(club) || CoordinatorReview.shopsTheJob(record) else { continue }
                if unitSnaps == nil { unitSnaps = coordinatorSeasonSnaps(in: finish.year) }
                let snaps = unitSnaps?[club]?[role] ?? 0
                guard let pick = reviewReplacement(for: coach, at: club, in: front, shortfall: shortfall,
                                                   lastSeasonUnitSnaps: snaps),
                      let change = front.appointment(.available(pick, as: role), at: club, year: year),
                      change.blockedClub == nil else { continue }
                front = change.office
                changed.insert(club)
            }
        }
        return changed
    }
}
