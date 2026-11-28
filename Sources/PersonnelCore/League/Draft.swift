import Foundation

public enum ScoutMethod: String, Codable, CaseIterable {
    case film = "Game film", workout = "Position workout", interview = "Interview"
}

public struct ScoutVisit: Identifiable, Codable, Equatable {
    public var id: String { method.rawValue + "/" + (roleName ?? "") }
    public let method: ScoutMethod
    public let year, week: Int
    public let source, finding: String
    public var weight: Int?
    public var gradeAdjustment: Int?
    public var roleName: String?
}

public struct ScoutingEstimate: Equatable {
    public let midpoint, uncertainty: Int
    public var low: Int { max(25, midpoint - uncertainty) }
    public var high: Int { min(99, midpoint + uncertainty) }
    public var confidence: String {
        if uncertainty <= 6 { return "Well supported" }
        return uncertainty <= 9 ? "Developing" : "Limited evidence"
    }
}

public struct Prospect: Identifiable, Codable, Equatable {
    public var id: Int { athlete.id }
    public var athlete: Athlete
    public var school: String
    public var visits: [ScoutVisit] = []
    public var pinned = false
    public var collegeSnaps: Int
    public var collegeNote: String
    public var collegeProduction: String?
    public var teamID: Int?
    public var draftSlot: Int?
    public var selectionRationale: String?
    public var openQuestion: String?
    public var publicRank: Int?
    public var projectedRound: String {
        guard let rank = publicRank else { return "Unranked" }
        let early = max(1, (rank + 15) / 32)
        let late = min(8, (rank + 47) / 32)
        if early > 7 { return "Priority free agent" }
        return late > 7 ? "Round 7 / free agency" : (early == late ? "Round \(early)" : "Rounds \(early)–\(late)")
    }

    public var region: String {
        switch school {
        case "Great Lakes State", "Cedar Valley", "North Plains": return "North"
        case "Eastern Mesa", "Western Basin", "Redwood Tech": return "West"
        case "Gulf Coast A&M", "Pine Ridge State", "Highland College": return "South"
        default: return "East"
        }
    }

    public func report(observer: Int, professionalReps: Int = 0) -> (low: Int, high: Int) {
        let grade = scoutingEstimate(observer: observer, professionalReps: professionalReps)
        return (grade.low, grade.high)
    }

    public func scoutingEstimate(observer: Int, role: PlayerRole? = nil, professionalReps: Int = 0) -> ScoutingEstimate {
        let relevant = visits.filter { role == nil || $0.roleName == nil || $0.roleName == role?.name }
        let evidence = relevant.reduce(professionalReps) { total, visit in
            let weight = visit.weight ?? 160
            if role != nil && visit.roleName == nil { return total + weight / 2 }
            if role == nil && visit.roleName != nil { return total + weight * 3 / 4 }
            return total + weight
        }
        let adjustments = relevant.compactMap(\.gradeAdjustment)
        let reading = adjustments.reduce(0,+) / max(1, adjustments.count)
        let baseline = Evaluation.grade(athlete, observer: observer, evidence: evidence)
        let projection = role?.estimate(athlete, baseline: baseline) ?? baseline
        let midpoint = min(99, max(25, projection + reading))
        let disagreement = (adjustments.max() ?? 0) - (adjustments.min() ?? 0)
        let uncertainty = max(2, 12 - evidence / 60) + disagreement / 3
        return ScoutingEstimate(midpoint: midpoint, uncertainty: uncertainty)
    }

