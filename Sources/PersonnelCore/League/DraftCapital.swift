import Foundation

/// One grade describes execution at a position. Draft capital also buys the work available at that position.
enum DraftCapital {
    /// The share of a prospect's scouted room to grow that a club counts as present value on draft day.
    static let upsideWeight = 0.4

    static func talent(_ grade: Int, at position: Position) -> Double {
        let starterCost = Double(position.starterSalary)
        let reserveShare = Double(position.rosterSize - position.startingJobs) / Double(position.rosterSize)
        let starterWeight = min(1, sqrt(starterCost / 10_000))
        let work = starterWeight + (1 - starterWeight) * reserveShare
        return 48 + Double(grade - 48) * work + 3 * log(starterCost / 5_000)
    }

    static func scarcity(grade: Int, alternative: Int?) -> Double {
        // A room without another scouted option still has the league's vacancy baseline.
        let fallback = alternative ?? 43
        return max(-4, min(4, Double(grade - fallback - 10) * 0.22))
    }

    static func incumbent(grade: Int, age: Int, control: Int, at position: Position) -> Int {
        let laterPeak = [.qb, .k, .p].contains(position) ? 4 : 0
        let succession = min(5, max(0, age - 30 - laterPeak)) + (control <= 1 ? 2 : 0)
        return grade - succession
    }

    static func competition(grade: Int, at position: Position, seats: Int, incumbent: Int, veteran: Int?, later: Int? = nil) -> Double {
        let floor = max(incumbent, veteran ?? 43)
        let need = max(-4, min(6, Double(72 - floor) * 0.36))
        // A reserve can rotate or cover an injury when the club carries multiple players at the position.
        let concentration = Double(seats) / Double(position.rosterSize)
        let alternative = max(floor, later ?? 43)
        let sameJob = max(0, Double(alternative + 15 - grade)) * concentration * concentration
        return need - min(18, sameJob)
    }

    /// Only one quarterback plays on a normal snap. Consider which funded reserve job this prospect can actually win.
    static func quarterbackReserveCompetition(_ estimate: ScoutingEstimate, rankedRoom: [Int]) -> Double {
        guard rankedRoom.count >= 2 else { return 0 }
        // The same uncertain report applies to winning the backup and emergency jobs.
        return rankedRoom.dropFirst().prefix(2).reduce(0) { cost, incumbent in
            cost + Double(max(0, incumbent - estimate.low) + max(0, incumbent - estimate.high)) / 2
        }
    }

    /// What a selection costs when the position room has no seat for him. A prospect who would not make the room
    /// costs the most; one who would only edge out the last reserve of a full room costs a little; a reserve for a
    /// room short of its working depth is worth extra.
    static func crowding(grade: Int, room: [Int], at position: Position, seats: Int) -> Double {
        let capacity = position.rosterSize
        let ahead = room.filter { $0 >= grade }.count
        if ahead >= capacity { return min(16, 8 + Double(room[capacity - 1] - grade)) }
        guard ahead >= seats else { return 0 }
        if room.count >= capacity { return max(0, 5 - Double(grade - room[capacity - 1]) * 0.5) }
        return room.count < position.minimumRosterDepth ? -3 : 0
    }

    /// What another selection costs at a position where the club has already drafted this year (#568). Rookies at
    /// one position share the same reserve seats, practice snaps and position coach, so each one a club adds to a
    /// class is worth less to it than the one before. A room with few reserve seats fills soonest, and only one
    /// quarterback takes the first-team practice snaps a rookie passer needs.
    static func classCrowding(taken: Int, at position: Position) -> Double {
        guard taken > 0 else { return 0 }
        let reserves = Double(max(1, position.rosterSize - position.startingJobs))
        return 2 * Double(taken * taken) * (1 + 1 / reserves) * (position == .qb ? 2.5 : 1)
    }
}

extension DraftOffice {
    /// How many players a club has already selected at each position in this draft.
    func classCount(for club: Int) -> [Position: Int] {
        Dictionary(grouping: selected.filter { $0.teamID == club }, by: \.athlete.position).mapValues(\.count)
    }
}

/// Free agents who can play by opening day and the public tape all clubs can consult during a draft turn.
struct DraftVeteranPool {
    let byPosition: [Position: [Athlete]]
    let scoutingFilm: [Int: ProScoutingFilmEvidence]
    let medical: [Int: Career.ContractMedicalSummary]

