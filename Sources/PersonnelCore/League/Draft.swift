import Foundation

public enum ScoutMethod: String, Codable, CaseIterable {
    case film = "Game film", workout = "Position workout", interview = "Interview"
}

enum ScoutInterviewResponse: String {
    case recognized = "Explained the disguise and identified where his responsibility changed."
    case prompted = "Recalled the assignment, then needed a prompt when the look changed."
    case unresolved = "His answer left the adjustment unclear."

    var takeaway: String {
        switch self {
        case .recognized: return "Explained how his assignment changed."
        case .prompted: return "Needed a hint to explain the new assignment."
        case .unresolved: return rawValue
        }
    }
}

public struct ScoutVisit: Identifiable, Codable, Equatable {
    public var id: String { method.rawValue + "/" + (roleName ?? "") }
    public let method: ScoutMethod
    public let year, week: Int
    public let source: String
    public internal(set) var finding: String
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

public extension Career {
    /// The displayed scouting range for this GM's draft file.
    func prospectEstimate(for prospect: Prospect, observer: Int, role: PlayerRole? = nil, professionalReps: Int = 0) -> ScoutingEstimate {
        let ownsVisibleFile = (prospect.workingClub ?? observer) == observer && prospect.visits.allSatisfy {
            $0.observingClub == nil || $0.observingClub == observer
        }
        let file = ownsVisibleFile && prospect.otherClubFiles?[observer] == nil
            ? prospect : prospect.collegeCopy(for: observer, previous: nil)
        let quality = clubs.indices.contains(observer) ? proScoutQuality(for: file.athlete.position, club: observer) : 65
        let estimate = file.scoutingEstimate(observer: observer, role: role,
                                             professionalReps: professionalReps, scoutQuality: quality)
        let scale = scoutingRangeScale(for: observer)
        guard scale != 1 else { return estimate }
        let uncertainty = max(1, Int((Double(estimate.uncertainty) * scale).rounded()))
        return ScoutingEstimate(midpoint: estimate.midpoint, uncertainty: uncertainty)
    }

    func marketLine(for prospect: Prospect, observer: Int) -> MarketLine {
        prospect.marketLine(estimate: prospectEstimate(for: prospect, observer: observer))
    }
}

/// One counted figure from a prospect's college season (#491).
public struct CollegeStat: Codable, Equatable, Sendable {
    public let label: String
    public let value: Int
    init(_ label: String, _ value: Int) {
        self.label = label
        self.value = value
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
    var filedSkillRatings: [Int: [ScoutedRating]]?
    var earlierUnverifiedFile: ClubScoutingFile?
    public var collegeSnaps: Int
    public var collegeNote: String
    public var collegeProduction: String?
    public var collegeAssignments: [CollegeAssignment]?
    /// The season's counted figures (#491). Classes saved before this keep only the production sentence.
    public var collegeStats: [CollegeStat]?
    public var teamID: Int?
    public var draftSlot: Int?
    public var collegeClassYear: Int?
    public var selectionRationale: String?
    public var selectionProjection: DraftRoleProjection?
    /// The price a club paid to move onto the clock for this player, written when the trade settles.
    public var draftTradeNote: String?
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
        scoutingEstimate(observer: observer, role: role, professionalReps: professionalReps, scoutQuality: 65)
    }

