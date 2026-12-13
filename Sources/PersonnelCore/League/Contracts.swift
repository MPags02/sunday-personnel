import Foundation

public enum SalaryShape: String, Codable, CaseIterable {
    case front = "Front-loaded", even = "Even", back = "Back-loaded"
}

public struct Deal: Codable, Equatable {
    /// Money uses whole thousands. One unit is $1,000 throughout the ledger.
    public var salaries: [Int]
    public var guaranteed: Int
    public let originalAnnual: Int
    var developmentalPay: DevelopmentalPay?
    var activeSalary: ActiveSalarySchedule?
    /// A deal signed after Week 18 can cover future regular seasons or only the playoffs.
    var postseasonBaseAnnual: Int?
    var regularMarketAnnual: Int? {
        let rate = postseasonBaseAnnual ?? originalAnnual
        return rate > 0 ? rate : nil
    }
    /// This league year's cap number for the franchise-tag survey. Weekly pay empties the season's salary by
    /// Week 18, so a paid season reads its booked salary. Practice-squad pay and a signing after Week 18 are
    /// not regular-season salaries, so they cannot set a tag.
    var tagCapNumber: Int? {
        guard developmentalPay == nil, (activeSalary?.firstWeek ?? 1) <= 18 else { return nil }
        let salary = activeSalary?.seasonSalary ?? salaries.first ?? 0
        return salary > 0 ? salary : nil
    }
    var firstActiveRookieTerm: Int?
    var fifthYearDraftClass: Int?
    /// The signing bonus share of each remaining year's cap number (#349). The bonus is paid and guaranteed at
    /// signing and charged evenly over up to five years, so a release charges every remaining share at once.
    /// Older saves have none: their guarantees run against salary year by year, as before.
    var proration: [Int]?
    /// Signing bonus still to be charged against future caps.
    public var remainingProration: Int { proration?.reduce(0, +) ?? 0 }
    /// The share of a multi-year guarantee paid as a signing bonus. NFL veteran deals put roughly half to two
    /// thirds of their guarantee in the bonus; the rest guarantees early salaries.
    static let bonusShareOfGuarantee = 0.6
    static let prorationYears = 5
    public var current: Int { salaries.first ?? 0 }
    public var years: Int { salaries.count }
    public var shape: SalaryShape {
        guard developmentalPay == nil, years > 1, let first = activeSalary?.seasonRate ?? salaries.first,
              let last = salaries.last, first != last else { return .even }
        return first > last ? .front : .back
    }

    public init(annual: Int, years: Int, guaranteed: Int, shape: SalaryShape) throws {
        guard annual >= 750 && annual <= Int.max / 1_000, (1...7).contains(years),
              (0...(annual * years)).contains(guaranteed) else { throw DealError.invalidTerms }
        let swing = min(annual / 5, annual - 750)
        let ascending = (0..<years).map { index in
            years == 1 ? annual : annual + swing * (2 * index + 1 - years) / (years - 1)
        }
        switch shape {
        case .even: salaries = Array(repeating: annual, count: years)
        case .front: salaries = ascending.reversed()
        case .back: salaries = ascending
        }
        self.guaranteed = guaranteed
        originalAnnual = annual
        if years > 1 && guaranteed > 0 {
            let term = min(years, Self.prorationYears)
            let ceiling = salaries.prefix(term).min() ?? 0
            let share = min(ceiling, Int((Double(guaranteed) * Self.bonusShareOfGuarantee).rounded()) / term)
            if share > 0 { proration = Array(repeating: share, count: term) + Array(repeating: 0, count: years - term) }
        }
    }

    /// A bonus share can never exceed the year's cap number, and the bonus is always guaranteed.
    mutating func fitProration() {
        guard var shares = proration else { return }
        if shares.count > salaries.count { shares.removeLast(shares.count - salaries.count) }
        for index in shares.indices { shares[index] = max(0, min(shares[index], salaries[index])) }
        proration = shares.contains { $0 > 0 } ? shares : nil
        guaranteed = max(guaranteed, remainingProration)
    }

    init(developmental rate: DevelopmentalPay, week: Int, years: Int = 1) {
        originalAnnual = rate.rawValue
        salaries = [rate.remaining(from: week)] + Array(repeating: rate.rawValue, count: years - 1)
        guaranteed = min(salaries[0], rate.pay(in: week))
        developmentalPay = rate
    }

    /// What a release charges against each remaining cap year. The unpaid bonus speeds up onto this year's cap
    /// (#349); guaranteed salary is still charged in the year it was due.
    public var releaseCharges: [Int] {
        let bonus = remainingProration
        var balance = max(0, guaranteed - bonus)
        var charges = salaries.enumerated().map { index, salary in
            let base = salary - (proration.map { index < $0.count ? $0[index] : 0 } ?? 0)
            let due = min(max(0, base), balance)
            balance -= due
            return due
        }
        if !charges.isEmpty { charges[0] += bonus }
        return charges
    }

    mutating func payYear() {
        guard !salaries.isEmpty else { return }
        guaranteed = max(0, guaranteed - salaries.removeFirst())
        if proration != nil { proration?.removeFirst() }
        fitProration()
        activeSalary = nil
    }
}

public enum DealError: String, Error, LocalizedError {
    case invalidTerms = "Revise the salary, term or guarantee."
    case remainingGuarantee = "The guarantee exceeds the salary payable over the remaining contract."
    case overCap = "This offer exceeds the club's available cap."
    case notEligible = "The player is unavailable for this move."
    case tagUsed = "This club has already used its franchise tag."
    case noCloserLooks = "The pro staff has no closer looks left this offseason."
    case rookieTerm = "Use the first rookie contract term shown for this player."
    case wrongPhase = "This transaction is unavailable in the current league phase."
    case expired = "The offer has expired."
    case fullRoster = "Make room on the roster before completing this transaction."
    case replacementUnavailable = "Choose an active player under contract whose departure leaves the starting positions covered."
    case restructureDeclined = "The player declined the proposed salary conversion."
    case activeOffer = "His agent is pursuing an active-roster contract."
    public var errorDescription: String? { rawValue }
}

