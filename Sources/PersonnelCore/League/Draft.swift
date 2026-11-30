import Foundation

public enum ScoutMethod: String, Codable, CaseIterable {
    case film = "Game film", workout = "Position workout", interview = "Interview"
}

enum ScoutInterviewResponse: String {
    case recognized = "Explained the disguise and identified where his responsibility changed."
    case prompted = "Recalled the assignment, then needed a prompt when the look changed."

    var takeaway: String {
        switch self {
        case .recognized: return "Explained how his assignment changed."
        case .prompted: return "Needed a hint to explain the new assignment."
        }
    }
}

public struct ScoutVisit: Identifiable, Codable, Equatable {
    public var id: String { method.rawValue + "/" + (roleName ?? "") }
    public let method: ScoutMethod
    public let year, week: Int
    public let source, finding: String
    public var weight: Int?
    public var gradeAdjustment: Int?
    public var roleName: String?
    public var filedOn: String?
    public var dateLabel: String {
        if let filedOn { return filedOn }
        return week > 22 ? "After the \(year) season" : "\(year) · \(Career.weekName(week))"
    }
    var filmReading: CollegeAssignment.Reading?
    var observingClub: Int?
    public var runTiming: RunningBackTape?
    public var contactEvidence: [String]?
    public var displayFinding: String {
        // Earlier saves filed measured reps and individual skills as consecutive sentences.
        guard method == .film else { return finding }
        var lines = finding
        if finding.contains(" graded as wins.") || finding.contains(" made.") {
            lines = finding.replacingOccurrences(of: ". ", with: ".\n")
        }
        guard roleName == "Possession receiver" || roleName == "Receiving tight end" else { return lines }
        // Earlier route charts counted a hands cue on every route. Keep their other observations.
        return lines.components(separatedBy: "\n").map { line in
            let oldCue = line.hasPrefix("Catching · ") || line.hasPrefix("Catching held up")
            return oldCue && !line.localizedCaseInsensitiveContains("catchable") ? "Catching · Catchable throws uncharted" : line
        }.joined(separator: "\n")
    }
    public var report: String { ([displayFinding] + (runTiming?.lines ?? []) + (contactEvidence ?? [])).joined(separator: "\n") }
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
    public var boardRole: String?
    var workingClub: Int?
    var otherClubFiles: [Int: ClubScoutingFile]?
    var earlierUnverifiedFile: ClubScoutingFile?
    public var collegeSnaps: Int
    public var collegeNote: String
    public var collegeProduction: String?
    public var collegeAssignments: [CollegeAssignment]?
    public var teamID: Int?
    public var draftSlot: Int?
    public var collegeClassYear: Int?
    public var selectionRationale: String?
    public var selectionProjection: DraftRoleProjection?
    public var openQuestion: String?
    public var publicRank: Int?
    public func evaluationRole(in plan: StaffPlan) -> PlayerRole {
        if let boardRole, let role = PlayerRole.options(at: athlete.position).first(where: { $0.name == boardRole }) { return role }
        return PlayerRole.preferred(at: athlete.position, in: plan)
    }

    public func draftInterest(for club: Int) -> String? {
        if teamID == club { return "Our pick" }
        if pinned { return "Pinned" }
        if let boardRole { return boardRole }
        return visits.isEmpty ? nil : "Scouted"
    }
    public var projectedRound: String {
        guard let rank = publicRank else { return "Unranked" }
        let early = max(1, (rank + 15) / 32)
        let late = min(8, (rank + 47) / 32)
        if early > 7 { return "Priority free agent" }
        return late > 7 ? "Round 7 / free agency" : (early == late ? "Round \(early)" : "Rounds \(early)–\(late)")
    }

    public var region: String {
        CollegeProgram.regions[school] ?? "East"
    }

    public func report(observer: Int, professionalReps: Int = 0) -> (low: Int, high: Int) {
        let grade = scoutingEstimate(observer: observer, professionalReps: professionalReps)
        return (grade.low, grade.high)
    }

