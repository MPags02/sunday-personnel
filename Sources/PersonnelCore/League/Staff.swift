import Foundation

extension StaffPlan {
    static let newSchemeFamiliarity = 0.4
}

public enum StaffRole: String, Codable, CaseIterable, Identifiable {
    case head = "Head coach", offense = "Offensive coordinator", defense = "Defensive coordinator"
    case special = "Special teams", development = "Player development", scouting = "Scouting director", medical = "Medical director"
    public var id: Self { self }
    var base: Int {
        switch self { case .head: return 3_500; case .offense,.defense: return 1_300; default: return 550 }
    }
}

public struct StaffPlayoffRecord: Equatable, Codable {
    public private(set) var wins = 0, losses = 0, championships = 0
    var earlierResultsUnverified = false

    mutating func record(_ result: Fixture, for club: Int) {
        if result.winner == club {
            wins += 1
            if result.week == 22 { championships += 1 }
        } else {
            losses += 1
        }
    }

    var summary: String {
        guard wins + losses > 0 else { return "Earlier playoff results unverified" }
        let label = earlierResultsUnverified ? "Recorded playoffs" : "Playoffs"
        let titles = championships == 0 ? "" :
            " · \(championships) \(championships == 1 ? "championship" : "championships")"
        return "\(label) \(wins)–\(losses)\(titles)"
    }
}

public struct StaffMember: Identifiable, Equatable, Codable {
    public var id: Int
    public var name: String
    public var role: StaffRole
    public var attack: Attack
    public var defense: Coverage
    public var teaching, adaptation, evaluation: Int
    /// Recorded only for a defensive coordinator who was already calling a club's defense in an older career.
    var nickelLean: Double?
    public var specialty: Position
    public var callsOffense: Bool
    public var directionalPunts: Bool
    public var mentor: String?
    public var scoutingRegion: String { ["North", "West", "South", "East"][id % 4] }
    public var wins = 0, games = 0
    var coordinatorService: [Int: StaffRole]?
    var missingTenureGames: Bool?
    public internal(set) var playoffRecord: StaffPlayoffRecord?
    var defensiveCallRecords: [CoordinatorCallRecord]?
    public var recordSummary: String {
        let record = games == 0 ? "No regular-season games recorded" :
            "\(wins) \(wins == 1 ? "win" : "wins") in \(games) regular-season \(games == 1 ? "game" : "games") on staff"
        let regular = missingTenureGames == true ? record + " · Earlier games unverified" : record
        return [regular, playoffRecord?.summary].compactMap { $0 }.joined(separator: " · ")
    }
    public var salary: Int { salary(as: role) }
    public func salary(as job: StaffRole) -> Int { job.base + (teaching + adaptation + evaluation - 150) * job.base / 150 }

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
    public var appointments: [CoachAppointment]?
    var actingCoordinators: [ActingCoordinator]?
    var lastPracticeBeforeInstall: [Int: PracticedSchemes]?
    var creditsGamesAsPlayed: Bool?
    var creditsPlayoffsAsPlayed: Bool?
    /// Older careers set base nickel from the coordinator's teaching. True once incumbents keep their rate.
    var nickelLeansRecorded: Bool?
    private var previousDefensiveCallers: [Int: Int]?