public extension Position {
    var minimumRosterDepth: Int {
        min(rosterSize, max(startingJobs + 1, rosterSize - 1))
    }

    var startingJobs: Int {
        switch self {
        case .wr,.cb: return 3
        case .ot,.og,.edge,.dt,.lb,.s: return 2
        default: return 1
        }
    }

    func startingJobs(in plan: StaffPlan) -> Int {
        switch self {
        case .wr: return plan.offense == .protected ? 2 : 3
        case .te: return plan.offense == .protected ? 2 : 1
        case .cb: return plan.baseNickelRate >= 0.62 ? 3 : 2
        default: return startingJobs
        }
    }

    /// Pay for a full-time starter graded 78. Anchored to NFL market pay: each position's OverTheCap top-32 APY
    /// (2024-25 average share of the cap) divided by the league's price multiple for that position's 32nd-tier
    /// grade, so the engine's top-32 tier costs what the NFL's does. Quarterbacks keep the cap-share calibration
    /// of #234 (rookie-scale starters pull the NFL top 32 down) and punters keep their own curve.
    var starterSalary: Int {
        switch self {
        case .qb: return 29_000
        case .wr: return 15_000
        case .edge: return 14_500
        case .dt: return 12_750
        case .ot: return 12_500
        case .cb: return 10_250
        case .og: return 8_750
        case .lb,.s: return 7_250
        case .te: return 6_500
        case .rb: return 5_500
        case .c: return 4_750
        case .k,.p: return 2_500
        }
    }
}

public struct PlayerPreferences: Equatable {
    public let security: Double
    public let ambition: Double
    public let opportunity: Double
    public init(_ athlete: Athlete) {
        var random = RandomSource(seed: UInt64(athlete.id) &* 9_775_873)
        security = min(1, 0.15 + random.unit() * 0.55 + Double(max(0, athlete.age - 26)) * 0.045)
        ambition = random.unit()
        opportunity = 0.3 + random.unit() * 0.7
    }

    func seeksEarlyMarket(age: Int, value: Valuation) -> Bool {
        let support = value.receiving?.support ?? 1
        return age <= 29 && value.expectedRole * min(1, support) >= 0.60 && ambition * support > security
    }
}

/// A free agent unsigned since spring or released since: the negotiating round his in-season ask starts from, the week
/// it starts to fall, and the current week.
struct SeasonAsk: Equatable {
    let round, fromWeek, week: Int
}

public struct Valuation: Equatable {
    public let estimate: Int
    public let projectedGrade: Double
    public let expectedRole: Double
    public let fit: String
    public let evidence: String
    var earlierFilmYear: Int?
    public internal(set) var receiving: ReceivingOutlook?
    public internal(set) var undraftedOffer: Deal?
    var unsignedSpringRound: Int?
    /// An unsigned veteran's in-season ask (#197). Never saved.
    var seasonAsk: SeasonAsk?
    /// How far an unsigned veteran's camp ask has fallen toward backup pay, from 0 when camp opens to 1 (#410). Never saved.
    var campAskFall: Double?
    /// The signed incumbent the coach would start ahead of this free agent. Display only.
    public internal(set) var preferredIncumbent: Athlete?
    public var coachPrefers: String? { preferredIncumbent?.name }
    var returnJob: ReturnJobValue?
    /// Unsigned past the opening spring round: a short deal returns him to the market at any age, so he takes one
    /// rather than wait for money no club has (#9, #10). Never saved.
    var provingYear = false
    /// What the agent weighs about this club beyond the money (#272). Never saved. Nil leaves only pay, security and role.
    var situation: ContractSituation?
    public var roleIncludingReturns: String { returnJob.map { job + " + " + $0.label } ?? job }
    public var unsignedMarketNote: String? {
        unsignedSpringRound == nil ? nil : "Unsigned since spring · still considering late-market terms"
    }

    public var job: String {
        if coachPrefers != nil { return "Competing to start" }
        return expectedRole >= 0.80 ? "Starter workload" : expectedRole >= 0.60 ? "Competing to start" : "Reserve workload"
    }

    public func agentFocus(for player: Athlete) -> String {
        let preferences = PlayerPreferences(player)
        if preferences.seeksEarlyMarket(age: player.age, value: self) { return "An early return to market" }
        return preferences.security >= 0.52 ? "Guaranteed pay" : "Pay for the projected role"
    }

}

struct OfferAppeal {
    let pay, security, role, futureOpportunity: Double
    var receiving: ReceivingOutlook?
    /// The club's results weighed by his winning priority, and his loyalty to his own club (#272).
    var winning = 0.0, loyalty = 0.0
    /// How he feels about his own club right now (#417). Zero at any other club.
    var morale = 0.0
    // An earlier return to free agency can earn a discount up to the pay on offer.
    var nextContract: Double { min(pay, futureOpportunity) }
    var total: Double { pay + security + role + nextContract + winning + loyalty + morale }

    static func earlyMarketWeight(years: Int) -> Double { Double(max(0, 3 - years)) * 0.17 }