    public func scoutingEstimate(observer: Int, role: PlayerRole? = nil, professionalReps: Int = 0) -> ScoutingEstimate {
        if let role, assignment(for: role) != nil {
            return collegeProjection(role, observer: observer, professionalReps: professionalReps)
        }
        let relevant = visits.filter { role == nil || $0.roleName == nil || $0.roleName == role?.name }
        let evidence = relevant.reduce(professionalReps) { total, visit in
            var weight = visit.weight ?? 160
            if visit.method == .film, let file = collegeAssignments?.first(where: { $0.roleName == visit.roleName }) {
                weight = min(weight, Int(16 * sqrt(Double(file.reps))))
            }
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
            switch athlete.position {
            case .qb: return s.power >= 72 ? "Reached the far sideline without stepping into the throw." : "Needed a firm base to reach the far sideline."
            case .k: return s.power >= 72 ? "Had the range for long field goals." : "Longer field goals tested his range."
            case .p: return s.power >= 72 ? "Drove punts deep." : "Distance was a concern on his punts."
            default: return s.speed >= s.power ? "Change of direction stood out more than his strength work." : "Power held up across repeated drills."
            }
        case .interview:
            return (s.awareness >= 71 ? ScoutInterviewResponse.recognized : .prompted).rawValue
        }
    }
}

public struct PickRight: Identifiable, Codable, Equatable {
    public var id: Int { year * 1000 + round * 40 + original }
    public let year, round, original: Int
    public var owner: Int
}

public struct UndraftedRookie: Identifiable {
    public let prospect: Prospect
    public let player: Athlete
    public let club: Int?
    public let reserveList: String?
    public let available: Bool
    public let status: String
    public var id: Int { player.id }
}

public struct DraftTradePartner: Identifiable {
    public let club: GameClub
    public let nextPick: DraftPickQuote?
    public var id: Int { club.id }
    public var nextPickLabel: String {
        nextPick.map { "Round \($0.round) · #\($0.slot)" } ?? "No picks left this draft"
    }
}

public struct DraftOffice: Codable, Equatable {
    public let year: Int
    public var board: [Prospect]
    public var remainingVisits = 3
    public var visitsLabel: String { remainingVisits == 1 ? "1 scouting visit" : "\(remainingVisits) scouting visits" }
    public var order: [PickRight] = []
    public var cursor = 0
    public var selected: [Prospect] = []
    var lastTradedSlot: Int?
    public var boardNote: [Int: String] = [:]
    var activeScoutingClub: Int?
    var filesBelongToClubs: Bool?
    // A draft already in progress in a historical save finishes on its original scale.
    var usesSlotPricing: Bool? = true
    var finalFirstRoundSlots: [Int]?
    var ranksByDraftCapital: Bool?
    var recruitedForExhibition: Int?

    func quote(at index: Int) -> DraftPickQuote {
        let round = order[index].round, slot = index + 1
        let annual = usesSlotPricing == true ? RookieScale.annual(slot: slot) :
            max(750, 6_200 - index * 170 / round - (round - 1) * 450)
        return DraftPickQuote(slot: slot, round: round, annual: annual)
    }

    public func remainingPicks(for club: Int) -> [DraftPickQuote] {
        order.indices.dropFirst(cursor).filter { order[$0].owner == club }.map { quote(at: $0) }
    }

    public var onClock: PickRight? { order.indices.contains(cursor) ? order[cursor] : nil }

    public func pinsTakenAfterTrade(for club: Int) -> [Prospect] {
        guard let first = lastTradedSlot else { return [] }
        return selected.filter { $0.pinned && $0.teamID != club && ($0.draftSlot ?? 0) >= first }
    }

    public func tradedPinNotice(for club: Int) -> String? {
        let count = pinsTakenAfterTrade(for: club).count
        return count > 0 ? "\(count) pinned \(count == 1 ? "player" : "players") taken after trade" : nil
    }

    public func tradePartners(for club: Int, among clubs: [GameClub]) -> [DraftTradePartner] {
        clubs.filter { $0.id != club }.map {
            DraftTradePartner(club: $0, nextPick: remainingPicks(for: $0.id).first)
        }.sorted {
            let a = $0.nextPick?.slot ?? Int.max, b = $1.nextPick?.slot ?? Int.max
            return a == b ? $0.club.name < $1.club.name : a < b
        }
    }

    init(year: Int, random: inout RandomSource) {
        self.year = year
        filesBelongToClubs = true
        board = CollegeClass.generate(year: year, random: &random)
        rankPublicBoard()
    }