    public func observation(from method: ScoutMethod) -> String {
        let s = athlete.skills
        switch method {
        case .film:
            switch athlete.position {
            case .qb:
                let look = athlete.style.vertical > 0.55 ? "Held for the vertical break" : "Took the early window"
                return look + (s.awareness >= 73 ? " and usually identified the free rusher." : ". Late pressure reads appeared on the tape.")
            case .wr,.te:
                return s.technique >= 72 ? "Beat press with his release and showed a second way to win." : "Cleaner releases came when aligned off the line."
            case .rb: return athlete.style.patience > 0.5 ? "Waited for the cutback. Penetration disrupted his timing." : "Hit the first available crease with conviction."
            case .cb,.s,.lb: return s.awareness >= 70 ? "Passed routes between zones and closed on the late read." : "Looked most comfortable tracking one assignment."
            default: return s.technique >= 70 ? "Repeated his hand placement against strong opponents." : "Technique varied when the initial plan broke down."
            }
        case .workout:
            if athlete.position == .qb {
                return s.power >= 72 ? "Reached the far boundary without stepping into the throw." : "Needed a firm base to reach the far boundary."
            }
            return s.speed >= s.power ? "Change of direction stood out more than his strength work." : "Power held up across repeated drills."
        case .interview:
            return s.awareness >= 71 ? "Explained the disguise and identified where his responsibility changed." :
                "Recalled the assignment, then needed a prompt when the look changed."
        }
    }
}

public struct PickRight: Identifiable, Codable, Equatable {
    public var id: Int { year * 1000 + round * 40 + original }
    public let year, round, original: Int
    public var owner: Int
}

public struct DraftOffice: Codable, Equatable {
    public let year: Int
    public var board: [Prospect]
    public var remainingVisits = 3
    public var order: [PickRight] = []
    public var cursor = 0
    public var selected: [Prospect] = []
    public var boardNote: [Int: String] = [:]

    init(year: Int, random: inout RandomSource) {
        self.year = year
        board = []
        let schools = ["Great Lakes State","Eastern Mesa","Redwood Tech","Cedar Valley","Gulf Coast A&M","North Plains",
                       "Kingsport","St. Arden","Western Basin","Pine Ridge State","Port Union","Highland College"]
        let weighted = Position.allCases.flatMap { Array(repeating: $0, count: $0.rosterSize) }
        for index in 0..<272 {
            let position = weighted[index % weighted.count]
            let level = 43 + random.unit() * 19 + random.unit() * 27
            let age = random.integer(20...24)
            let player = RosterFactory.athlete(id: 1_000_000 + year * 1000 + index, position: position,
                                               age: age, level: level, random: &random)
            let snaps = random.integer(160...950)
            let school = schools[random.integer(0...(schools.count - 1))]
            let note: String
            switch position {
            case .qb: note = random.unit() < 0.5 ? "College staff leaned on play action." : "Worked mostly from spread sets."
            case .wr,.te: note = random.unit() < 0.5 ? "Often drew safety help over the top." : "Saw most targets on early downs."
            case .cb,.s,.lb: note = random.unit() < 0.5 ? "Mostly zone assignments on tape." : "Frequent isolated coverage assignments."
            default: note = random.unit() < 0.5 ? "Played in a deep position rotation." : "Took most of the competitive snaps."
            }
            let production: String
            switch position {
            case .qb:
                let attempts = Int(Double(snaps) * (0.39 + random.unit() * 0.20))
                let rate = min(0.79, max(0.45, 0.60 + (player.skills.technique - 65) / 210 + (random.unit() - 0.5) * 0.18))
                let yards = Int(Double(attempts) * rate * (9 + player.style.vertical * 5))
                production = "\(Int(Double(attempts) * rate))/\(attempts) · \(yards) passing yards"
            case .rb:
                let carries = max(28, snaps / random.integer(3...5))
                production = "\(carries) carries · \(Int(Double(carries) * (3.2 + random.unit() * 2.6))) rushing yards"
            case .wr,.te:
                let targets = snaps / random.integer(6...11)
                let catches = Int(Double(targets) * (0.46 + random.unit() * 0.32))
                production = "\(catches) catches on \(targets) targets · \(catches * random.integer(9...16)) yards"
            case .ot,.og,.c:
                let blocks = snaps / 2
                production = "\(blocks) pass-blocking snaps · \(Int(Double(blocks) * (0.03 + random.unit() * 0.07))) pressures allowed"
            case .edge,.dt:
                let rushes = snaps / 2
                production = "\(rushes) rushes · \(Int(Double(rushes) * (0.07 + random.unit() * 0.10))) pressures"
            case .lb,.s,.cb: production = "\(snaps / random.integer(7...15)) tackles · \(random.integer(0...4)) interceptions"
            case .k:
                let tries = random.integer(10...28)
                production = "\(tries - random.integer(1...6)) of \(tries) field goals"
            case .p: production = "\(random.integer(32...65)) punts · \(random.integer(37...47)) net yards per punt"
            }
            board.append(Prospect(athlete: player, school: school, collegeSnaps: snaps, collegeNote: note, collegeProduction: production))
        }
        rankPublicBoard()
    }