    func signingReason(over alternative: OfferAppeal, deal: Deal, other: Deal) -> String {
        if let here = receiving, let there = alternative.receiving, !here.unsettled, here.support > there.support {
            let supportRatio = there.support / here.support
            let nextContractThere = min(pay, futureOpportunity * supportRatio)
            let supportAdvantage = role * (1 - supportRatio) + nextContract - nextContractThere
            if supportAdvantage > total - alternative.total {
                return "The receiving opportunity with \(here.quarterbacks) tipped the decision. His focus was \(here.work.lowercased())."
            }
        }
        let advantages = [pay - alternative.pay, security - alternative.security,
                          role - alternative.role, nextContract - alternative.nextContract,
                          winning - alternative.winning, loyalty - alternative.loyalty]
        guard let largest = advantages.max(), largest >= 1 else {
            return "His agent rated the leading offers almost evenly."
        }
        if largest == advantages[4] && largest > advantages[0] {
            return "His priority on winning drew him to this club's results."
        }
        if largest == advantages[5] && largest > advantages[0] {
            return "His loyalty to the club kept him here."
        }
        if largest == advantages[1] {
            let guarantee = String(format: "$%.2fM", Double(deal.guaranteed) / 1_000)
            return "The \(guarantee) guarantee gave this offer its strongest advantage."
        }
        if largest == advantages[2] {
            return "His projected playing time and supporting cast gave this job the edge."
        }
        // If both future credits reached their salary limit, the difference comes from pay.
        if largest == advantages[3] && !(nextContract == pay && alternative.nextContract == alternative.pay) {
            return deal.years < other.years
                ? "The shorter deal gave him a better chance to play his way into his next contract."
                : "He valued the chance to produce here before his next negotiation."
        }
        if deal.years <= 2, deal.years < other.years, futureOpportunity > 0, deal.originalAnnual <= other.originalAnnual,
           deal.guaranteed <= other.guaranteed {
            // Isolate the effect of waiting longer to negotiate at this same club and salary.
            let laterWeight = Self.earlyMarketWeight(years: other.years) / Self.earlyMarketWeight(years: deal.years)
            let creditWithLongerTerm = min(pay, futureOpportunity * laterWeight)
            if nextContract - creditWithLongerTerm > total - alternative.total {
                return "He chose the \(deal.years)-year offer over \(other.years) years to negotiate his next contract sooner."
            }
        }
        return "The timing and expected pay per season made this his preferred offer."
    }
}

public enum Evaluation {
    // Club IDs start at zero. The agent keeps one independent reading from publicly observed work.
    static let independentObserver = -1

    /// Search the negotiation increments, including the exact remaining room at the top.
    static func leastExpensiveTerms(upTo ceiling: Int, terms: (Int) -> Deal, accepted: (Deal) -> Bool) -> Deal? {
        guard ceiling >= 750, accepted(terms(ceiling)) else { return nil }
        var low = 15, high = (ceiling + 49) / 50
        while low < high {
            let middle = (low + high) / 2
            if accepted(terms(min(ceiling, middle * 50))) { high = middle }
            else { low = middle + 1 }
        }
        return terms(min(ceiling, low * 50))
    }

    /// Reprice only a counter whose salary timing exceeds the club's room. Keep the agent's term
    /// and guaranteed dollars, and require the new schedule to clear the same acceptance threshold.
    static func fundedRetentionTerms(_ counter: Deal, player: Athlete, club: GameClub, value: Valuation,
                                     target: Double, maximumAnnual: Int, room: [Int]) -> Deal? {
        guard counter.originalAnnual <= maximumAnnual, room.count == counter.years else { return nil }
        func fits(_ deal: Deal) -> Bool { zip(deal.salaries, room).allSatisfy { $0.0 <= $0.1 } }
        if fits(counter) { return counter }
        guard counter.years > 1 else { return nil }

        let assessment = OfferAssessment(player: player, club: club, value: value)
        var cheapest: Deal?
        for shape in SalaryShape.allCases where shape != counter.shape {
            func terms(_ annual: Int) -> Deal {
                try! Deal(annual: max(annual, counter.originalAnnual), years: counter.years,
                          guaranteed: counter.guaranteed, shape: shape)
            }
            guard fits(terms(counter.originalAnnual)) else { continue }
            // Each season's salary grows monotonically with the annual amount for a given shape.
            var low = counter.originalAnnual, high = min(maximumAnnual, cheapest?.originalAnnual ?? maximumAnnual)
            while low < high {
                let mid = low + (high - low + 1) / 2
                if fits(terms(mid)) { low = mid } else { high = mid - 1 }
            }
            if let replacement = leastExpensiveTerms(upTo: low, terms: terms, accepted: {
                assessment.appeal(of: $0).total >= target
            }), replacement.originalAnnual < (cheapest?.originalAnnual ?? Int.max) {
                cheapest = replacement
            }
        }
        return cheapest
    }

    /// What a player under contract asks of his own club before he can reach the market: the appeal of his agent's
    /// market price, plus the usual 2%, on the terms a club's retention offer opens with (two seasons from age 30,
    /// otherwise three, half guaranteed). Talks with his own club are exclusive, so nothing bids the price up as free
    /// agency does; the role, security and next-contract credit of an offer still trade off against each other, but
    /// they no longer let the club pay him well below what the market would (rivals' retention offers never did).
    static func exclusiveReservation(for player: Athlete, club: GameClub, value: Valuation) -> Double {
        let premium = Double(value.estimate) * 1.02
        let annual = max(750, Int(premium.rounded()))
        let years = player.age >= 30 ? 2 : 3
        guard value.undraftedOffer == nil,
              let market = try? Deal(annual: annual, years: years, guaranteed: annual * years / 2, shape: .even) else { return premium }
        return max(premium, appeal(of: market, to: player, club: club, value: value))
    }

    /// The agent prices the structure he wants using the same decision he will make
    /// when presented with it. Other clubs can still outbid a free-agent counter.
    static func counter(to offer: Deal, player: Athlete, club: GameClub, value: Valuation,
                        target: Double, cap: Int, signingWeek: Int = 1) -> (terms: Deal, reason: String)? {
        guard cap >= 750 else { return nil }
        let assessment = OfferAssessment(player: player, club: club, value: value)
        return counter(to: offer, player: player, value: value, target: target, cap: cap,
                       signingWeek: signingWeek, assessment: assessment)
    }