    init(game: Career) {
        let recovery = MedicalCalendar.beforeContract(phase: .draft, week: game.week,
                                                      played: game.completedPreseasonGames, offset: 0)
        let eligible = (game.market?.freeAgents ?? []).filter { $0.weeksOut <= recovery }
        byPosition = Dictionary(grouping: eligible, by: \.position)
        scoutingFilm = Dictionary(uniqueKeysWithValues: eligible.lazy.map { ($0.id, game.proScoutingFilm(for: $0)) })
        let filed = game.medicalArchive.filed
        medical = Dictionary(uniqueKeysWithValues: eligible.lazy.filter { filed[$0.id] != nil }
            .map { ($0.id, game.contractMedicalSummary(for: $0.id)) })
    }
}

extension Career {
    /// The club's read of every player in each of its position rooms, injured reserve included, best first.
    func draftRooms(_ depth: [Position: [Athlete]], for club: Int) -> [Position: [Int]] {
        depth.mapValues { players in players.map { staffGrade(of: $0, for: club) }.sorted(by: >) }
    }

    func draftQuarterbackRoom(on roster: [Athlete], for club: GameClub, selected: [Prospect], scout: StaffMember?) -> [Int] {
        let role = PlayerRole.preferred(at: .qb, in: club.plan)
        // Nobody has practiced between picks. A club still has the report it used to select this quarterback.
        let rookies = Dictionary(uniqueKeysWithValues: selected.filter {
            $0.teamID == club.id && $0.athlete.position == .qb
        }.map { ($0.id, $0.rivalDraftGrade(for: role, club: club.id, scout: scout)) })
        return roster.compactMap { player in
            let years = (market?.contracts[player.id]?.years ?? 0) + (market?.extensions[player.id]?.years ?? 0)
            guard years > 0 else { return nil }
            // A veteran is judged by the club's staff read, built on the film and practice it has of him.
            let grade = rookies[player.id] ?? staffGrade(of: player, for: club.id)
            return DraftCapital.incumbent(grade: grade, age: player.age, control: years, at: .qb)
        }.sorted(by: >)
    }

    /// The club's read of each player under contract at a position, discounted for age and remaining control,
    /// best first. The draft compares a prospect with the starter it would have to replace.
    func draftIncumbentGrades(_ players: [Athlete], at position: Position, for club: Int) -> [Int] {
        players.map {
            let control = (market?.contracts[$0.id]?.years ?? 0) + (market?.extensions[$0.id]?.years ?? 0)
            return DraftCapital.incumbent(grade: staffGrade(of: $0, for: club), age: $0.age, control: control, at: position)
        }.sorted(by: >)
    }

    /// The last starter's grade at each position by the club's own read, which a prospect must beat to start.
    func draftJobFloors(for club: GameClub, depth: [Position: [Athlete]], quarterbacks: [Int]) -> [Position: Int] {
        Dictionary(uniqueKeysWithValues: Position.allCases.map { position in
            if position == .qb { return (position, quarterbacks.first ?? 43) }
            let seats = position.startingJobs(in: club.plan)
            let grades = draftIncumbentGrades(depth[position] ?? [], at: position, for: club.id)
            return (position, grades.count < seats ? 43 : grades[seats - 1])
        })
    }

    func affordableDraftAlternatives(for club: GameClub, using preparedPool: DraftVeteranPool? = nil) -> [Position: Int] {
        guard let market else { return [:] }
        let room = market.capRoom(for: club)
        guard room >= 750 else { return [:] }
        let pool = preparedPool ?? DraftVeteranPool(game: self)
        guard !pool.byPosition.isEmpty else { return [:] }
        let quotes = draftVeteranQuotes(for: club.id, scoutingFilm: pool.scoutingFilm, medical: pool.medical)
        var fallback: [Position: Int] = [:]
        for (position, players) in pool.byPosition {
            let budget = min(room, max(750, min(2_500, position.starterSalary / 2)))
            var candidates: [(player: Athlete, grade: Int)] = players.map { player in
                (player, overallRead(of: player, by: club.id, film: pool.scoutingFilm[player.id]))
            }
            candidates.sort { left, right in
                if left.grade != right.grade { return left.grade > right.grade }
                return left.player.id < right.player.id
            }
            let bridge = try! Deal(annual: budget, years: 1, guaranteed: budget, shape: .even)
            let available = candidates.first { candidate in
                guard quotes.price(candidate.player) <= budget else { return false }
                let personal = quotes.agent(candidate.player)
                return Evaluation.appeal(of: bridge, to: candidate.player, club: club, value: personal) >= market.acceptanceTarget(for: personal)
            }
            fallback[position] = available?.grade
        }
        return fallback
    }
}