    mutating func rankPublicBoard() {
        let grades = board.map { Evaluation.grade($0.athlete, observer: 32) }
        let positions = Dictionary(grouping: board.indices, by: { board[$0].athlete.position })
        let alternatives = positions.mapValues { indices in
            indices.sorted { grades[$0] == grades[$1] ? board[$0].id < board[$1].id : grades[$0] > grades[$1] }
        }
        let scores = board.indices.map { index in
            let position = board[index].athlete.position
            let later = alternatives[position]?.lazy.filter { $0 != index }.dropFirst(position.rosterSize - 1).first
            return DraftCapital.talent(grades[index], at: position)
                + DraftCapital.scarcity(grade: grades[index], alternative: later.map { grades[$0] })
        }
        let ranking = board.indices.sorted { a, b in
            scores[a] == scores[b] ? board[a].id < board[b].id : scores[a] > scores[b]
        }
        for (rank, index) in ranking.enumerated() { board[index].publicRank = rank + 1 }
        ranksByDraftCapital = true
    }

    public var remainingSupply: [Position: DraftSupply] {
        var supply: [Position: DraftSupply] = [:]
        for p in board where p.teamID == nil {
            var group = supply[p.athlete.position] ?? DraftSupply()
            group.total += 1
            if let rank = p.publicRank {
                if rank <= 96 { group.early += 1 }
                else if rank <= 160 { group.middle += 1 }
            }
            supply[p.athlete.position] = group
        }
        return supply
    }
}

public struct DraftSupply {
    public var total = 0, early = 0, middle = 0
    public var summary: String { "\(total) available · \(early) in public top 96 · \(middle) ranked 97–160" }

    /// A club with early picks can wait for a rookie. The strength signal is
    /// relative to normal demand at this position and uses only the public board.
    func veteranBidFactor(at position: Position, earlyPicks: Int) -> Double {
        guard earlyPicks > 0, position != .p, position != .k else { return 1 }
        let usual = Double(position.rosterSize) * 96 / 53
        let pressure = (usual - Double(early)) / usual
        return 1 + max(-0.09, min(0.09, pressure * 0.10)) * min(1, Double(earlyPicks) / 2)
    }
}

public enum DraftError: String, LocalizedError {
    case unavailable = "This prospect is unavailable."
    case noTime = "The staff has used this period's scouting time."
    case duplicate = "This report is already on file."
    case noFilm = "The college file has no examples of that assignment."
    case wrongPick = "Another club holds the current pick."
    public var errorDescription: String? { rawValue }
}

public struct DraftPickQuote: Equatable {
    public let slot, round, annual: Int
    public var years: Int { RookieScale.years }
    public var guaranteed: Int { annual * max(1, years - round / 2) }
    public var terms: String {
        func salary(_ amount: Int) -> String {
            String(format: amount.isMultiple(of: 10) ? "$%.2fM" : "$%.3fM", Double(amount) / 1_000)
        }
        return "\(years) years · \(salary(annual))/yr · \(salary(guaranteed)) guaranteed"
    }
}

enum RookieScale {
    static let years = 4
    static let undraftedYears = 3
    static func undraftedOffer(for value: Valuation) -> Deal? {
        let readiness = max(0, min(1, (value.projectedGrade - 45) / 38))
        let opportunity = max(0, min(1, (value.expectedRole - 0.25) / 0.75))
        // Teams compete for a first rookie contract with guarantees and the chance to make the roster.
        let guarantee = Int((50 * readiness * opportunity).rounded()) * 5
        return try? Deal(annual: annual(slot: 224), years: undraftedYears, guaranteed: guarantee, shape: .even)
    }

    // Fixed-cap league amounts, in thousands. Interpolate by overall pick across round boundaries.
    private static let anchors = [(1, 6_200), (8, 4_400), (32, 2_000), (64, 1_050),
                                  (96, 850), (128, 800), (224, 750)]
    static func annual(slot: Int) -> Int {
        for (start, end) in zip(anchors, anchors.dropFirst()) where slot <= end.0 {
            let fraction = Double(max(0, slot - start.0)) / Double(end.0 - start.0)
            let amount = Double(start.1) + fraction * Double(end.1 - start.1)
            return Int((amount / 10).rounded()) * 10
        }
        return 750
    }
}

public extension Career {
    internal mutating func restorePublicDraftBoard() {
        guard draft?.ranksByDraftCapital != true, draft?.cursor == 0, draft?.selected.isEmpty == true,
              market?.phase != .draft, market?.phase != .camp else { return }
        draft?.rankPublicBoard()
    }