    static func counter(to offer: Deal, player: Athlete, value: Valuation, target: Double, cap: Int,
                        signingWeek: Int = 1, assessment: OfferAssessment) -> (terms: Deal, reason: String)? {
        let preferences = assessment.preferences
        let years: Int
        let fraction: Double
        let shape: SalaryShape
        let reason: String
        if let rookie = value.undraftedOffer {
            years = offer.years
            fraction = Double(max(rookie.guaranteed, offer.guaranteed)) / Double(offer.originalAnnual * offer.years)
            shape = .even
            reason = "His agent is negotiating guarantees on his first rookie contract."
        } else if preferences.seeksEarlyMarket(age: player.age, value: value) && offer.years > 1 {
            years = preferences.ambition > 0.72 ? 1 : 2
            fraction = years == 1 ? 1 : 0.72
            shape = .front
            reason = "He wants an early return to market while he can compete for this job."
        } else if preferences.security >= 0.52 {
            years = max(offer.years, player.age > 32 ? 2 : 3)
            fraction = max(0.72, Double(offer.guaranteed) / Double(offer.originalAnnual * offer.years))
            shape = .front
            reason = "His agent wants more guaranteed pay while he has a place on the roster."
        } else {
            years = offer.years
            fraction = max(0.45, Double(offer.guaranteed) / Double(offer.originalAnnual * offer.years))
            shape = offer.shape
            reason = "He is open to the term if the pay reflects the role this club expects him to fill."
        }
        func terms(at annual: Int) -> Deal {
            let quoted = try! Deal(annual: annual, years: years, guaranteed: Int((Double(annual * years) * fraction).rounded()), shape: shape)
            return try! quoted.starting(in: signingWeek, guaranteeIsCash: false)
        }
        let counter = leastExpensiveTerms(upTo: cap / 50 * 50, terms: terms) {
            assessment.appeal(of: $0).total >= target
        }
        return counter.map { ($0, reason) }
    }

    public static func grade(_ player: Athlete, observer: Int, evidence: Int = 0, scoutQuality: Int = 65) -> Int {
        let margin = observationMargin(evidence: evidence, scoutQuality: scoutQuality)
        return scoutEstimate(Double(player.grade), player: player.id, observer: observer, margin: margin)
    }

    static func scoutEstimate(_ baseline: Double, player: Int, observer: Int, margin: Double) -> Int {
        Int(scoutReading(baseline, player: player, observer: observer, margin: margin).rounded())
    }

    static func scoutReading(_ baseline: Double, player: Int, observer: Int, margin: Double) -> Double {
        var random = RandomSource(seed: UInt64(player) &* 313_373 &+ UInt64(observer + 1) &* 9_973)
        return min(99, max(30, baseline + (random.unit() * 2 - 1) * margin))
    }

    /// One observer's read of each individual skill. Each skill carries its own stable error up to the margin,
    /// independent of the overall read. Reading never advances the career RNG.
    static func skillRead(_ player: Athlete, observer: Int, margin: Double) -> Skills {
        skillRead(player, observer: observer, margin: margin, narrowed: [:])
    }

    /// The same read with some skills held to a smaller margin by extra evidence (#193). The stable error keeps
    /// its direction and shrinks with the margin, so more evidence only moves a read toward the player's skill.
    static func skillRead(_ player: Athlete, observer: Int, margin: Double, narrowed: [PersonnelSkill: Double]) -> Skills {
        guard margin > 0 else { return player.skills }
        var random = RandomSource(seed: (UInt64(player.id) &* 313_373 &+ UInt64(observer + 1) &* 9_973) ^ 0x2f7a_91c3_5e6b_d104)
        var read = player.skills
        for skill in [PersonnelSkill.power, .speed, .technique, .awareness, .hands, .stamina] {
            let error = random.unit() * 2 - 1
            read[keyPath: skill.key] = min(99, max(25, read[keyPath: skill.key] + error * min(margin, narrowed[skill] ?? margin)))
        }
        return read
    }

    /// A club whose passers and blockers carry one observer's read with no film behind it.
    static func passingRead(of club: GameClub, observer: Int, scoutQuality: Int) -> GameClub {
        let margin = observationMargin(evidence: 0, scoutQuality: scoutQuality)
        var seen = club
        for i in seen.players.indices where ReceivingOutlook.supportPositions.contains(seen.players[i].position) {
            seen.players[i].skills = skillRead(seen.players[i], observer: observer, margin: margin)
        }
        return seen
    }

    static func observationMargin(evidence: Int, scoutQuality: Int) -> Double {
        max(1.5, (7.0 + Double(65 - scoutQuality) * 0.10) / (1 + Double(evidence) / 220))
    }