    func scoutingEstimate(observer: Int, role: PlayerRole?, professionalReps: Int = 0, scoutQuality: Int) -> ScoutingEstimate {
        if let role, assignment(for: role) != nil || role.chartsBackfieldProtection {
            return collegeProjection(role, observer: observer, professionalReps: professionalReps, scoutQuality: scoutQuality)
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
        let priorQuality = relevant.contains { $0.method == .film } ? 65 : scoutQuality
        let baseline = Evaluation.grade(athlete, observer: observer, evidence: evidence, scoutQuality: priorQuality)
        // A role projection moves from the overall read only by the skills this club has measured.
        let projection = role.map { role in
            let read = roleRead(role, base: Double(baseline), measurements: individualRatings(observer: observer, using: relevant))
            return max(25, min(99, Int(read.center.rounded())))
        } ?? baseline
        let midpoint = min(99, max(25, projection + reading))
        let disagreement = (adjustments.max() ?? 0) - (adjustments.min() ?? 0)
        let sharpness = Evaluation.observationMargin(evidence: evidence, scoutQuality: priorQuality)
            / Evaluation.observationMargin(evidence: evidence, scoutQuality: 65)
        let uncertainty = max(2, Int((Double(12 - evidence / 60) * sharpness).rounded())) + disagreement / 3
        return ScoutingEstimate(midpoint: midpoint, uncertainty: uncertainty)
    }

    public func observation(from method: ScoutMethod) -> String {
        if let visit = visits.last(where: { $0.method == method }) { return visit.displayFinding }
        switch method {
        case .film: return "No film study yet."
        case .workout: return "No workout filed."
        case .interview: return "No interview filed."
        }
    }
}

public struct PickRight: Identifiable, Codable, Equatable {
    public var id: Int {
        // Compensatory picks number from 400 within the year, clear of the regular picks (at most 311).
        if let compensatory { return year * 1000 + 400 + round * 40 + compensatory }
        return year * 1000 + round * 40 + original
    }
    public let year, round, original: Int
    public var owner: Int
    /// A compensatory pick's place at the end of its round, from 1 (#275). Regular picks and older saves have none.
    public var compensatory: Int? = nil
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
    // Draft-day calls for the club on the clock. Drafts saved before these calls existed reopen without an offer.
    var clockOffer: DraftClockBid?
    var clockTransactions: [DraftClockBid]?
    var clockCheckedSlot: Int?
    public var boardNote: [Int: String] = [:]
    var activeScoutingClub: Int?
    var filesBelongToClubs: Bool?
    // A draft already in progress in a historical save finishes on its original scale.
    var usesSlotPricing: Bool? = true
    // Freeze this draft's cap once it opens. Older slot-priced drafts have no wage-cap field.
    var rookieSalaryCap: Int? = LeagueMarket.standardCap
    var finalFirstRoundSlots: [Int]?
    var ranksByDraftCapital: Bool?
    var recruitedForExhibition: Int?
    /// Rival clubs have filled their camps from this class's undrafted rookies. Older drafts have no mark.
    var filledCamps: Bool?
    /// The compensatory picks added after the season (#275). Older drafts have none.
    public var compensatoryAwards: [CompensatoryAward]?
    /// The GM is watching this draft pick by pick (#490). Drafts saved before this stay skipped to his turns.
    public var live: Bool?

    /// Compensatory picks at the end of earlier rounds move every later pick back.
    private func compensatoryPicks(before round: Int) -> Int {
        (compensatoryAwards ?? []).filter { $0.round < round }.count
    }

    func compensatorySlot(round: Int, order: Int) -> Int {
        round * 32 + compensatoryPicks(before: round) + order
    }

    func settledSlot(for pick: PickRight) -> Int? {
        guard pick.year == year, (1...7).contains(pick.round) else { return nil }
        if let order = pick.compensatory { return compensatorySlot(round: pick.round, order: order) }
        guard let slots = finalFirstRoundSlots, slots.count == 32,
              slots.indices.contains(pick.original), (1...32).contains(slots[pick.original]) else { return nil }
        return (pick.round - 1) * slots.count + compensatoryPicks(before: pick.round) + slots[pick.original]
    }

    func quote(at index: Int) -> DraftPickQuote {
        let round = order[index].round, slot = index + 1
        if usesSlotPricing != true {
            let annual = max(750, 6_200 - index * 170 / round - (round - 1) * 450)
            return DraftPickQuote(slot: slot, round: round, annual: annual, usesLegacyTerms: true)
        }
        let annual = rookieSalaryCap.map { RookieScale.annual(slot: slot, cap: $0) } ?? RookieScale.previousAnnual(slot: slot)
        return DraftPickQuote(slot: slot, round: round, annual: annual)
    }

    public func remainingPicks(for club: Int) -> [DraftPickQuote] {
        order.indices.dropFirst(cursor).filter { order[$0].owner == club }.map { quote(at: $0) }
    }

    public var onClock: PickRight? { order.indices.contains(cursor) ? order[cursor] : nil }

    public func availableTradePins(for club: Int) -> [Prospect] {
        guard onClock?.owner == club else { return [] }
        return board.filter { $0.teamID == nil && $0.pinned }.sorted {
            ($0.publicRank ?? Int.max, $0.id) < ($1.publicRank ?? Int.max, $1.id)
        }
    }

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
    var usesLegacyTerms = false
    public var years: Int { RookieScale.years }
    public var guaranteed: Int {
        if usesLegacyTerms { return annual * max(1, years - round / 2) }
        return (annual * years * guaranteePercent + 50) / 100
    }