    func collegeFile(for id: Int) -> Prospect? {
        let pick = draftArchive?[id] ?? (market?.phase == .camp ? draft?.board : draft?.selected)?.first { $0.id == id }
        guard let pick else { return nil }
        let year = pick.collegeClassYear ?? pick.selectionProjection?.year ?? draft?.year ?? personnelYear
        let original = pick.workingClub == nil ? previousScoutingClub(for: year) : nil
        return pick.collegeCopy(for: userClub, previous: original)
    }

    func collegeEntry(for prospect: Prospect) -> String {
        if let slot = prospect.draftSlot, let owner = prospect.teamID, clubs.indices.contains(owner) {
            return "Pick #\(slot) · \(clubs[owner].name) · \(prospect.school)"
        }
        return "Undrafted · \(prospect.school)"
    }

    var undraftedRookies: [UndraftedRookie] {
        guard market?.phase == .camp, let board = draft else { return [] }
        let people = currentPersonnel()
        let free = Set((market?.freeAgents ?? []).map(\.id))
        return board.board.filter { $0.teamID == nil }.map { p in
            let file = playerAffiliation(p.id)
            let name = file.club.map { clubs[$0].name }
            let status = free.contains(p.id) ? "Free agent" : [name, file.status].compactMap { $0 }.joined(separator: " · ")
            return UndraftedRookie(prospect: p, player: people[p.id]?.player ?? p.athlete, club: file.club,
                                   reserveList: file.status, available: free.contains(p.id),
                                   status: status.isEmpty ? "Outside the active league" : status)
        }.sorted {
            if $0.prospect.pinned != $1.prospect.pinned { return $0.prospect.pinned }
            if $0.prospect.visits.count != $1.prospect.visits.count { return $0.prospect.visits.count > $1.prospect.visits.count }
            return ($0.prospect.publicRank ?? $0.id) < ($1.prospect.publicRank ?? $1.id)
        }
    }

    mutating func setBoardRole(_ roleName: String?, for id: Int) throws {
        guard market?.phase != .camp, let club = userClub, let index = draft?.board.firstIndex(where: { $0.id == id && $0.teamID == nil }),
              let position = draft?.board[index].athlete.position else { throw DraftError.unavailable }
        if let roleName, !PlayerRole.options(at: position).contains(where: { $0.name == roleName }) { throw DraftError.unavailable }
        draft?.board[index].workingClub = club
        draft?.board[index].boardRole = roleName
    }

    mutating func scout(_ id: Int, method: ScoutMethod, roleName: String? = nil) throws {
        guard market?.phase != .camp, let club = userClub, var board = draft, let i = board.board.firstIndex(where: { $0.id == id && $0.teamID == nil }) else {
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
            } else { focus = prospect.evaluationRole(in: clubs[club].plan) }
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
        var filmReading: CollegeAssignment.Reading?
        var runTiming: RunningBackTape?
        var contactEvidence: [String]?
        if let focus, let file = prospect.assignment(for: focus) {
            guard file.reps > 0 else { throw DraftError.noFilm }
            let read = file.reading(role: focus, staff: weight, observer: club, playerID: id)
            filmReading = read
            signal = read.center
            finding = file.finding(role: focus, position: p.position)
            contactEvidence = file.linebackerRuns?.evidence
            if p.position == .rb {
                runTiming = RunningBackTape(prospect: prospect, assignment: file,
                                            zone: focus.name == PlayerRole.options(at: .rb)[0].name)
            }
        } else if let focus {
            guard !focus.chartsRunFits else { throw DraftError.noFilm }
            let observed = Evaluation.grade(p, observer: club, evidence: weight, scoutQuality: scout?.evaluation ?? 65)
            signal = focus.execution(on: p) + Double(observed - p.grade)
            finding = focus.filmFinding(observed: signal)
        } else {
            if method == .interview { signal = p.skills.awareness }
            else if p.position == .k || p.position == .p { signal = p.skills.power }
            else { signal = max(p.skills.power, p.skills.speed) }
            finding = prospect.observation(from: method)
        }
        let reference = filmReading == nil ? p.grade : Evaluation.grade(p, observer: club)
        let adjustment = min(5, max(-5, (Int(signal) - reference) / 4))
        let visit = ScoutVisit(method: method, year: year, week: week, source: scout?.name ?? clubs[club].name,
                               finding: finding, weight: weight, gradeAdjustment: adjustment, roleName: focus?.name,
                               filedOn: "\(personnelYear) · \(calendarPeriod)",
                               filmReading: filmReading, observingClub: club, runTiming: runTiming, contactEvidence: contactEvidence)
        board.board[i].workingClub = club
        board.board[i].visits.append(visit)
        board.remainingVisits -= 1
        draft = board
    }