    public static func value(_ player: Athlete, to club: GameClub, line: PlayerLine?, cap: Int, scoutQuality: Int = 65,
                             projectedDepth: [Athlete]? = nil, priorSeasons: [PlayerSeason] = [],
                             includesEvidence: Bool = true,
                             lastFullSeason: Int? = nil, weeksRemaining: Int = 18,
                             quarterbackRuns: QuarterbackRunContext? = nil, assessedGrade: Int? = nil, depthObserver: Int? = nil,
                             workload: Double? = nil, skillRead: Skills? = nil, outlookClub: GameClub? = nil,
                             includesReceivingOutlook: Bool = true, depthRead: ((Athlete) -> Int)? = nil,
                             filmBaseline: FilmBaseline? = nil) -> Valuation {
        let film = line ?? PlayerLine()
        let evidence = film.positionSnaps(at: player.position)
        let observed = Double(assessedGrade ?? grade(player, observer: club.id, evidence: evidence, scoutQuality: scoutQuality))

        func production(_ player: Athlete, film: PlayerLine, protectionShare: Double,
                        quarterbackRuns: QuarterbackRunContext?) -> (change: Double, share: Double, evidence: String) {
            Self.production(player, film: film, protectionShare: protectionShare, includesEvidence: includesEvidence,
                            quarterbackRuns: quarterbackRuns)
        }

        // Scheme fit uses the club's read of each skill, never the player's true skills.
        var seen = player
        seen.skills = skillRead ?? Self.skillRead(player, observer: club.id,
                                                  margin: observationMargin(evidence: evidence, scoutQuality: scoutQuality))
        let seats = player.position.startingJobs(in: club.plan)
        let depth = projectedDepth ?? club.depth(at: player.position)
        // The observer's read of each player already at the position. Without one, it has no film behind it.
        let peers = depth.filter { $0.id != player.id }.map {
            (player: $0, grade: depthRead?($0) ?? grade($0, observer: depthObserver ?? club.id))
        }
        func role(after weeks: Int) -> Double {
            let available = peers.lazy.filter { $0.player.weeksOut <= weeks }.prefix(seats)
            guard available.count == seats else { return min(1, max(0.15, 0.83 + (observed - 45) * 0.032)) }
            let replacement = available.map(\.grade).min() ?? 45
            let ahead = available.filter { $0.grade > Int(observed) }.count
            return min(1, max(0.15, 0.83 + (observed - Double(replacement)) * 0.032 - Double(ahead) / Double(seats) * 0.25))
        }
        let starters = peers.prefix(seats)
        let returning = starters.filter { $0.player.weeksOut > 0 }
        var opportunity = role(after: 0)
        var roleNote = ""
        if !returning.isEmpty {
            // Price each stretch of the season at the depth expected to be available then.
            let horizon = max(1, weeksRemaining)
            let returns = Set(peers.map { $0.player.weeksOut }.filter { $0 > 0 && $0 < horizon }).sorted()
            var start = 0, weighted = 0.0
            for end in returns + [horizon] {
                weighted += Double(end - start) * role(after: start)
                start = end
            }
            opportunity = weighted / Double(horizon)
            roleNote = " The club expects " + returning.map { "\($0.player.name) back in \($0.player.weeksOut) wk" }.joined(separator: " and ") + "."
        }
        // The club's coach can already rank signed players ahead of him for the opening job.
        if let workload { opportunity = workload }
        if peers.count < seats && !depth.contains(where: { $0.id == player.id }) {
            let open = seats - peers.count
            roleNote += seats == 1 ? " The starting \(player.position.rawValue) job is open." :
                " \(open) of \(seats) projected \(player.position.rawValue) starting jobs \(open == 1 ? "is" : "are") open."
        }
        let fit: Double
        let description: String
        let protectionShare = club.plan.baseProtectionShare
        switch player.position {
        case .qb:
            let deep = [.spread, .protected].contains(club.plan.offense)
            fit = (deep ? 1 : -1) * (player.style.vertical - 0.5) * 5
            description = deep ? "The coordinator wants downfield reads." : "This staff values early releases."
        case .wr,.te:
            let vertical = [.spread, .protected].contains(club.plan.offense)
            let routeSkill = vertical ? seen.skills.speed : seen.skills.technique
            if player.position == .te {
                let blockShare = protectionShare * 0.60
                fit = ((routeSkill - 70) * (1 - blockShare) + (seen.passProtectionHelp - 70) * blockShare) * 0.12
                description = protectionShare >= 0.45 ? "The coach often keeps a tight end in to chip the edge." :
                    "The coach usually releases a tight end into the route."
            } else {
                fit = (routeSkill - 70) * 0.12
                description = vertical ? "Downfield separation matters in this offense." : "The staff looks for early separation."
            }
        case .cb,.s,.lb:
            fit = ((club.plan.defense == .press ? seen.skills.speed : seen.skills.awareness) - 70) * 0.11
            description = club.plan.defense == .press ? "Defenders must survive isolated assignments." : "The scheme prizes reading routes."
        case .ot,.og,.c,.rb:
            fit = ((club.plan.offense == .zone ? seen.skills.speed : seen.skills.power) - 65) * 0.09
            description = club.plan.offense == .zone ? "The run scheme demands movement." : "The run game leans on power."
        default:
            fit = (seen.skills.technique - 70) * 0.07
            description = "Individual execution matters in this role."
        }
        // Film moves the projection only where it differs from what the read already predicts (#369).
        // A good player beats the league reference because he is good, and his read already says so.
        func beyondRead(_ change: Double) -> Double {
            guard let filmBaseline else { return change }
            return min(7, max(-7, change - filmBaseline.expected(read: observed)))
        }
        let recent = production(player, film: film, protectionShare: protectionShare, quarterbackRuns: quarterbackRuns)
        var performance = beyondRead(recent.change) * recent.share
        var notes = recent.evidence
        var earlierFilmYear: Int?
        if recent.share < 1, let lastFullSeason {
            var bestWeight = 0.0, earlierChange = 0.0
            var earlierNote = ""
            for season in priorSeasons.reversed() {
                let age = lastFullSeason - season.year
                if age > 3 { break }
                guard age > 0, season.line.snaps > 0 else { continue }
                let prior = production(player, film: season.line, protectionShare: protectionShare, quarterbackRuns: quarterbackRuns)
                let weight = (1 - recent.share) * prior.share * pow(0.5, Double(age))
                if weight > bestWeight {
                    bestWeight = weight
                    earlierChange = beyondRead(prior.change) * weight
                    earlierFilmYear = season.year
                    if includesEvidence { earlierNote = " Earlier \(season.year) film carries reduced weight. " + prior.evidence }
                }
            }
            performance += earlierChange
            if includesEvidence && earlierFilmYear != nil && film.snaps == 0 { notes = "No recent pro game snaps." }
            notes += earlierNote
        }
        let projected = observed + fit + performance
        let estimate = annualEstimate(for: player, grade: projected, opportunity: opportunity, cap: cap)
        // The receiving outlook uses the club's read of the receiver, its passers and its line, never their true skills.
        let receiving = includesReceivingOutlook && [.wr, .te].contains(player.position)
            ? ReceivingOutlook(seen, club: outlookClub ?? Self.passingRead(of: club, observer: club.id, scoutQuality: scoutQuality),
                               weeks: weeksRemaining) : nil
        return Valuation(estimate: estimate, projectedGrade: projected,
                         expectedRole: opportunity, fit: description + roleNote, evidence: notes,
                         earlierFilmYear: earlierFilmYear, receiving: receiving)
    }