    // Observed rookie guarantees by draft round (#345). Round two slides from the top to the end of the round.
    private var guaranteePercent: Int {
        switch round {
        case 1: return 100
        case 2:
            let pick = min(31, max(0, slot - 33))
            return 75 - (pick * 20 + 15) / 31
        case 3: return 19
        case 4: return 17
        case 5: return 9
        case 6: return 5
        default: return 2
        }
    }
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
    static let undraftedAnnual = 750
    static func undraftedOffer(for value: Valuation) -> Deal? {
        let readiness = max(0, min(1, (value.projectedGrade - 45) / 38))
        let opportunity = max(0, min(1, (value.expectedRole - 0.25) / 0.75))
        // Teams compete for a first rookie contract with guarantees and the chance to make the roster.
        let guarantee = Int((50 * readiness * opportunity).rounded()) * 5
        return try? Deal(annual: undraftedAnnual, years: undraftedYears, guaranteed: guarantee, shape: .even)
    }

    // Cap shares of drafted APY, in basis points, from the 2021–24 slot comparison in #344.
    private static let capShares = [(1, 430), (2, 420), (4, 375), (8, 285), (9, 245), (16, 165),
                                    (17, 162), (24, 157), (32, 148), (33, 119), (48, 81),
                                    (49, 77), (64, 63), (96, 57), (97, 53), (128, 50),
                                    (176, 47), (224, 44), (256, 43)]
    private static let earlierAmounts = [(1, 6_200), (8, 4_400), (32, 2_000), (64, 1_050),
                                         (96, 850), (128, 800), (224, 750)]

    static func annual(slot: Int, cap: Int = LeagueMarket.standardCap) -> Int {
        let salary = interpolate(slot: slot, anchors: capShares) * Double(cap) / 10_000
        return max(undraftedAnnual, Int((salary / 10).rounded()) * 10)
    }

    static func previousAnnual(slot: Int) -> Int {
        let salary = interpolate(slot: slot, anchors: earlierAmounts)
        return Int((salary / 10).rounded()) * 10
    }