    init(clubs: [GameClub], offices: [JobOpening], random: inout RandomSource) {
        creditsGamesAsPlayed = true
        creditsPlayoffsAsPlayed = true
        nickelLeansRecorded = true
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

    mutating func creditRegularSeasonGame(_ fixture: Fixture, year: Int, game: GameRecord) {
        guard fixture.week <= 18, fixture.homeScore != nil, fixture.awayScore != nil else { return }
        var homeCalls = DefensiveCalls(), awayCalls = DefensiveCalls()
        for play in game.events {
            if play.offenseID == fixture.away { homeCalls.record(play) }
            else if play.offenseID == fixture.home { awayCalls.record(play) }
        }
        for club in [fixture.home, fixture.away] {
            for index in staffs[club].indices {
                staffs[club][index].recordCoordinatorService(at: club)
                staffs[club][index].games += 1
                if fixture.winner == club { staffs[club][index].wins += 1 }
                if staffs[club][index].role == .defense {
                    let coach = staffs[club][index].id
                    let continued = previousDefensiveCallers?[club] == coach
                    staffs[club][index].creditDefense(club == fixture.home ? homeCalls : awayCalls,
                        year: year, club: club, week: fixture.week, continued: continued)
                    if previousDefensiveCallers == nil { previousDefensiveCallers = [:] }
                    previousDefensiveCallers?[club] = coach
                }
            }
        }
    }

    mutating func creditPlayoffGame(_ fixture: Fixture) {
        guard (19...22).contains(fixture.week), fixture.winner != nil else { return }
        for club in [fixture.home, fixture.away] {
            for index in staffs[club].indices {
                staffs[club][index].recordCoordinatorService(at: club)
                var record = staffs[club][index].playoffRecord ?? StaffPlayoffRecord()
                record.record(fixture, for: club)
                staffs[club][index].playoffRecord = record
            }
        }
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

    mutating func record(_ member: StaffMember, at club: Int, from previous: Int?, year: Int) {
        if appointments == nil { appointments = [] }
        appointments?.append(CoachAppointment(year: year, club: club, previousClub: previous, person: member.id,
                                              name: member.name, role: member.role, mentor: member.mentor))
    }

    /// A coordinator can leave a successful staff for a head job. Both payrolls
    /// must cover the appointments before either club gives up its incumbent.
    mutating func promote(_ coach: Int, from source: Int, to destination: Int, year: Int, successor: Int? = nil) -> Bool {
        guard let change = appointment(.promotion(coach, from: source), at: destination, year: year, successor: successor),
              change.blockedClub == nil else { return false }
        self = change.office
        return true
    }
}

extension StaffMember {
    var receiverMotionPreference: Double {
        var preference = RandomSource(seed: UInt64(bitPattern: Int64(id)) ^ 0x9525072fe8c81e05)
        return preference.unit()
    }

    var fourthDownWillingness: Double {
        var tendency = RandomSource(seed: UInt64(bitPattern: Int64(id)) ^ 0xb63a40eb571fd28c)
        return tendency.unit()
    }

    // A caller keeps this preference when changing jobs, including in older careers.
    var sneakPreference: Double {
        let identity = UInt64(id) ^ (UInt64(teaching) << 24) ^ (UInt64(adaptation) << 40)
        var tendency = RandomSource(seed: identity ^ 0x20dd6fab502dc041)
        return tendency.unit()
    }
}

public struct CoachAppointment: Codable, Equatable {
    public let year, club: Int
    public let previousClub: Int?
    public let person: Int
    public let name: String
    public let role: StaffRole
    public let mentor: String?
    public internal(set) var acting: Bool?
    public var jobTitle: String { acting == true ? "Acting " + role.rawValue.lowercased() : role.rawValue }
}

public enum StaffError: String, LocalizedError {
    case budget = "The staff budget cannot cover this hire."
    case unavailable = "The candidate is unavailable for this job."
    public var errorDescription: String? { rawValue }
}

public extension Career {
    func staffMember(_ role: StaffRole, club: Int) -> StaffMember? {
        staffOffice?.activeMember(role, at: club)
    }

    mutating func hire(_ candidate: Int, for role: StaffRole) throws {
        try fillStaffJob(.available(candidate, as: role))
    }

    mutating func promoteCoordinator(_ role: StaffRole) throws {
        guard let club = userClub, let member = staffMember(role, club: club) else { throw StaffError.unavailable }
        try appointHeadCoach(member.id, from: club)
    }

    mutating func appointHeadCoach(_ coach: Int, from source: Int) throws {
        try fillStaffJob(.promotion(coach, from: source))
    }

    mutating func refreshScheme(_ id: Int) {
        guard let head = staffMember(.head, club: id), let caller = staffOffice?.offensiveCaller(at: id),
              let dc = staffMember(.defense, club: id) else { return }
        let before = clubs[id].plan
        if before.offense != caller.attack || before.defense != dc.defense {
            let lastPractice = staffOffice?.lastPracticeBeforeInstall?[id]
            let install = SchemeInstallation(from: before, offense: caller.attack, defense: dc.defense, lastPractice: lastPractice)
            if let lastPractice {
                if lastPractice.offense == caller.attack && lastPractice.defense == dc.defense {
                    staffOffice?.lastPracticeBeforeInstall?.removeValue(forKey: id)
                }
            } else {
                if staffOffice?.lastPracticeBeforeInstall == nil { staffOffice?.lastPracticeBeforeInstall = [:] }
                staffOffice?.lastPracticeBeforeInstall?[id] = PracticedSchemes(before)
            }
            if before.offense != caller.attack { clubs[id].plan.offensiveFamiliarity = install.offense.familiarity }
            if before.defense != dc.defense { clubs[id].plan.defensiveFamiliarity = install.defense.familiarity }
        }
        clubs[id].plan.offense = caller.attack
        clubs[id].plan.sneakPreference = caller.sneakPreference
        clubs[id].plan.receiverMotionPreference = caller.receiverMotionPreference
        clubs[id].plan.fourthDownWillingness = head.fourthDownWillingness
        clubs[id].plan.defense = dc.defense
        clubs[id].plan.adaptation = Double(caller.adaptation) / 100
        clubs[id].plan.defensiveAdaptation = Double(dc.adaptation) / 100
        clubs[id].plan.directionalPunts = staffMember(.special, club: id)?.directionalPunts
        clubs[id].plan.specialTeamsTeaching = staffMember(.special, club: id).map { Double($0.teaching) / 100 }
        clubs[id].plan.specialTeamsAdaptation = staffMember(.special, club: id).map { Double($0.adaptation) / 100 }
        clubs[id].plan.recovery = Double(staffMember(.medical, club: id)?.evaluation ?? 65) / 100
        clubs[id].plan.extraProtection = min(0.93, (caller.attack == .protected ? 0.66 : 0.16) + Double(caller.teaching - 60) / 180)
        clubs[id].plan.blitzRate = dc.baseBlitzRate
        clubs[id].plan.nickelRate = dc.baseNickelRate
        offices[id].coach = head.name
    }

    /// Older careers tied base nickel to teaching. A defensive coordinator already on a staff keeps the rate
    /// his club used, so reopening a save changes no defense; everyone else gets his own lean (#74).
    mutating func restoreCoordinatorNickelLeans() {
        guard var front = staffOffice, front.nickelLeansRecorded != true else { return }
        front.nickelLeansRecorded = true
        for club in clubs.indices where front.staffs.indices.contains(club) {
            guard let dc = front.staffs[club].firstIndex(where: { $0.role == .defense }) else { continue }
            let plan = clubs[club].plan
            front.staffs[club][dc].nickelLean = (plan.baseNickelRate - StaffMember.schemeNickelRate(plan.defense))
                / StaffMember.nickelLeanSpread
        }
        staffOffice = front
    }

    /// Older versions posted a whole season when ownership met. Credit an unfinished
    /// season only for posts that were held throughout the recorded games.
    mutating func restoreStaffRecords() {
        restoreStaffPlayoffs()
        guard var front = staffOffice, front.creditsGamesAsPlayed != true else { return }
        front.creditsGamesAsPlayed = true
        if market?.phase == .season || market?.phase == .review {
            let changes = (front.appointments ?? []).filter { $0.year == year }
            for row in Standings.table(schedule) where row.wins + row.losses + row.ties > 0 {
                for index in front.staffs[row.id].indices {
                    let role = front.staffs[row.id][index].role
                    if changes.contains(where: { $0.club == row.id && $0.role == role }) {
                        front.staffs[row.id][index].missingTenureGames = true
                    } else {
                        front.staffs[row.id][index].wins += row.wins
                        front.staffs[row.id][index].games += row.wins + row.losses + row.ties
                    }
                }
            }
        }
        staffOffice = front
    }

    private mutating func restoreStaffPlayoffs() {
        guard var front = staffOffice, front.creditsPlayoffsAsPlayed != true else { return }
        front.creditsPlayoffsAsPlayed = true
        let playoffs = schedule.filter { (19...22).contains($0.week) && $0.winner != nil }
        let earlierSeasons = history.contains { $0.year < year }
        // Prior seasons don't retain every staff lineup. This calendar records changes by year only.
        let appointments = (front.appointments ?? []).filter { $0.year == year }
        for club in front.staffs.indices {
            let results = playoffs.filter { $0.includes(club) }
            for index in front.staffs[club].indices {
                let coach = front.staffs[club][index]
                let changed = appointments.contains { $0.club == club && $0.role == coach.role }
                var record = StaffPlayoffRecord()
                record.earlierResultsUnverified = (earlierSeasons && coach.games > 0) || (changed && !results.isEmpty)
                if !changed {
                    for result in results { record.record(result, for: club) }
                }
                if record.earlierResultsUnverified || record.wins + record.losses > 0 {
                    front.staffs[club][index].playoffRecord = record
                }
            }
        }
        // An old candidate file records no dated exit from a previous job.
        if earlierSeasons || !playoffs.isEmpty {
            for index in front.candidates.indices where front.candidates[index].games > 0 {
                var record = StaffPlayoffRecord()
                record.earlierResultsUnverified = true
                front.candidates[index].playoffRecord = record
            }
        }
        staffOffice = front
    }

    /// Owner decisions use the original mandate and each GM's effective review horizon.
    mutating func reviewOffices() {
        guard var front = staffOffice, let finish = history.last else { return }
        let user = userClub
        var vacancies: [Int] = []
        for row in finish.standings {
            let id = row.id
            let round = schedule.filter { $0.includes(id) && $0.week > 18 }.map(\.week).max() ?? 0
            let review = offices[id].evaluate(wins: row.wins, losses: row.losses, lastPlayoffWeek: round, champion: finish.champion == id)
            offices[id].lastReview = review.assessment
            offices[id].reviewedTargetWins = offices[id].targetWins
            front.pressure[id] = id == user ? offices[id].pressureAfterReview(front.pressure[id], met: review.met)
                : offices[id].rivalPressureAfterReview(front.pressure[id], met: review.met, wins: row.wins, losses: row.losses)
            let firedInSeason = id != user && midseasonInterim(at: id, season: finish.year) != nil
            if firedInSeason {
                vacancies.append(id)
                front.pressure[id] = 0
                offices[id].reason = "Ownership fired the head coach during a \(row.label) season."
            } else if front.pressure[id] >= reviewHorizon(for: id) && !(id == user && isJobSecure) {
                vacancies.append(id)
                front.pressure[id] = 0
                offices[id].reason = "Ownership opened the job after the club finished \(row.label)."
            }
        }
        if user == nil { openings = vacancies }
        if let user, vacancies.contains(user) {
            front.takeOverActingAppointments(at: user, year: year)
            front.jobs.append(dismissalEvent(club: user, record: finish.standings[user].label, season: finish.year))
            changeScoutingOffice(to: nil, previous: user)
            userClub = nil
            let available = vacancies.filter { $0 != user }
            openings = Array(available.prefix(3))
            for id in Standings.ranked(finish.standings).reversed().map(\.id) where openings.count < 3 && id != user && !openings.contains(id) {
                offices[id].reason = "The incumbent's contract ended after the season."
                openings.append(id)
            }
        }
        var changed = Set(vacancies)
        let successful = Standings.ranked(finish.standings).prefix(12).map(\.id)
        let staffBeforeSearches = front.staffs
        var undecided = Set(vacancies)
        for id in vacancies where id != user {
            undecided.remove(id)
            if random.unit() < 0.55 {
                let first = random.integer(0...(successful.count - 1))
                let role: StaffRole = random.unit() < 0.5 ? .offense : .defense
                // A spring replacement hasn't worked for the team whose finish prompted the interview.
                let interview = front.seasonCoordinator(role, clubs: successful, startingAt: first, before: staffBeforeSearches)
                let successor = interview.flatMap { source, assistant in
                    rivalSuccessor(replacing: assistant, at: source, in: front, headUndecided: undecided.contains(source))
                }
                if let (source, assistant) = interview,
                   front.promote(assistant.id, from: source, to: id, year: year, successor: successor) {
                    if source == userClub {
                        front.coverDeparture(of: assistant, from: source, to: id, year: year, plan: clubs[source].plan)
                    }
                    changed.insert(source)
                    continue
                }
            }
            guard let head = front.staffs[id].firstIndex(where: { $0.role == .head }) else { continue }
            let former = front.staffs[id][head]
            let funds = front.budgets[id] - front.staffs[id].reduce(0) { $0 + $1.salary } + former.salary
            guard let candidate = front.candidates.filter({ $0.role == .head && $0.salary <= funds })
                .max(by: { $0.adaptation + $0.teaching < $1.adaptation + $1.teaching }) else { continue }
            front.candidates.removeAll { $0.id == candidate.id }
            front.staffs[id][head] = candidate
            front.candidates.append(former)
            front.record(candidate, at: id, from: nil, year: year)
        }
        // A club that found no affordable head coach keeps its in-season interim and names him to the job (#397).
        for id in vacancies where id != user {
            if let interim = midseasonInterim(at: id, season: finish.year),
               let head = front.staffs[id].first(where: { $0.role == .head }), head.id == interim.person {
                front.record(head, at: id, from: nil, year: year)
            }
        }
        let newHeads = Set(vacancies.filter { id in
            id != user && front.staffs[id].first(where: { $0.role == .head })?.id != staffBeforeSearches[id].first(where: { $0.role == .head })?.id
        })
        changed.formUnion(reviewCoordinators(&front, newHeads: newHeads, year: year))
        changed.formUnion(reviewSupportStaff(&front, newHeads: newHeads, protecting: user, year: year))
        front.replenish(random: &random)
        staffOffice = front
        for id in changed { refreshScheme(id) }
    }
}

extension StaffOffice {
    func seasonCoordinator(_ role: StaffRole, clubs: [Int], startingAt first: Int, before: [[StaffMember]]) -> (Int, StaffMember)? {
        for offset in clubs.indices {
            let club = clubs[(first + offset) % clubs.count]
            guard let coach = before[club].first(where: { $0.role == role }),
                  staffs[club].contains(where: { $0.id == coach.id && $0.role == role }) else { continue }
            return (club, coach)
        }
        return nil
    }
}

extension Career {
    private func dismissalEvent(club: Int, record: String, season: Int) -> String {
        "\(season) · Dismissed by \(clubs[club].name) after finishing \(record)."
    }

    /// Career history already records the last job event in existing saves. Only a dismissal
    /// for the just-completed season belongs on the current hiring board.
    public var vacancyOwnerDecision: String? {
        guard userClub == nil, staffOffice?.retired != true, let event = staffOffice?.jobs.last,
              let finish = history.last,
              let previous = finish.standings.first(where: { dismissalEvent(club: $0.id, record: $0.label, season: finish.year) == event }) else { return nil }
        let owner = offices[previous.id]
        let mandate = JobOpening.condition(for: owner.reviewedTargetWins ?? owner.targetWins)
        return "Dismissed by \(clubs[previous.id].name) after \(previous.label) · \(mandate) · \(humanReviewHorizon(for: previous.id))-season review"
    }
}