    mutating func rankPublicBoard() {
        let scores = board.map { p in
            Double(Evaluation.grade(p.athlete, observer: 32)) + log(Double(p.athlete.position.starterSalary) / 5_000) * 3
        }
        let ranking = board.indices.sorted { a, b in
            scores[a] == scores[b] ? board[a].id < board[b].id : scores[a] > scores[b]
        }
        for (rank, index) in ranking.enumerated() { board[index].publicRank = rank + 1 }
    }
}

public enum DraftError: String, LocalizedError {
    case unavailable = "This prospect is unavailable."
    case noTime = "The staff has used this period's scouting time."
    case duplicate = "This report is already on file."
    case wrongPick = "Another club holds the current pick."
    public var errorDescription: String? { rawValue }
}

enum RookieScale {
    static func annual(slot: Int, round: Int) -> Int {
        max(750, 6_200 - (slot - 1) * 170 / round - (round - 1) * 450)
    }
}

public extension Career {
    mutating func scout(_ id: Int, method: ScoutMethod, roleName: String? = nil) throws {
        guard let club = userClub, var board = draft, let i = board.board.firstIndex(where: { $0.id == id && $0.teamID == nil }) else {
            throw DraftError.unavailable
        }
        guard board.remainingVisits > 0 else { throw DraftError.noTime }
        let prospect = board.board[i]
        let p = prospect.athlete
        let focus: PlayerRole?
        if method == .film {
            if let roleName {
                guard let named = PlayerRole.options(at: p.position).first(where: { $0.name == roleName }) else {
                    throw DraftError.unavailable
                }
                focus = named
            } else { focus = PlayerRole.preferred(at: p.position, in: clubs[club].plan) }
        } else {
            guard roleName == nil else { throw DraftError.unavailable }
            focus = nil
        }
        guard !prospect.visits.contains(where: { $0.method == method && $0.roleName == focus?.name }) else { throw DraftError.duplicate }
        let role: StaffRole = method == .film ? .scouting : (method == .workout ? .development : .head)
        let scout = staffMember(role, club: club)
        let specialist = scout?.specialty == board.board[i].athlete.position
        let localFile = scout?.scoutingRegion == board.board[i].region
        let weight = (scout?.evaluation ?? 65) * 2 + (specialist ? 90 : 0) + (localFile ? 45 : 0)
        let signal: Double
        let finding: String
        if let focus {
            let observed = Evaluation.grade(p, observer: club, evidence: weight, scoutQuality: scout?.evaluation ?? 65)
            signal = focus.execution(on: p) + Double(observed - p.grade)
            finding = focus.filmFinding(observed: signal)
        } else {
            signal = method == .interview ? p.skills.awareness : max(p.skills.power, p.skills.speed)
            finding = prospect.observation(from: method)
        }
        let adjustment = min(5, max(-5, (Int(signal) - p.grade) / 4))
        let visit = ScoutVisit(method: method, year: year, week: week, source: scout?.name ?? clubs[club].name,
                               finding: finding, weight: weight, gradeAdjustment: adjustment, roleName: focus?.name)
        board.board[i].visits.append(visit)
        board.remainingVisits -= 1
        draft = board
    }

    mutating func pinProspect(_ id: Int) {
        guard let i = draft?.board.firstIndex(where: { $0.id == id }) else { return }
        draft?.board[i].pinned.toggle()
    }