    static func annualEstimate(for player: Athlete, grade: Double, opportunity: Double, cap: Int) -> Int {
        // Fit and film can project a player past the top of the 99 scale. Price no grade above it.
        let grade = min(grade, 99)
        let starterValue = pow(max(0.12, (grade - 45) / 33), 2.35)
        // Above starter pay, each additional grade commands a smaller premium at every position (#351).
        // Without it the top of a market rose with the raw curve, so the best linebackers, centers,
        // backs and safeties outgrew the positions that already used the smaller premium.
        let talent: Double
        if player.position == .p && starterValue > 1 {
            // The modern top five punter contracts cluster around 1.3% of the league cap.
            // Keep the established starter price and a rising premium for the best talent.
            talent = 1 + 0.35 * log(starterValue)
        } else {
            talent = starterValue > 1 ? 1 + log(starterValue) : starterValue
        }
        let availability = 1 - Double(min(8, player.weeksOut)) * 0.045
        let horizon = 1 - Double(max(0, player.age - 30)) * 0.035
        let estimate = Double(player.position.starterSalary) * talent * (0.35 + 0.65 * opportunity)
            * availability * horizon * Double(cap) / Double(LeagueMarket.standardCap)
        return max(750, Int(estimate / 50) * 50)
    }

    static func production(_ player: Athlete, film: PlayerLine, protectionShare: Double,
                                   quarterbackRuns: QuarterbackRunContext?) -> (change: Double, share: Double, evidence: String) {
        production(player, film: film, protectionShare: protectionShare, includesEvidence: true,
                   quarterbackRuns: quarterbackRuns)
    }