    mutating func pinProspect(_ id: Int) {
        guard market?.phase != .camp, let club = userClub, let i = draft?.board.firstIndex(where: { $0.id == id && $0.teamID == nil }) else { return }
        draft?.board[i].workingClub = club
        draft?.board[i].pinned.toggle()
    }

    internal var upcomingDraftPriority: [Int] {
        let standings = Standings.table(schedule)
        let rounds = clubs.map { club in schedule.filter { $0.week > 18 && $0.includes(club.id) }.map(\.week).max() ?? 0 }
        let champion = history.last?.champion
        return clubs.indices.sorted { a,b in
            if rounds[a] != rounds[b] { return rounds[a] < rounds[b] }
            if a == champion { return false }
            if b == champion { return true }
            if standings[a].recordPoints != standings[b].recordPoints { return standings[a].recordPoints < standings[b].recordPoints }
            if standings[a].differential != standings[b].differential { return standings[a].differential < standings[b].differential }
            return a < b
        }
    }

    // Once the championship is complete every original pick has a fixed place.
    // Keep the draft clock closed until the GM chooses to begin the draft.
    internal mutating func recordFinalDraftSlots() {
        guard history.last?.year == year, let office = draft, office.year == year + 1,
              office.finalFirstRoundSlots == nil, office.order.isEmpty else { return }
        var slots = Array(repeating: 0, count: clubs.count)
        for (index, club) in upcomingDraftPriority.enumerated() {
            slots[club] = index + 1
        }
        draft?.finalFirstRoundSlots = slots
    }