    mutating func beginDraft() throws {
        guard market?.phase == .freeAgency, var office = draft else { throw DealError.wrongPhase }
        if market?.offers.isEmpty == false { try resolveMarketRound() }
        let standings = Standings.table(schedule)
        let rounds = clubs.map { club in schedule.filter { $0.week > 18 && $0.includes(club.id) }.map(\.week).max() ?? 0 }
        let champion = history.last?.champion
        let sequence = clubs.indices.sorted { a,b in
            if rounds[a] != rounds[b] { return rounds[a] < rounds[b] }
            if a == champion { return false }
            if b == champion { return true }
            if standings[a].recordPoints != standings[b].recordPoints { return standings[a].recordPoints < standings[b].recordPoints }
            if standings[a].differential != standings[b].differential { return standings[a].differential < standings[b].differential }
            return a < b
        }
        let rights = pickRights ?? []
        office.order = (1...7).flatMap { round in sequence.map { original in
            rights.first { $0.year == office.year && $0.round == round && $0.original == original }
                ?? PickRight(year: office.year, round: round, original: original, owner: original)
        } }
        draft = office
        market?.phase = .draft
        try advanceDraft()
    }

    mutating func chooseProspect(_ id: Int, rationale: String? = nil, openQuestion: String? = nil) throws {
        guard let club = userClub, let office = draft, office.cursor < office.order.count,
              office.order[office.cursor].owner == club else { throw DraftError.wrongPick }
        if let i = office.board.firstIndex(where: { $0.id == id && $0.teamID == nil }) {
            func note(_ input: String?) -> String? {
                let trimmed = (input ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                return trimmed.isEmpty ? nil : String(trimmed.prefix(280))
            }
            draft?.board[i].selectionRationale = note(rationale)
            draft?.board[i].openQuestion = note(openQuestion)
        }
        try recordPick(id)
        try advanceDraft()
    }

    private mutating func recordPick(_ id: Int) throws {
        guard var board = draft, let i = board.board.firstIndex(where: { $0.id == id && $0.teamID == nil }),
              board.cursor < board.order.count, market?.phase == .draft else { throw DraftError.unavailable }
        let pick = board.order[board.cursor]
        board.board[i].teamID = pick.owner
        board.board[i].draftSlot = board.cursor + 1
        let selection = board.board[i]
        board.selected.append(selection)
        board.cursor += 1
        draft = board
        clubs[pick.owner].players.append(selection.athlete)
        // The club holds the rookie's rights through camp and must clear the cap at cutdown.
        let salary = RookieScale.annual(slot: board.cursor, round: pick.round)
        market?.contracts[id] = try Deal(annual: salary, years: 4, guaranteed: salary * max(1, 4 - pick.round / 2), shape: .even)
        market?.appendNews("Pick \(board.cursor): \(clubs[pick.owner].name) selected \(selection.athlete.name), \(selection.athlete.position.rawValue).")
    }

    mutating func advanceDraft() throws {
        guard market?.phase == .draft else { throw DealError.wrongPhase }
        while let board = draft, board.cursor < board.order.count {
            let owner = board.order[board.cursor].owner
            if owner == userClub { return }
            let club = clubs[owner]
            let depth = Dictionary(grouping: club.players, by: \.position)
            let floor = Dictionary(uniqueKeysWithValues: Position.allCases.map { position in
                let starters = (depth[position] ?? []).sorted { $0.grade > $1.grade }.prefix(position.startingJobs)
                return (position, starters.count < position.startingJobs ? 43 : (starters.last?.grade ?? 43))
            })
            let pool = board.board.filter { $0.teamID == nil }
            let schemeRoles = Dictionary(uniqueKeysWithValues: Position.allCases.map { ($0, PlayerRole.preferred(at: $0, in: club.plan)) })
            var best: (id: Int, score: Double)?
            for p in pool {
                let pos = p.athlete.position
                let baseline = Evaluation.grade(p.athlete, observer: owner)
                let estimated = schemeRoles[pos]!.estimate(p.athlete, baseline: baseline)
                let need = max(-2, min(8, (72 - (floor[pos] ?? 60)) / 2))
                let positionalValue = log(Double(pos.starterSalary) / 5_000) * 3
                let score = Double(estimated + need) + positionalValue + random.unit() * 4
                if score > (best?.score ?? -.infinity) { best = (p.id, score) }
            }
            guard let best else { throw DraftError.unavailable }
            try recordPick(best.id)
        }
        guard let board = draft else { throw DraftError.unavailable }
        market?.freeAgents.append(contentsOf: board.board.filter { $0.teamID == nil }.map(\.athlete))
        market?.phase = .camp
    }
}