    private static func production(_ player: Athlete, film: PlayerLine, protectionShare: Double,
                                   includesEvidence: Bool,
                                   quarterbackRuns: QuarterbackRunContext?) -> (change: Double, share: Double, evidence: String) {
        func describe(_ text: @autoclosure () -> String) -> String { includesEvidence ? text() : "" }
        let performance, sample: Double
        let evidence: String
        if [.wr,.te].contains(player.position) && film.targets > 0 {
            let catchRate = Double(film.catches) / Double(film.targets)
            let yardsPerTarget = Double(film.receivingYards) / Double(film.targets)
            sample = min(1.0, Double(film.targets) / 70)
            var adjustment = 0.0
            var note = describe("\(film.catches) catches on \(film.targets) targets for \(film.receivingYards) yards.")
            if let tape = film.film, tape.firstReads + (tape.assignments?.secondRoutes?.reads ?? 0) > 0 {
                let matched = film.matchedCatchability
                let tracked = matched.targets
                let coverage = Double(tracked) / Double(film.targets)
                let second = tape.assignments?.secondRoutes
                let reads = tape.firstReads + (second?.reads ?? 0)
                let separation = Double(tape.wonWindow + (second?.openings ?? 0)) / Double(reads)
                // Charted routes can describe separation even when no throw arrived. Older box scores
                // add production, but can't make a partial chart look like a full season of bad passes.
                let routeWeight = max(coverage, min(0.4, Double(reads) / 180))
                adjustment = (separation - 0.52) * 8 * routeWeight
                if tracked > 0 {
                    let quality = Double(matched.catchable) / Double(tracked)
                    let hands = Double(matched.drops) / Double(max(1, matched.catchable))
                    adjustment += ((0.68 - quality) * 8 - hands * 8) * coverage
                    if includesEvidence {
                        let drops = matched.drops == 1 ? "drop" : "drops"
                        if tracked == film.targets {
                            let targets = matched.catchable == 1 ? "catchable target" : "catchable targets"
                            note += " \(matched.catchable) \(targets), \(matched.drops) \(drops)."
                        } else {
                            note += " \(matched.catchable) catchable on \(tracked) charted targets, \(matched.drops) \(drops)."
                        }
                    }
                } else {
                    note += describe(tape.catchableTargets > 0 ? " Catchability sample incomplete." : " Catchability uncharted.")
                }
                if includesEvidence {
                    if tape.firstReads > 0 {
                        note += " Open on \(tape.wonWindow) of \(tape.firstReads) first \(tape.firstReads == 1 ? "read" : "reads")."
                    }
                    if let second, second.reads > 0 { note += " " + second.receiving + "." }
                }
            }
            performance = max(-9, min(9, (catchRate - 0.62) * 13 + (yardsPerTarget - 7) * 0.95 + adjustment))
            evidence = note
        } else if [.wr, .te].contains(player.position), let tape = film.film,
                  tape.firstReads + (tape.assignments?.secondRoutes?.reads ?? 0) > 0 {
            let second = tape.assignments?.secondRoutes
            let reads = tape.firstReads + (second?.reads ?? 0)
            let openings = tape.wonWindow + (second?.openings ?? 0)
            // Untargeted routes inform separation alone. They provide no placement or hands evidence.
            sample = min(0.4, Double(reads) / 180)
            performance = (Double(openings) / Double(reads) - 0.52) * 8
            evidence = describe("No targets. Open on \(openings) of \(reads) charted reads.")
        } else if player.position == .qb {
            let scramble = film.rushUsage?.runs[.scramble]
            let dropbacks = film.attempts + film.sacksTaken + (scramble?.carries ?? 0)
            guard dropbacks > 0 else {
                return (0, 0, describe(film.snaps > 0 ? "No recorded pass attempts." : "Limited professional evidence."))
            }
            let sackYards = (film.sackLoss ?? SackLoss()).evaluationYards(sacks: Double(film.sacksTaken))
            let net = Double(film.passYards + (scramble?.yards ?? 0) - film.interceptions * 40) - sackYards
            sample = min(1, Double(max(film.attempts + (scramble?.carries ?? 0), 1)) / 180)
            let keeps = film.rushUsage.flatMap { quarterbackRuns?.designedKeepCredit($0, dropbacks: dropbacks) } ?? 0
            performance = min(8, max(-8, net / Double(dropbacks) - 5.5 + keeps))
            if includesEvidence {
                let interceptions = film.interceptions == 1 ? "interception" : "interceptions"
                let sacks = film.sacksTaken == 1 ? "sack" : "sacks"
                let passing = "\(film.passYards) yards, \(film.interceptions) \(interceptions) and \(film.sacksTaken) \(sacks)."
                var running = [String]()
                if let scramble, scramble.carries > 0 { running.append("Scrambles \(scramble.carries) for \(scramble.yards) yd") }
                if let kept = film.rushUsage?.runs[.optionKeep], kept.carries > 0 {
                    running.append("Designed keeps \(kept.carries) for \(kept.yards) yd")
                    if let context = quarterbackRuns {
                        running.append(String(format: "available backs %.1f yd/handoff (%d charted)", context.observedHandoffYards, context.handoffs))
                    }
                }
                let charted = film.rushUsage?.runs.values.reduce(into: RushProduction()) { $0.add($1) } ?? RushProduction()
                if film.rushes > charted.carries, !running.isEmpty || film.rushes >= 12 {
                    running.append("Uncharted carries \(film.rushes - charted.carries) for \(film.rushYards - charted.yards) yd")
                }
                evidence = running.isEmpty ? passing : passing + "\n" + running.joined(separator: " · ")
            } else {
                evidence = ""
            }
        } else if player.position == .rb && (film.rushes > 0 || film.targets > 0) {
            (performance, sample, evidence) = backfieldProduction(film, includesEvidence: includesEvidence)
        } else if let chart = film.film, (chart.coverageReads ?? 0) + (chart.assignments?.secondCoverage?.reads ?? 0) + (chart.assignments?.checkdowns?.targets ?? 0) > 0 {
            let reads = chart.coverageReads ?? 0, openings = chart.openWindowsAllowed ?? 0
            let outlets = chart.assignments?.checkdowns
            let second = chart.assignments?.secondCoverage
            let exposure = Double(reads + (second?.reads ?? 0) + (outlets?.targets ?? 0))
            let primary = (chart.expectedOpenWindows(legacyRate: 0.44) - Double(openings)) * 22
            sample = min(1, exposure / 110)
            performance = min(7, max(-7, (primary + (second?.windowsDeniedAboveExpected ?? 0) * 22 + (outlets?.windowsDeniedAboveExpected ?? 0) * 20) / exposure))
            if includesEvidence {
                var notes: [String] = []
                if let first = chart.firstReadContractEvidence { notes.append(first) }
                if let sample = chart.assignments?.coverageReference, sample.reads > 1 {
                    notes.append(String(format: "%.1f expected open windows on %d comparable first reads.", sample.expected, sample.reads))
                }
                if let second, second.reads > 0 { notes.append(second.defending + ".") }
                if let outlets, outlets.targets > 0 { notes.append(outlets.summary) }
                evidence = notes.joined(separator: " ")
            } else {
                evidence = ""
            }
        } else if let chart = film.film, chart.passBlocks > 0 {
            let expected = chart.blockingReference.expectedPressures(total: chart.passBlocks, legacyRate: 0.20)
            sample = min(1, Double(chart.passBlocks) / 120)
            performance = min(6, max(-6, (expected - Double(chart.firstPressuresAllowed)) * 24 / Double(chart.passBlocks)))
            if includesEvidence {
                let pressure = chart.pressuresAllowed == 1 ? "pressure" : "pressures"
                let blocks = chart.passBlocks == 1 ? "block" : "blocks"
                evidence = "\(chart.pressuresAllowed) \(pressure) allowed on \(chart.passBlocks) charted \(blocks)"
                    + (chart.blockingReference.map { " · " + (chart.rushPressureSample != nil ? "\(chart.firstPressuresAllowed) first, " : "") + $0.benchmark(total: chart.passBlocks) } ?? "") + "."
            } else {
                evidence = ""
            }
        } else if let chart = film.film, let rushes = chart.rushOpportunities, rushes > 0 {
            let expected = chart.rushingReference.expectedPressures(total: rushes, legacyRate: 0.20)
            sample = min(1, Double(rushes) / 100)
            performance = min(6, max(-5, (Double(film.firstPressures) - expected) * 23 / Double(rushes)))
            if includesEvidence {
                let pressure = film.pressures == 1 ? "pressure" : "pressures"
                let assignments = rushes == 1 ? "rush" : "rushes"
                evidence = "\(film.pressures) \(pressure) on \(rushes) charted \(assignments)"
                    + (chart.rushingReference.map { " · " + (chart.rushPressureSample != nil ? "\(film.firstPressures) first, " : "") + $0.benchmark(total: rushes) } ?? "")
                    + " · \(film.defensiveSacks.formatted()) \(film.defensiveSacks == 1 ? "sack" : "sacks")."
            } else {
                evidence = ""
            }
        } else if player.position == .k && film.fieldGoalAttempts > 0 {
            sample = min(1, Double(film.fieldGoalAttempts) / 25)
            performance = min(5, max(-6, (Double(film.fieldGoals) / Double(film.fieldGoalAttempts) - 0.77) * 18))
            evidence = describe("\(film.fieldGoals) made field goals in \(film.fieldGoalAttempts) attempts.")
        } else if player.position == .p, let kicks = film.punting, kicks.punts > 0 {
            let fieldPosition = Double(kicks.net - kicks.expectedNet) / Double(kicks.punts)
            sample = min(1, Double(kicks.punts) / 45)
            performance = min(5, max(-5, fieldPosition * 0.35))
            evidence = describe(kicks.summary + ". Field position is assessed from the original line of scrimmage.")
        } else if player.position == .edge && film.positionSnaps(at: .edge) > 0 {
            let snaps = film.positionSnaps(at: .edge)
            sample = min(1, Double(snaps) / 250)
            performance = min(6, max(-4, Double(film.pressures) / Double(snaps) * 65 - 2))
            evidence = describe("\(film.pressures) pressures across \(snaps) scrimmage snaps.")
        } else {
            performance = 0
            sample = 0
            if includesEvidence {
                let positionSnaps = film.positionSnaps(at: player.position)
                if let teams = film.specialSnaps, teams > 0 {
                    if positionSnaps == 0 || [.k, .p].contains(player.position) {
                        evidence = "\(teams) special teams snaps."
                    } else {
                        evidence = "\(positionSnaps) snaps at \(player.position.rawValue) · \(teams) on special teams."
                    }
                } else {
                    evidence = film.snaps > 0 ? "\(film.snaps) recorded snaps." : "Limited professional evidence."
                }
            } else {
                evidence = ""
            }
        }
        guard [.te,.rb].contains(player.position), let work = film.film?.assignments?.pickups, work.sets > 0 else {
            return (performance, sample, evidence)
        }
        let assignments = Double(work.sets)
        let contactMargin = work.contactsAboveExpected / assignments
        let pickupGrade = min(7, max(-7, contactMargin * 24))
        let roleWeight = (player.position == .te ? 0.60 : 0.35) * protectionShare
        let pickupSample = min(1, assignments / 75)
        // Combine independent duties before applying the normal recent/older film discount.
        let blockWeight = roleWeight * pickupSample
        let otherWeight = (1 - blockWeight) * sample
        let confidence = blockWeight + otherWeight
        let separator = player.position == .rb && film.targets > 0 ? "\n" : " "
        let note = describe((sample > 0 ? evidence + separator : "") + work.summary)
        return (confidence > 0 ? (pickupGrade * blockWeight + performance * otherWeight) / confidence : 0, confidence, note)
    }