    private static func interpolate(slot: Int, anchors: [(Int, Int)]) -> Double {
        for (start, end) in zip(anchors, anchors.dropFirst()) where slot <= end.0 {
            let fraction = Double(max(0, slot - start.0)) / Double(end.0 - start.0)
            return Double(start.1) + fraction * Double(end.1 - start.1)
        }
        return Double(anchors.last!.1)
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
        // The GM's list runs in the order his own staff reads these rookies.
        var reads: [Int: Int] = [:]
        if let club = userClub {
            for p in board.board where p.teamID == nil {
                reads[p.id] = staffGrade(of: people[p.id]?.player ?? p.athlete, for: club)
            }
        }
        return board.board.filter { $0.teamID == nil }.map { p in
            let file = playerAffiliation(p.id)
            let name = file.club.map { clubs[$0].name }
            let status = free.contains(p.id) ? "Free agent" : [name, file.status].compactMap { $0 }.joined(separator: " · ")
            return UndraftedRookie(prospect: p, player: people[p.id]?.player ?? p.athlete, club: file.club,
                                   reserveList: file.status, available: free.contains(p.id),
                                   status: status.isEmpty ? "Outside the active league" : status)
        }.sorted {
            if $0.prospect.pinned != $1.prospect.pinned { return $0.prospect.pinned }
            // Rookies the GM can still sign lead the list once camps fill up.
            if $0.available != $1.available { return $0.available }
            let first = reads[$0.id] ?? 0, second = reads[$1.id] ?? 0
            if first != second { return first > second }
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
        var observed: Int?
        var visit = ScoutVisit(method: method, year: year, week: week, source: scout?.name ?? clubs[club].name,
                               finding: "", weight: weight, roleName: focus?.name,
                               filedOn: "\(personnelYear) · \(calendarPeriod)", observingClub: club)
        if let focus, let file = prospect.assignment(for: focus) {
            guard file.reps > 0 else { throw DraftError.noFilm }
            let read = file.reading(role: focus, staff: weight, observer: club, playerID: id)
            visit.filmReading = read
            signal = read.center
            visit.finding = file.finding(role: focus, position: p.position)
            visit.contactEvidence = file.linebackerRuns?.evidence
            if p.position == .rb && !focus.chartsBackfieldProtection {
                visit.runTiming = RunningBackTape(prospect: prospect, assignment: file,
                                                  zone: focus.name == PlayerRole.options(at: .rb)[0].name)
            }
        } else if let focus {
            guard !focus.chartsRunFits, !focus.chartsBackfieldProtection else { throw DraftError.noFilm }
            observed = Evaluation.grade(p, observer: club, evidence: weight, scoutQuality: scout?.evaluation ?? 65)
            // The film measures the role's skills. Each skill the scout saw moves the read from his overall grade.
            let measured = prospect.individualRatings(observer: club, using: [visit])
            signal = Double(observed!) + measured.reduce(0.0) { total, rating in
                guard let low = rating.low, let high = rating.high, let skill = PersonnelSkill(rawValue: rating.id) else { return total }
                return total + focus.contribution(of: skill) * (Double(low + high) / 2 - Double(observed!))
            }
            visit.finding = focus.filmFinding(observed: signal)
        } else {
            let ratings = prospect.individualRatings(observer: club, using: [visit])
            guard let exercise = ScoutingExercise.finding(method: method, position: p.position, ratings: ratings) else {
                throw DraftError.unavailable
            }
            signal = exercise.signal
            visit.finding = exercise.finding
        }
        let reference = observed ?? Evaluation.grade(p, observer: club)
        visit.gradeAdjustment = min(5, max(-5, (Int(signal) - reference) / 4))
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

    mutating func beginDraft(live: Bool = false) throws {
        guard let ledger = market, ledger.phase == .freeAgency, var office = draft else { throw DealError.wrongPhase }
        if ledger.round <= 1 || !ledger.offers.isEmpty { try resolveMarketRound() }
        let sequence = upcomingDraftPriority
        let rights = pickRights ?? []
        office.usesSlotPricing = true
        office.rookieSalaryCap = ledger.cap
        office.order = (1...7).flatMap { round in
            let regular = sequence.map { original in
                rights.first { $0.year == office.year && $0.round == round && $0.original == original && $0.compensatory == nil }
                    ?? PickRight(year: office.year, round: round, original: original, owner: original)
            }
            // Compensatory picks follow the round in the order the formula ranked them (#275).
            let compensatory = rights.filter { $0.year == office.year && $0.round == round && $0.compensatory != nil }
                .sorted { $0.compensatory! < $1.compensatory! }
            return regular + compensatory
        }
        draft = office
        runTradeDesk()
        if let ledger = market {
            market?.unsignedSpringMarket = UnsignedSpringMarket(year: year + 1, round: ledger.round,
                                                                players: Set(ledger.freeAgents.map(\.id)))
        }
        runOffseasonTradeDesk(window: 2)
        market?.phase = .draft
        recoverMedicalTime(weeks: MedicalCalendar.toDraft, ending: "Spring \(year + 1) · before the draft")
        if live { draft?.live = true }
        try continueDraft()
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
            let grade = prospectEstimate(for: prospect, observer: club, role: role)
            draft?.board[i].selectionProjection = DraftRoleProjection(year: office.year, low: grade.low, high: grade.high, role: role.name)
            let read = prospect.scoutingBrief(for: role, observer: club)
            draft?.board[i].selectionProjection?.takeaway = read.takeaway
            draft?.board[i].selectionProjection?.takeawaySource = read.source
            if prospect.athlete.position == .qb {
                let room = passingEnvironment(for: club)
                if let read = room.projection(for: prospect, scoutedOverall: prospectEstimate(for: prospect, observer: club)) {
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
        try continueDraft()
    }

    internal mutating func recordPick(_ id: Int) throws {
        guard var board = draft, let i = board.board.firstIndex(where: { $0.id == id && $0.teamID == nil }),
              board.cursor < board.order.count, market?.phase == .draft else { throw DraftError.unavailable }
        let pick = board.order[board.cursor]
        board.board[i].fileSkillRatings(currentClub: userClub)
        board.board[i].teamID = pick.owner
        board.board[i].draftSlot = board.cursor + 1
        let selection = board.board[i]
        board.selected.append(selection)
        // An offer for this slot ends when the clock moves.
        board.clockOffer = nil
        board.cursor += 1
        draft = board
        clubs[pick.owner].players.append(selection.athlete)
        // The club holds the rookie's rights through camp and must clear the cap at cutdown.
        let terms = board.quote(at: board.cursor - 1)
        var deal = try Deal(annual: terms.annual, years: terms.years, guaranteed: terms.guaranteed, shape: .even)
        if pick.round == 1 { deal.fifthYearDraftClass = board.year }
        market?.contracts[id] = deal
        market?.appendNews("Pick \(board.cursor): \(clubs[pick.owner].name) selected \(selection.athlete.name), \(selection.athlete.position.rawValue).",
                           clubs: [pick.owner], players: [selection.id])
    }

    /// A rival's college scouting read of every prospect still on the board, and of the players it expects to remain
    /// at each position when it picks next, best first. Prospects are judged only by the club's scouting read.
    internal func rivalDraftReads(for club: GameClub, on board: DraftOffice)
        -> (reports: [Int: ScoutingEstimate], later: [Position: [(id: Int, grade: Int)]]) {
        let evaluator = staffMember(.scouting, club: club.id)
        let nextSlot = board.order.indices.dropFirst(board.cursor + 1).first { board.order[$0].owner == club.id }
        var reports: [Int: ScoutingEstimate] = [:]
        var later: [Position: [(id: Int, grade: Int)]] = [:]
        for prospect in board.board where prospect.teamID == nil {
            let position = prospect.athlete.position
            let report = prospect.rivalDraftEstimate(for: PlayerRole.preferred(at: position, in: club.plan), club: club.id, scout: evaluator)
            reports[prospect.id] = report
            if (prospect.publicRank ?? 0) >= (nextSlot.map { $0 + 1 } ?? 225) {
                later[position, default: []].append((id: prospect.id, grade: report.midpoint))
            }
        }
        for position in Position.allCases {
            later[position]?.sort { a, b in a.grade == b.grade ? a.id < b.id : a.grade > b.grade }
        }
        return (reports, later)
    }

    /// Runs every rival selection up to the GM's next turn, or to the end of the draft.
    mutating func advanceDraft() throws {
        try advanceDraft(calls: DraftClockMarket(game: self))
    }

    /// Makes the next rival selection and stops (#490). A draft watched this way ends with the same selections, trades
    /// and random state as one skipped through: each pick reads the same board and takes the same draws.
    public mutating func advanceDraftOnePick() throws {
        try advanceDraft(calls: DraftClockMarket(game: self), limit: 1)
    }

    mutating func advanceDraftOnePick(reusing veterans: inout [Int: [Position: Int]]) throws {
        var calls = DraftClockMarket(game: self, veteransByClub: veterans)
        try advanceDraft(calls: &calls, limit: 1)
        veterans = calls.veteransByClub
    }

    /// After the GM acts, a draft he is watching waits on the next club's clock. Otherwise the rivals pick through.
    internal mutating func continueDraft() throws {
        try advanceDraft(calls: DraftClockMarket(game: self), limit: draft?.live == true ? 0 : nil)
    }

    /// The GM chooses whether to watch the rest of this draft pick by pick.
    public mutating func watchDraft(_ live: Bool) {
        guard market?.phase == .draft, draft != nil else { return }
        draft?.live = live ? true : nil
    }

    internal mutating func advanceDraft(calls: DraftClockMarket, limit: Int? = nil) throws {
        var calls = calls
        try advanceDraft(calls: &calls, limit: limit)
    }

    private mutating func advanceDraft(calls: inout DraftClockMarket, limit: Int?) throws {
        guard market?.phase == .draft else { throw DealError.wrongPhase }
        var made = 0
        while let board = draft, board.cursor < board.order.count {
            let owner = board.order[board.cursor].owner
            if owner == userClub {
                // The GM hears at most one call per turn on the clock. He decides; nothing is accepted for him.
                if board.clockCheckedSlot != board.cursor + 1 {
                    let offer = calls.offer(for: self, draft: board)
                    draft?.clockOffer = offer
                    draft?.clockCheckedSlot = board.cursor + 1
                }
                return
            }
            // A watched draft stops on a rival's clock until the GM lets the next pick in.
            if let limit, made >= limit { return }
            made += 1
            if let bid = calls.offer(for: self, draft: board) {
                try settleDraftClockBid(bid)
                // The seller's own selection would have drawn once for each available prospect. Keep the shared stream in step.
                for prospect in board.board where prospect.teamID == nil { _ = random.unit() }
                calls.rosterChanged(for: bid.buyer)
                continue
            }
            let club = clubs[owner]
            let evaluator = staffMember(.scouting, club: owner)
            let depth = Dictionary(grouping: club.includingInjuredReserve(market?.reserves) { staffGrade(of: $0, for: owner) }.players, by: \.position)
            let (reports, laterGrades) = rivalDraftReads(for: club, on: board)
            let schemeRoles = Dictionary(uniqueKeysWithValues: Position.allCases.map { ($0, PlayerRole.preferred(at: $0, in: club.plan)) })
            let fundedQuarterbacks = draftQuarterbackRoom(on: depth[.qb] ?? [], for: club, selected: board.selected, scout: evaluator)
            let floor = draftJobFloors(for: club, depth: depth, quarterbacks: fundedQuarterbacks)
            let pairing = tightEndPairing(for: club, room: depth[.te] ?? [])
            // A draft room counts the seats in each position room and the rookies it has already taken there (#568).
            let rooms = draftRooms(depth, for: owner)
            let taken = board.classCount(for: owner)
            let pool = board.board.filter { $0.teamID == nil }
            let veteran = calls.veteranAlternatives(for: club, game: self, incumbents: floor)
            var best: (id: Int, score: Double)?
            for p in pool {
                let pos = p.athlete.position
                let role = schemeRoles[pos]!
                let report = reports[p.id] ?? p.rivalDraftEstimate(for: role, club: owner, scout: evaluator)
                let estimated = report.midpoint
                let later = laterGrades[pos]?.first { $0.id != p.id }?.grade
                var roleValue = DraftCapital.competition(grade: estimated, at: pos, seats: pos.startingJobs(in: club.plan),
                                                        incumbent: floor[pos] ?? 43, veteran: veteran[pos], later: later)
                if pos == .te, let pairing {
                    // A second end can win the partner job beside the lead end even when he would not start ahead of him.
                    let partnerFit = p.rivalDraftEstimate(for: pairing.partner, club: owner, scout: evaluator).midpoint
                    roleValue = max(roleValue, pairing.draftValue(fit: partnerFit))
                }
                let reserveCompetition = pos == .qb ? DraftCapital.quarterbackReserveCompetition(report, rankedRoom: fundedQuarterbacks) : 0
                // A club values the room it thinks a prospect has to grow, never his hidden ceiling.
                let upside = potentialRead(of: p.athlete, current: estimated, seasons: 0, observer: owner,
                                           quality: proScoutQuality(for: pos, club: owner))
                let projected = estimated + Int((Double(upside.midpoint - estimated) * DraftCapital.upsideWeight).rounded())
                let seats = pos.startingJobs(in: club.plan)
                let crowding = DraftCapital.crowding(grade: estimated, room: rooms[pos] ?? [], at: pos, seats: seats)
                    + DraftCapital.classCrowding(taken: taken[pos] ?? 0, at: pos)
                let score = DraftCapital.talent(projected, at: pos) + roleValue - reserveCompetition - crowding
                    + DraftCapital.scarcity(grade: estimated, alternative: later) + random.unit() * 4
                if score > (best?.score ?? -.infinity) { best = (p.id, score) }
            }
            guard let best else { throw DraftError.unavailable }
            try recordPick(best.id)
            calls.rosterChanged(for: owner)
        }
        // An offer the GM left open during the draft is answered before camp opens (#547).
        if market?.offers.isEmpty == false { try resolveMarketRound(settlingWaivers: false) }
        guard var board = draft else { throw DraftError.unavailable }
        for index in board.board.indices where board.board[index].teamID == nil {
            board.board[index].fileSkillRatings(currentClub: userClub)
        }
        draft = board
        market?.freeAgents.append(contentsOf: board.board.filter { $0.teamID == nil }.map(\.athlete))
        market?.phase = .camp
        openCampClass()
        runTrainingCamp()
        runSellerDesk()
        runOffseasonTradeDesk(window: 3)
        recoverMedicalTime(weeks: MedicalCalendar.toCamp, ending: "Summer \(year + 1) · before camp")
        openCampHoldouts()
    }
}