    mutating func beginDraft() throws {
        guard let ledger = market, ledger.phase == .freeAgency, var office = draft else { throw DealError.wrongPhase }
        if ledger.round <= 1 || !ledger.offers.isEmpty { try resolveMarketRound() }
        let sequence = upcomingDraftPriority
        let rights = pickRights ?? []
        office.usesSlotPricing = true
        office.order = (1...7).flatMap { round in sequence.map { original in
            rights.first { $0.year == office.year && $0.round == round && $0.original == original }
                ?? PickRight(year: office.year, round: round, original: original, owner: original)
        } }
        draft = office
        if let ledger = market {
            market?.unsignedSpringMarket = UnsignedSpringMarket(year: year + 1, round: ledger.round,
                                                                players: Set(ledger.freeAgents.map(\.id)))
        }
        market?.phase = .draft
        recoverMedicalTime(weeks: MedicalCalendar.toDraft, ending: "Spring \(year + 1) · before the draft")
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
            let prospect = office.board[i]
            let role = prospect.evaluationRole(in: clubs[club].plan)
            let grade = prospect.scoutingEstimate(observer: club, role: role)
            draft?.board[i].selectionProjection = DraftRoleProjection(year: office.year, low: grade.low, high: grade.high, role: role.name)
            let read = prospect.scoutingBrief(for: role, observer: club)
            draft?.board[i].selectionProjection?.takeaway = read.takeaway
            draft?.board[i].selectionProjection?.takeawaySource = read.source
            if prospect.athlete.position == .qb {
                let room = passingEnvironment(for: club)
                if let read = room.projection(for: prospect) {
                    let notes = room.notes.prefix(2).joined(separator: " ")
                    let decisions = String(format: "%.1f second-read throws · %.1f late pressures", read.secondTargetRate, read.latePressureRate)
                    draft?.board[i].selectionProjection?.passingOutlook = "Draft-night passing outlook · \(read.readings[1]) net yards per passing play"
                        + "\nPer 100 dropbacks · \(read.readings[3]) sacks · \(decisions)"
                        + "\n\(room.callCount) practice calls · \(notes)"
                }
            }
        }
        try recordPick(id)
        draft?.lastTradedSlot = nil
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
        let terms = board.quote(at: board.cursor - 1)
        market?.contracts[id] = try Deal(annual: terms.annual, years: terms.years, guaranteed: terms.guaranteed, shape: .even)
        market?.appendNews("Pick \(board.cursor): \(clubs[pick.owner].name) selected \(selection.athlete.name), \(selection.athlete.position.rawValue).",
                           clubs: [pick.owner], players: [selection.id])
    }

    mutating func advanceDraft() throws {
        guard market?.phase == .draft else { throw DealError.wrongPhase }
        while let board = draft, board.cursor < board.order.count {
            let owner = board.order[board.cursor].owner
            if owner == userClub { return }
            let club = clubs[owner]
            let evaluator = staffMember(.scouting, club: owner)
            let quality = evaluator?.evaluation ?? 65
            let depth = Dictionary(grouping: club.includingInjuredReserve(market?.reserves).players, by: \.position)
            let veteran = affordableDraftAlternatives(for: club, quality: quality)
            let nextSlot = board.order.indices.dropFirst(board.cursor + 1).first { board.order[$0].owner == owner }
            let later = board.board.filter { $0.teamID == nil && ($0.publicRank ?? 0) >= (nextSlot.map { $0 + 1 } ?? 225) }
            var laterGrades: [Position: [(id: Int, grade: Int)]] = [:]
            for peer in later {
                let grade = Evaluation.grade(peer.athlete, observer: owner, scoutQuality: quality)
                laterGrades[peer.athlete.position, default: []].append((id: peer.id, grade: grade))
            }
            for position in Position.allCases {
                laterGrades[position]?.sort { a, b in a.grade == b.grade ? a.id < b.id : a.grade > b.grade }
            }
            let floor = Dictionary(uniqueKeysWithValues: Position.allCases.map { position in
                let seats = position.startingJobs(in: club.plan)
                let grades = (depth[position] ?? []).map {
                    let control = (market?.contracts[$0.id]?.years ?? 0) + (market?.extensions[$0.id]?.years ?? 0)
                    let grade = Evaluation.grade($0, observer: owner, scoutQuality: quality)
                    return DraftCapital.incumbent(grade: grade, age: $0.age, control: control, at: position)
                }.sorted(by: >)
                return (position, grades.count < seats ? 43 : grades[seats - 1])
            })
            let pool = board.board.filter { $0.teamID == nil }
            let schemeRoles = Dictionary(uniqueKeysWithValues: Position.allCases.map { ($0, PlayerRole.preferred(at: $0, in: club.plan)) })
            var best: (id: Int, score: Double)?
            for p in pool {
                let pos = p.athlete.position
                let role = schemeRoles[pos]!
                let estimated: Int
                if p.otherClubFiles?[owner]?.visits.isEmpty == false {
                    let own = p.collegeCopy(for: owner, previous: userClub)
                    estimated = own.scoutingEstimate(observer: owner, role: role).midpoint
                } else if let file = p.assignment(for: role) {
                    let prior = p.initialRoleReading(role, observer: owner)
                    let staff = (evaluator?.evaluation ?? 65) * 2 + (evaluator?.specialty == pos ? 90 : 0)
                        + (evaluator?.scoutingRegion == p.region ? 45 : 0)
                    let read = file.reps > 0 ? file.reading(role: role, staff: staff, observer: owner, playerID: p.id).combined(with: prior) : prior
                    estimated = max(25, min(99, Int(read.center.rounded())))
                } else {
                    estimated = role.estimate(p.athlete, baseline: Evaluation.grade(p.athlete, observer: owner))
                }
                let later = laterGrades[pos]?.first { $0.id != p.id }?.grade
                let roleValue = DraftCapital.competition(grade: estimated, at: pos, seats: pos.startingJobs(in: club.plan),
                                                        incumbent: floor[pos] ?? 43, veteran: veteran[pos], later: later)
                let score = DraftCapital.talent(estimated, at: pos) + roleValue
                    + DraftCapital.scarcity(grade: estimated, alternative: later) + random.unit() * 4
                if score > (best?.score ?? -.infinity) { best = (p.id, score) }
            }
            guard let best else { throw DraftError.unavailable }
            try recordPick(best.id)
        }
        guard let board = draft else { throw DraftError.unavailable }
        market?.freeAgents.append(contentsOf: board.board.filter { $0.teamID == nil }.map(\.athlete))
        market?.phase = .camp
        recoverMedicalTime(weeks: MedicalCalendar.toCamp, ending: "Summer \(year + 1) · before camp")
    }
}