    private static func backfieldProduction(_ film: PlayerLine,
                                            includesEvidence: Bool) -> (change: Double, sample: Double, evidence: String) {
        let carries = Double(film.rushes)
        let runGrade = min(6, max(-6, (Double(film.rushYards) / max(1, carries) - 4) * 2))
        let chart = film.matchedCatchability
        // About 82% of charted RB targets were catchable in three league seasons.
        // A missed throw gives no evidence against the back. Older targets retain the box-score baseline.
        let receivingOpportunities = Double(film.targets - chart.targets) + Double(chart.catchable) / 0.82
        let work = carries + receivingOpportunities
        // Six yards per RB target is close to the modern league rate. Use the same relative
        // efficiency scale as four yards per carry, with each duty bounded independently.
        let receivingGrade = min(6, max(-6, 8 * (Double(film.receivingYards) / max(1, receivingOpportunities) / 6 - 1)))
        let change = (runGrade * carries + receivingGrade * receivingOpportunities) / max(1, work)
        guard includesEvidence else { return (change, min(1, work / 100), "") }
        var facts: [String] = []
        if film.rushes > 0 { facts.append("\(film.rushYards) yards on \(film.rushes) carries.") }
        if film.targets > 0 {
            var receiving = "\(film.catches)/\(film.targets) rec/tgt · \(film.receivingYards) rec yd"
            if chart.targets > 0 { receiving += " · \(chart.catchable)/\(chart.targets) catchable" }
            facts.append(receiving + ".")
        }
        return (change, min(1, work / 100), facts.joined(separator: "\n"))
    }

    public static func appeal(of deal: Deal, to player: Athlete, club: GameClub, value: Valuation) -> Double {
        assess(deal, for: player, club: club, value: value).total
    }

    static func assess(_ deal: Deal, for player: Athlete, club: GameClub, value: Valuation) -> OfferAppeal {
        OfferAssessment(player: player, club: club, value: value).appeal(of: deal)
    }
}

/// Holds the agent's read of the same player and club while the salary and term change.
struct OfferAssessment {
    let preferences: PlayerPreferences
    private let annualSurvival: Double
    private let receiving: ReceivingOutlook?
    private let opportunity, role: Double
    private let earnsEarlyMarketCredit: Bool
    private let winning, loyalty, morale: Double

    init(player: Athlete, club: GameClub, value: Valuation) {
        preferences = PlayerPreferences(player)
        annualSurvival = max(0.40, 0.94 - Double(max(0, player.age - 27)) * 0.025)
        receiving = value.receiving ?? ([.wr, .te].contains(player.position) ? ReceivingOutlook(player, club: club) : nil)
        let situation = value.expectedRole * (receiving?.support ?? 1)
        opportunity = Double(value.estimate) * situation
        role = opportunity * 0.12 * preferences.opportunity
        earnsEarlyMarketCredit = player.age <= 29 || value.provingYear
        winning = value.situation?.winningValue(estimate: value.estimate) ?? 0
        loyalty = value.situation?.loyaltyValue(estimate: value.estimate) ?? 0
        morale = value.situation?.moraleValue(estimate: value.estimate) ?? 0
    }

    func appeal(of deal: Deal) -> OfferAppeal {
        let deal = deal.annualOffer
        var protected = deal.guaranteed
        var presentPay = 0.0
        for (year, salary) in deal.salaries.enumerated() {
            let secure = min(protected, salary)
            protected -= secure
            let survival = pow(annualSurvival, Double(year))
            presentPay += (Double(secure) + Double(salary - secure) * survival) * pow(0.94, Double(year))
        }
        // Compare annual utility over a common horizon. Guaranteed career earnings and
        // an early return to market both carry value beyond the face-value annual salary.
        let paidYears = max(1, deal.years - ((deal.activeSalary?.firstWeek ?? 1) > 18 ? 1 : 0))
        let annual = presentPay / Double(paidYears)
        let stability = preferences.security * Double(deal.guaranteed) * 0.18
        let upside = earnsEarlyMarketCredit ? OfferAppeal.earlyMarketWeight(years: paidYears) : 0
        return OfferAppeal(pay: annual, security: stability, role: role,
                           futureOpportunity: opportunity * upside * preferences.ambition, receiving: receiving,
                           winning: winning, loyalty: loyalty, morale: morale)
    }
}

private extension FilmCounts {
    var firstReadContractEvidence: String? {
        guard let window = firstReadWindowSummary else { return nil }
        let catches = catchesAllowed ?? 0
        guard let targets = timesTargeted, targets > 0 else { return window + " · no target recorded." }
        if targets == 1 { return window + (catches == 0 ? " · no catch on the only target." : " · catch on the only target.") }
        return window + " · \(catches) \(catches == 1 ? "catch" : "catches") on \(targets) targets."
    }
}
