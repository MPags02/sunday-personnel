import Foundation

public enum LeaguePhase: String, Codable {
    case season = "Season", review = "Season review", retention = "Retention", freeAgency = "Free agency"
    case draft = "Draft", camp = "Training camp"

    var preparesNextSeason: Bool { self != .season && self != .review }
}

public struct MarketOffer: Identifiable, Codable, Equatable {
    public var id: Int { playerID }
    public var playerID, clubID: Int
    public var deal: Deal
    public var fallbackAtPosition: Bool?
    public var releasing: Int?
    var releaseTerms: ReleaseTerms?
    var negotiationNote: String?
    var mayRestructure: Bool?
    /// The club's scouting report on the player when the bid was filed (#193). Older bids have none.
    public var filedReport: [String]?
}

/// A club's offer after the roster, salary cap and the player's own priorities have been checked.
struct AssessedMarketBid {
    let offer: MarketOffer
    let appeal: OfferAppeal
    let expectedRole: Double
    let meetsAsk: Bool
    var conversion: RivalSalaryConversion? = nil

    private func dominates(_ rival: AssessedMarketBid) -> Bool {
        let terms = offer.deal, other = rival.offer.deal
        guard offer.clubID != rival.offer.clubID, offer.playerID == rival.offer.playerID,
              terms.years == other.years, terms.guaranteed >= other.guaranteed,
              zip(terms.salaries, other.salaries).allSatisfy({ $0 >= $1 }) else { return false }
        return expectedRole >= rival.expectedRole &&
            (appeal.receiving?.support ?? 1) >= (rival.appeal.receiving?.support ?? 1) &&
            appeal.pay >= rival.appeal.pay && appeal.security >= rival.appeal.security &&
            appeal.role >= rival.appeal.role && appeal.nextContract >= rival.appeal.nextContract &&
            appeal.total > rival.appeal.total
    }

    static func acceptable(from funded: [AssessedMarketBid]) -> [AssessedMarketBid] {
        let alternatives = funded.filter(\.meetsAsk)
        guard !alternatives.isEmpty else { return [] }
        // A real offer he would take establishes what he can obtain in this decision.
        return funded.filter { bid in
            bid.meetsAsk || alternatives.contains { bid.dominates($0) }
        }
    }
}

public struct SigningReport: Equatable, Codable {
    public let year, week, club, bidders: Int
    public let terms: Deal
    public let reason: String
    /// Distinct clubs with a funded, roster-eligible bid during this round. Older reports record only the final bids.
    public var roundBidders: Int?
    public var previousTarget: Int?
    public var releasedPlayerID: Int?
}

public struct AgentCounter: Equatable, Codable {
    public let club, year, week, round: Int
    public let phase: LeaguePhase
    public let extensionOffer: Bool
    public let terms: Deal
    public let reason: String
    public var releasing: Int?
}

public struct LeagueTransaction: Codable, Equatable {
    public let phase: LeaguePhase
    public let week: Int
    public let summary: String
    public var clubIDs: [Int]?
    public var playerIDs: [Int]?
    var waiver: WaiverNotice?
    var headline: LeagueHeadline.Kind?
    /// The money behind a move, kept beside its sentence for the League wire's tables. Moves filed before this
    /// was kept have none; the wire then reads what the sentence itself states.
    public var figures: TransactionFigures?
}

/// A filed move's figures in whole thousands of dollars. Each is nil when the move has no such figure.
public struct TransactionFigures: Codable, Equatable {
    public var years, annual, guaranteed, dead: Int?

    init(years: Int? = nil, annual: Int? = nil, guaranteed: Int? = nil, dead: Int? = nil) {
        self.years = years
        self.annual = annual
        self.guaranteed = guaranteed
        self.dead = dead
    }

    init(deal: Deal) {
        self.init(years: deal.years, annual: deal.originalAnnual, guaranteed: deal.guaranteed)
    }
}

struct UnsignedSpringMarket: Codable, Equatable {
    let year, round: Int
    var players: Set<Int>
}

/// One closed league year in the franchise-tag window. Amounts are thousands of dollars.
public struct TagSalaryYear: Codable, Equatable {
    public let year, cap: Int
    /// The average of the five largest cap numbers at each position, keyed by position.
    public let averages: [String: Int]
}

/// Free agents released after the spring market closed, at camp or during the season (#197). Saved; older careers have none.
struct ReleasedFreeAgents: Codable, Equatable {
    let year: Int
    var players: [Int: ReleaseAsk]
}

/// The week a released player's in-season ask starts to fall and the free-agency period his ask stood at when he left.
struct ReleaseAsk: Codable, Equatable {
    let week, round: Int
}

public struct CapRollover: Codable, Equatable {
    public let fromYear: Int
    let clubAmounts: [Int: Int]

    public func amount(for club: Int) -> Int { clubAmounts[club] ?? 0 }
}

public struct LeagueMarket: Codable, Equatable {
    /// Thousands of dollars per club. Existing careers retain the ceiling recorded in their save.
    public static let standardCap = 255_000
    /// Free agents in a stable order that no club's read decides. Each club ranks them by its own read.
    static func neutralListing(_ players: [Athlete]) -> [Athlete] {
        players.sorted { $0.id < $1.id }
    }
    /// The league minimum salary, in thousands.
    static let minimumSalary = 750
    /// By this regular-season week an unsigned veteran's ask has fallen to the minimum salary.
    static let finalRegularWeek = 18

    /// Spring bidding rounds before the draft, by the calendar. A GM who starts the draft sooner still moves the
    /// calendar past them.
    static let springMarketRounds = 6
    /// The period an unsigned veteran's ask has reached when the regular season opens: the spring rounds, the draft
    /// and training camp (#9, #10).
    static let seasonOpeningStage = springMarketRounds + 3

    /// Free agents take offers from the opening of free agency through the season, the draft included (#547).
    /// An offer made during the draft settles when the GM asks for the answer, and no later than the draft's last pick.
    public var takesOffers: Bool { [.season, .freeAgency, .draft, .camp].contains(phase) }

    /// Each period of free agency an unsigned player passes lowers his ask by the same step: every spring round,
    /// then the draft, then camp. A player released in season starts fresh.
    var askStage: Int {
        switch phase {
        case .freeAgency: return round
        case .draft: return max(round, Self.springMarketRounds) + 1
        case .camp: return max(round, Self.springMarketRounds) + 2
        default: return round
        }
    }

    /// The period an unsigned veteran's ask has reached when training camp opens.
    static let campStage = springMarketRounds + 2
    /// Backup pay: what an experienced veteran takes for a depth seat, the NFL veteran minimum. For four to six accrued
    /// seasons it is about 1.4 times the league minimum ($1.17M against $840K in 2025). A veteran still unsigned in camp
    /// lowers his ask to it before the last camp recruitment round, and in season on to the minimum salary (#410, #197).
    static let backupPay = minimumSalary * 7 / 5

    /// How far through camp a veteran unsigned since camp opened has lowered his ask toward backup pay: an even step
    /// after each exhibition, reaching it after the next to last one, so the final camp recruitment round can fund him.
    static func campAskFall(exhibitionsPlayed: Int) -> Double {
        min(1, Double(max(0, exhibitionsPlayed)) / Double(max(1, MedicalCalendar.exhibitions - 1)))
    }

    /// The share of his own estimate an agent asks for after `stage` periods without a contract.
    static func askShare(stage: Int) -> Double {
        0.91 - Double(min(stage, seasonOpeningStage)) * 0.07
    }

    func acceptanceTarget(for value: Valuation) -> Double {
        let unsigned = phase == .season ? value.seasonAsk : nil
        let stage = max(askStage, unsigned?.round ?? 0)
        var target = Double(value.estimate) * Self.askShare(stage: stage)
        let backup = Double(Self.backupPay)
        // In camp the ask falls in even dollar steps from the camp ask to backup pay, never rising to it (#410).
        if phase == .camp, let fall = value.campAskFall, target > backup { target -= (target - backup) * fall }
        // Camp ends with every unsigned veteran at backup pay at most.
        if let unsigned, unsigned.round >= Self.campStage { target = min(target, backup) }
        let minimum = Double(Self.minimumSalary)
        guard let unsigned, target > minimum else { return target }
        // A veteran unsigned since spring opens the season where the spring rounds, draft and camp left his ask. A player
        // released at camp keeps where camp left his ask, and one released in season his fresh ask. Each lowers it by the
        // same amount every week from that start, so the minimum salary meets it by the final regular-season week (#197).
        // Each spring starts a fresh ask.
        let span = max(1, Self.finalRegularWeek - unsigned.fromWeek)
        let elapsed = Double(min(max(0, unsigned.week - unsigned.fromWeek), span)) / Double(span)
        return target - (target - minimum) * elapsed
    }
    public var phase: LeaguePhase = .season
    public let cap: Int
    /// The closed year's unused room, available only in the current ledger year.
    public private(set) var capRollover: CapRollover?
    public var contracts: [Int: Deal]
    public var extensions: [Int: Deal] = [:]
    public internal(set) var fifthYearDecisions: [Int: FifthYearDecision]?
    var fifthYearRivalReviewYear: Int?
    public var renewedDuringRetention: Set<Int>?
    public var dead: [Int: [Int]] = [:]
    var bonusProration: [Int: BonusProration]?
    public internal(set) var developmentalPayEarned: [Int: Int]?
    var activePayroll: ActivePayroll?
    var lastRosterSeason: FiledRosterSeason?
    var activeDepartures: [Int: Set<Int>]?
    var signedPracticeClubs: [Int: Set<Int>]?
    var priorPracticeReceipts: PracticeContractReceipts?
    var recordedFromOpening: Bool?
    public var freeAgents: [Athlete] = []
    public var rights: [Int: Int] = [:]
    public var tagged: Set<Int> = []
    public var round = 0
    var unsignedSpringMarket: UnsignedSpringMarket?
    var releasedFreeAgents: ReleasedFreeAgents?
    var offseasonDepartures: OffseasonDepartures?
    /// The spring's compensatory free agents (#275). Older saves have none.
    var compensatory: CompensatoryLedger?
    public var offers: [MarketOffer] = []
    public var news: [String] = []
    @MarketTransactionHistory public var transactionSeasons: [Int: [LeagueTransaction]]? = nil

    public var transactionYears: Set<Int> { _transactionSeasons.years }
    public func transactions(in year: Int) -> [LeagueTransaction]? { _transactionSeasons.entries(in: year) }
    public func transactionCount(in year: Int) -> Int { _transactionSeasons.count(in: year) }

    mutating func fileTransactions(before year: Int) { _transactionSeasons.fileYears(before: year) }

    mutating func removeTransactionYears(_ years: Set<Int>) -> (inline: [Int: [LeagueTransaction]], filed: [Int: FiledTransactionYear]) {
        _transactionSeasons.removeYears(years)
    }

    mutating func restoreTransactionYears(_ inline: [Int: [LeagueTransaction]], filed: [Int: FiledTransactionYear]) {
        _transactionSeasons.restore(inline, filed: filed)
    }
    var newsYear, newsWeek: Int?
    public var lastSeason: [Int: PlayerLine] = [:]
    var trainingThisSeason: TrainingAttendance?
    var lastTrainingSeason: TrainingAttendance?
    public var comparables: [String: SalaryComparable]?
    public var taggedPlayers: [Int: Int]?
    /// The expiring deal a franchise tag replaced this spring, by player, so the tag can be withdrawn (#545).
    /// Older saves have none.
    var tagReplaced: [Int: Deal]?
    public var frozenTagPrices: [String: Int]?
    /// The closed league years that price the franchise tag, oldest first, at most five. Older saves have none.
    public var tagSalaryYears: [TagSalaryYear]?
    /// Closer looks filed by every club (#193). Older saves have none.
    public var closerLooks: [CloserLook]?
    public var reserves: ReserveLists?
    public var signings: [Int: SigningReport]?
    public var lastBiddingRound: SpringBiddingRound?
    public var counters: [Int: AgentCounter]?
    /// The agents' answers to the GM's free agent offers this league year (#468). Older saves have none.
    public internal(set) var offerAnswers: [OfferAnswer]?
    /// This summer's camp holdouts (#272). Older saves have none.
    var holdouts: CampHoldouts?
    var lastUpgradeReviewYear, lastUpgradeReviewWeek: Int?

    mutating func recordTrainingWeek(year: Int, clubs: [GameClub]) {
        if trainingThisSeason?.year != year { trainingThisSeason = TrainingAttendance(year: year) }
        trainingThisSeason?.record(freeAgents, waivers: reserves?.waivers ?? [])
        for club in clubs {
            trainingThisSeason?.recordPractices(for: club, practiceSquad: reserves?.practice[club.id] ?? [])
        }
    }

    init(clubs: [GameClub], random: inout RandomSource) {
        cap = Self.standardCap
        activePayroll = ActivePayroll()
        contracts = [:]
        for club in clubs {
            var prices: [Int] = []
            for p in club.players {
                let value = pow(max(0.11, (Double(p.grade) - 42) / 34), 2.4)
                prices.append(max(800, Int(Double(p.position.starterSalary) * value * (0.64 + 0.43 * random.unit()))))
            }
            let target = Double(cap) * (0.72 + 0.23 * random.unit())
            let factor = target / Double(prices.reduce(0, +))
            for (p, price) in zip(club.players, prices) {
                let salary = max(750, Int(Double(price) * factor / 50) * 50)
                let term = random.integer(1...4)
                contracts[p.id] = try! Deal(annual: salary, years: term, guaranteed: salary * term / 3, shape: .even)
            }
        }
        var usedNames = Set(clubs.flatMap { $0.players.map(\.name) })
        for index in 0..<70 {
            let position = Position.allCases[index % Position.allCases.count]
            let age = random.integer(22...34)
            let level = Double(random.integer(47...75))
            freeAgents.append(RosterFactory.athlete(id: 4_000 + index, position: position, age: age, level: level,
                                                    random: &random, usedNames: &usedNames))
        }
        // The opening league can call in more kickers than the general free-agent rotation supplies.
        // Keep their draws independent so existing clubs, free agents and the draft keep their original seed.
        var specialistPool = RandomSource(seed: random.state ^ 0x2e95_f1c4_5a08_7bd3)
        for index in 0..<8 {
            let age = specialistPool.integer(22...34)
            let level = Double(specialistPool.integer(47...75))
            freeAgents.append(RosterFactory.athlete(id: 4_070 + index, position: .k, age: age, level: level,
                                                    random: &specialistPool, usedNames: &usedNames))
        }
    }

    public func adjustedCap(for club: Int, year: Int = 0) -> Int {
        cap + (year == 0 ? capRollover?.amount(for: club) ?? 0 : 0)
    }

    public func capRoom(for club: GameClub, year: Int = 0) -> Int {
        adjustedCap(for: club.id, year: year) - committed(club, year: year)
    }

    mutating func closeCapYear(_ year: Int, clubs: [GameClub]) {
        guard capRollover?.fromYear != year else { return }
        let unused = Dictionary(uniqueKeysWithValues: clubs.map { ($0.id, max(0, capRoom(for: $0))) })
        capRollover = CapRollover(fromYear: year, clubAmounts: unused)
    }

    /// `everyContract` counts each camp contract in full, for arithmetic that removes players one at a time.
    public func committed(_ club: GameClub, year: Int = 0, everyContract: Bool = false) -> Int {
        let charges = dead[club.id] ?? []
        let deadCap = charges.indices.contains(year) ? charges[year] : 0
        let retained = (reserves?.practice[club.id] ?? []) + (reserves?.injured[club.id] ?? [])
        let earned = year == 0 ? (developmentalPayEarned?[club.id] ?? 0) : 0
        let activeEarned = year == 0 ? (activePayroll?.total(for: club.id) ?? 0) : 0
        func number(_ p: Athlete) -> Int {
            let term = contracts[p.id]?.salaries ?? []
            if term.indices.contains(year) { return term[year] }
            let extensionYear = year - term.count
            let later = extensions[p.id]?.salaries ?? []
            return later.indices.contains(extensionYear) ? later[extensionYear] : 0
        }
        let active = club.players.map(number)
        return deadCap + earned + activeEarned + scheduledBonuses(for: club.id, year: year)
            + (everyContract ? active.reduce(0, +) : campCapNumbers(active)) + retained.reduce(0) { $0 + number($1) }
    }

    func expiringPlayers(on team: GameClub) -> [Athlete] {
        team.players.filter { rights[$0.id] == team.id }
    }

    public func retentionReview(for team: GameClub) -> RetentionReview {
        let players = expiringPlayers(on: team).sorted {
            let first = lastSeason[$0.id]?.snaps ?? 0, second = lastSeason[$1.id]?.snaps ?? 0
            if first != second { return first > second }
            if $0.name != $1.name { return $0.name < $1.name }
            return $0.id < $1.id
        }
        var tag = tagged.contains(team.id) ? "Used" : "Available"
        if let id = taggedPlayers?[team.id], let player = team.players.first(where: { $0.id == id }) {
            tag = "Used on \(player.name)"
        }
        return RetentionReview(players: players, tagStatus: tag)
    }

    public func contractLabel(for player: Int, currentTerms: String) -> String {
        var terms = currentTerms
        if let option = fifthYearDecisions?[player], option.outcome == .exercised,
           contracts[player]?.fifthYearDraftClass != nil {
            terms += "\n\(option.optionYear) fifth-year option"
        }
        if let next = extensions[player] { terms += "\n+ \(next.years) yr extension" }
        return terms
    }

    public func canExtend(_ playerID: Int) -> Bool {
        // A holdout's club can tear up his deal for a new one during camp (#272).
        if isHoldingOut(playerID) { return contracts[playerID] != nil }
        return extensionClosure(for: playerID) == nil
    }

    /// Why the league's calendar or the player's contract keeps extension talks closed, or nil when they are open.
    /// Talks run from the new league year through the season, with any number of years left on the deal (#539).
    /// `Career.extensionStatus(for:)` adds the wait on a rookie contract.
    func extensionClosure(for playerID: Int) -> ExtensionStatus.Closure? {
        if isHoldingOut(playerID) { return contracts[playerID] == nil ? .notUnderContract : nil }
        guard contracts[playerID] != nil else { return .notUnderContract }
        if phase == .review { return .leagueYearClosed }
        if extensions[playerID] != nil { return .alreadyExtended }
        if renewedDuringRetention?.contains(playerID) == true { return .newContractThisYear }
        return nil
    }

    /// The average of the five largest cap numbers at each position in the current league year.
    func tagSalaryAverages(clubs: [GameClub]) -> [String: Int] {
        var signed = clubs.flatMap(\.players)
        if let reserves {
            signed += reserves.injured.values.flatMap { $0 }
            signed += reserves.practice.values.flatMap { $0 }
        }
        // A franchise tender is priced from these contracts, so an earlier tender cannot set the next one.
        // Saves without tag marks count every contract as an ordinary deal.
        let tenders = Set(taggedPlayers?.values.map { $0 } ?? [])
        signed.removeAll { tenders.contains($0.id) }
        let groups = Dictionary(grouping: signed, by: { $0.position.rawValue })
        return groups.mapValues { players in
            let top = players.compactMap { player in
                contracts[player.id]?.tagCapNumber.map { $0 + scheduledBonus(for: player.id) }
            }.sorted(by: >).prefix(5)
            return top.reduce(0, +) / max(1, top.count)
        }
    }

    /// File the league year that just ended and price the next franchise tenders, as the NFL's non-exclusive tag does:
    /// each year's top-five cap numbers as a share of that year's cap, averaged over the last five league years and
    /// applied to the current cap. A career that has closed fewer than five years averages the years it has recorded.
    mutating func closeTagSalaryYear(_ year: Int, clubs: [GameClub]) -> [String: Int] {
        var years = (tagSalaryYears ?? []).filter { $0.year < year }
        years.append(TagSalaryYear(year: year, cap: cap, averages: tagSalaryAverages(clubs: clubs)))
        years = Array(years.suffix(5))
        tagSalaryYears = years
        return Self.tagPrices(from: years, cap: cap)
    }

    static func tagPrices(from years: [TagSalaryYear], cap: Int) -> [String: Int] {
        let positions = Set(years.flatMap { $0.averages.keys })
        return Dictionary(uniqueKeysWithValues: positions.map { position in
            let shares = years.compactMap { year in
                year.averages[position].map { Double($0) / Double(max(1, year.cap)) }
            }
            let share = shares.reduce(0, +) / Double(max(1, shares.count))
            return (position, Int((share * Double(cap)).rounded()))
        })
    }

    public func tagPrice(_ p: Athlete, clubs: [GameClub]) -> Int {
        let average = frozenTagPrices?[p.position.rawValue] ?? tagSalaryAverages(clubs: clubs)[p.position.rawValue] ?? 0
        return max(750, average, (contracts[p.id]?.regularMarketAnnual ?? 750) * 120 / 100)
    }

    mutating func appendNews(_ text: String, clubs: [Int]? = nil, players: [Int]? = nil, waiver: WaiverNotice? = nil,
                             headline: LeagueHeadline.Kind? = nil, figures: TransactionFigures? = nil) {
        if waiver == nil || phase != .season {
            news.append(text)
            if news.count > 100 { news.removeFirst(news.count - 100) }
        }
        if let year = newsYear {
            let entry = LeagueTransaction(phase: phase, week: newsWeek ?? 1, summary: text,
                                          clubIDs: clubs, playerIDs: players, waiver: waiver, headline: headline,
                                          figures: figures)
            _transactionSeasons.append(entry, to: year)
        }
    }

    /// What releasing this deal would charge in each league year from now. `offset` places an agreed extension after
    /// the current contract.
    static func releaseCharges(of deal: Deal, offset: Int = 0) -> [Int] {
        var charges = Array(repeating: 0, count: offset) + deal.releaseCharges
        if offset > 0 && deal.remainingProration > 0 {
            // An agreed extension's bonus was paid when it was signed, so it speeds up onto this year's cap too.
            charges[offset] -= deal.remainingProration
            charges[0] += deal.remainingProration
        }
        return charges
    }

    /// Everything releasing this player would charge in each league year: his contract and any agreed extension,
    /// whose unpaid signing bonus also comes due now (#349).
    func releaseCharges(for player: Int) -> [Int] {
        let contract = contracts[player]
        var charges = contract?.releaseCharges ?? []
        if let agreed = extensions[player] {
            let later = Self.releaseCharges(of: agreed, offset: contract?.years ?? 0)
            while charges.count < later.count { charges.append(0) }
            for year in later.indices { charges[year] += later[year] }
        }
        return charges
    }

    mutating func chargeRelease(_ deal: Deal, club: Int, offset: Int = 0) {
        var amounts = dead[club] ?? []
        let charges = Self.releaseCharges(of: deal, offset: offset)
        while amounts.count < charges.count { amounts.append(0) }
        for year in charges.indices { amounts[year] += charges[year] }
        dead[club] = amounts
    }

    /// A retirement leaves only the signing bonus the club has not yet charged, on the contract and on any agreed
    /// extension, and all of it comes due this league year. Unpaid salary is never owed, guaranteed or not (#567).
    mutating func chargeRetirement(_ deal: Deal?, agreed: Deal?, club: Int) {
        let bonus = (deal?.remainingProration ?? 0) + (agreed?.remainingProration ?? 0)
        guard bonus > 0 else { return }
        if dead[club]?.isEmpty != false { dead[club] = [0] }
        dead[club]?[0] += bonus
    }

    /// After the spring market a released player's ask starts from where it stood when he left: the camp ask for a camp
    /// cut, which falls from week one, or the fresh in-season ask, which falls from the week of his release.
    mutating func noteRelease(_ id: Int) {
        guard phase == .season || phase == .camp, let season = newsYear else { return }
        if releasedFreeAgents?.year != season { releasedFreeAgents = ReleasedFreeAgents(year: season, players: [:]) }
        let stage = askStage
        releasedFreeAgents?.players[id] = ReleaseAsk(week: phase == .season ? max(1, newsWeek ?? 1) : 1, round: stage)
    }

    /// A club keeps its true read of a player it lets go in the offseason until the next season starts (#239).
    mutating func noteOffseasonDeparture(_ id: Int, from club: Int) {
        guard phase.preparesNextSeason, let season = newsYear else { return }
        if offseasonDepartures?.year != season { offseasonDepartures = OffseasonDepartures(year: season, playersByClub: [:]) }
        offseasonDepartures?.playersByClub[club, default: []].insert(id)
    }

    func checkActiveRelease(_ player: Int, from club: GameClub, capCheckedWithTrade: Bool = false,
                            availableRoom: Int? = nil) throws {
        guard contracts[player] != nil else { throw DealError.notEligible }
        guard [.season,.retention,.freeAgency,.camp].contains(phase) else { throw DealError.wrongPhase }
        guard phase != .season || club.players.count > 22 else { throw DealError.notEligible }
        if !capCheckedWithTrade {
            let savings = releaseSavings(for: player)
            if savings < 0 && (availableRoom ?? capRoom(for: club)) + savings < 0 { throw DealError.overCap }
        }
    }

    mutating func recordRelease(_ player: Athlete, from club: GameClub) {
        recordActiveDeparture(player.id, from: club.id)
        unsignedSpringMarket?.players.remove(player.id)
        noteRelease(player.id)
        noteOffseasonDeparture(player.id, from: club.id)
        noteCompensatoryRelease(player.id, from: club.id)
        let owed = releaseCharges(for: player.id).reduce(0, +)
            + (bonusProration?[player.id].map { $0.club == club.id ? $0.remaining : 0 } ?? 0)
        let contract = contracts.removeValue(forKey: player.id)
        let agreed = extensions.removeValue(forKey: player.id)
        accelerateBonus(for: player.id, from: club.id)
        rights[player.id] = nil
        if let contract { chargeRelease(contract, club: club.id) }
        if let agreed { chargeRelease(agreed, club: club.id, offset: contract?.years ?? 0) }
        if let contract, player.age <= 25, contract.years > 0 {
            if reserves == nil { reserves = ReserveLists() }
            reserves?.waivers.append(WaiverPlayer(athlete: player, formerClub: club.id, contract: contract, agreedExtension: agreed, claims: []))
        } else { freeAgents.append(player) }
        appendNews("\(club.name) released \(player.name).", clubs: [club.id], players: [player.id],
                   figures: TransactionFigures(dead: owed))
    }
}

public extension Career {
    /// Older files saved only the final bidding report. Carry terms forward for an
    /// unsigned player named in that report if subsequent transaction records are quiet.
    internal mutating func restoreUnsignedSpringMarket() {
        guard var ledger = market, ledger.unsignedSpringMarket == nil,
              [.camp, .season, .draft].contains(ledger.phase), let report = ledger.lastBiddingRound,
              report.year == (ledger.phase == .season ? year : year + 1) else { return }
        let available = Set(ledger.freeAgents.map(\.id))
        let later = (ledger.transactions(in: report.year) ?? []).filter {
            [.draft, .camp, .season].contains($0.phase)
        }
        let changed = Set(later.flatMap { $0.playerIDs ?? [] })
        let observed = report.entries.filter { $0.signing == nil && $0.bid != nil }.map(\.id)
        ledger.unsignedSpringMarket = UnsignedSpringMarket(year: report.year, round: report.number + 1,
            players: available.intersection(observed).subtracting(changed))
        market = ledger
    }

    /// Reserve a legal opening roster and rookie pool before committing guaranteed money.
    /// A club cannot finance its draft by assuming it can release fully guaranteed veterans.
    func signingRoom(_ ledger: LeagueMarket, club: GameClub, signing position: Position, offset: Int = 0) -> Int {
        let ranks = club.players.filter { p in
            let remaining = ledger.contracts[p.id]?.years ?? 0
            let future = ledger.extensions[p.id]?.years ?? 0
            return remaining + future > offset
        }
        var counts = Dictionary(grouping: ranks, by: \.position).mapValues(\.count)
        counts[position, default: 0] += 1
        let positionVacancies = Position.allCases.reduce(0) { $0 + max(0, $1.minimumRosterDepth - counts[$1, default: 0]) }
        let payrollYear = year + (ledger.phase.preparesNextSeason ? 1 : 0) + offset
        let nextDraft = year + (ledger.phase == .camp ? 2 : 1)
        let earliestClass = max(nextDraft, payrollYear - RookieScale.years + 1)
        var rookieCount = 0, pool = 0
        if earliestClass <= payrollYear {
            let classes = earliestClass...payrollYear
            var pricedClass: Int?
            if let board = draft, classes.contains(board.year), !board.order.isEmpty {
                pricedClass = board.year
                for i in board.order.indices.dropFirst(board.cursor) where board.order[i].owner == club.id {
                    rookieCount += 1
                    pool += board.quote(at: i).annual
                }
            }
            for pick in pickRights ?? [] where pick.owner == club.id && classes.contains(pick.year) && pick.year != pricedClass {
                rookieCount += 1
                let slot = draft?.settledSlot(for: pick) ?? ((pick.round - 1) * 32 + 1)
                pool += RookieScale.annual(slot: slot, cap: ledger.cap)
            }
        }
        let openSeats = 53 - ranks.count - 1 - rookieCount
        let minimum = ledger.phase == .season && offset == 0 && (2...18).contains(week) ? 750 - 750 * (week - 1) / 18 : 750
        let replacements = max(openSeats, positionVacancies) * minimum
        let room = ledger.capRoom(for: club, year: offset) - replacements - pool
        // A rival's cap reserve (#348) shapes its spring plans and its camp roster, never a spring deal: a veteran it wants
        // still signs. In season the reserve stays out of reach except for a lost starter, and a minimum deal always fits.
        guard !ledger.phase.preparesNextSeason else { return room }
        return room - min(rivalCapCushion(for: club, signing: position, in: ledger), max(0, room - minimum))
    }

    /// Cap room a club keeps through the rest of the current draft: its committed pay, the rookies it signs with the
    /// selections it would hold (order indices still to come), and the 53-man floor filled at the minimum salary (#265).
    func draftPoolRoom(_ ledger: LeagueMarket, club: GameClub, holding picks: [Int]) -> Int {
        guard let board = draft else { return Int.max }
        let ranks = club.players.filter { (ledger.contracts[$0.id]?.years ?? 0) + (ledger.extensions[$0.id]?.years ?? 0) > 0 }
        let counts = Dictionary(grouping: ranks, by: \.position).mapValues(\.count)
        let positionVacancies = Position.allCases.reduce(0) { $0 + max(0, $1.minimumRosterDepth - counts[$1, default: 0]) }
        let pool = picks.reduce(0) { $0 + board.quote(at: $1).annual }
        let openSeats = 53 - ranks.count - picks.count
        return ledger.capRoom(for: club) - max(openSeats, positionVacancies) * 750 - pool
    }

    /// What camp cuts could still save: each player's salary less his release charge and the minimum-salary player who
    /// would take his seat (#265). Camp can field a legal roster while the draft room plus these savings stays above zero.
    func campCutSavings(_ ledger: LeagueMarket, club: GameClub) -> Int {
        club.players.reduce(0) { sum, p in
            guard let current = ledger.contracts[p.id] else { return sum }
            return sum + max(0, (current.salaries.first ?? 0) - (current.releaseCharges.first ?? 0) - 750)
        }
    }

    /// The order indices this club still holds in the current draft.
    func remainingDraftSelections(of club: Int) -> [Int] {
        guard let board = draft else { return [] }
        return board.order.indices.dropFirst(board.cursor).filter { board.order[$0].owner == club }
    }

    mutating func prepareManagement() {
        if market == nil {
            market = LeagueMarket(clubs: clubs, random: &random)
            if seasonEnded { market?.phase = .review }
        }
        recoverPracticeContracts(for: market?.phase == .season ? year - 1 : year)
        if market?.comparables == nil { updateComparables() }
        if market?.newsYear == nil {
            let offseason = market?.phase != .season && market?.phase != .review
            market?.newsYear = offseason ? year + 1 : year
            market?.newsWeek = week
        }
        if draft == nil {
            draft = DraftOffice(year: year + 1, random: &random)
            assignCeilings()
        }
        if seasonEnded { recordFinalDraftSlots() }
        if draft?.board.first?.publicRank == nil { draft?.rankPublicBoard() }
        if staffOffice == nil {
            staffOffice = StaffOffice(clubs: clubs, offices: offices, random: &random)
            let season = year, seed = leagueSeed
            staffOffice?.fileAges(year: season, leagueSeed: seed)
            for id in clubs.indices { refreshScheme(id) }
        }
        if pickRights == nil {
            pickRights = ((year + 1)...(year + 3)).flatMap { season in
                (1...7).flatMap { round in
                    (0..<32).map { PickRight(year: season, round: round, original: $0, owner: $0) }
                }
            }
        }
        refreshTradeCalls()
    }

    internal func proScoutQuality(for position: Position, club: Int) -> Int {
        let director = staffMember(.scouting, club: club)
        return (director?.evaluation ?? 65) + (director?.specialty == position ? 8 : 0)
    }

    func freeAgentsByStaffGrade(for club: Int, at position: Position? = nil) -> [Athlete] {
        rankedFreeAgentReports(for: club, at: position, checkingCancellation: {}).map(\.player)
    }

    internal func rankedFreeAgentReports(for club: Int, at position: Position?,
                                         checkingCancellation: () throws -> Void)
        rethrows -> [(player: Athlete, report: ProScoutingReport)] {
        let pool = market?.freeAgents ?? []
        return try pool.compactMap { player -> (player: Athlete, report: ProScoutingReport)? in
            guard position == nil || player.position == position else { return nil }
            try checkingCancellation()
            return (player, proScoutingReport(for: player, observer: club))
        }.sorted { first, second in
            let firstSum = first.report.low + first.report.high, secondSum = second.report.low + second.report.high
            if firstSum != secondSum { return firstSum > secondSum }
            if first.report.low != second.report.low { return first.report.low > second.report.low }
            return first.player.id < second.player.id
        }
    }

    /// The rival shortlist uses the club's bid figures without preparing an offer report.
    internal func rivalExtensionValuation(of player: Athlete, for club: Int, ledger: LeagueMarket) -> Valuation {
        let roster = contractRoster(for: club, releasing: nil, extensionMarket: ledger, playerID: player.id)
        return contractAssessment(of: player, on: roster, extensionMarket: ledger, scout: club, includesReport: false)
    }

    func evaluation(of p: Athlete, for club: Int, releasing: Int? = nil, extensionMarket: LeagueMarket? = nil,
                    workload: Double? = nil) -> Valuation {
        contractAssessment(of: p, for: club, releasing: releasing, extensionMarket: extensionMarket, scout: club, workload: workload)
    }

    /// The agent's price of this job uses public film, signed comparables and actual roster competition.
    internal func agentEvaluation(of player: Athlete, for club: Int, releasing: Int? = nil, extensionMarket: LeagueMarket? = nil) -> Valuation {
        contractAssessment(of: player, for: club, releasing: releasing, extensionMarket: extensionMarket, scout: nil)
    }

    /// Reuse the club's opening-day roster while pricing the current pool of draft alternatives.
    internal func draftVeteranPrices(for club: Int) -> (Athlete) -> Int {
        let quote = numericalClubValuations(for: club)
        return { quote($0, nil).estimate }
    }

    /// A club's roster and peer reads stay fixed while it prices a pool of players.
    internal func numericalClubValuations(for club: Int) -> (Athlete, Double?) -> Valuation {
        let roster = contractRoster(for: club, releasing: nil, extensionMarket: nil, playerID: nil)
        let depth = Dictionary(grouping: roster.team.players, by: \.position)
        let grades = roster.team.players.reduce(into: [Int: Int]()) { grades, player in
            grades[player.id] = staffGrade(of: player, for: club)
        }
        return { player, workload in
            contractAssessment(of: player, on: roster, extensionMarket: nil, scout: club,
                               workload: workload, projectedDepth: depth[player.position] ?? [], includesReport: false,
                               depthRead: { grades[$0.id] ?? staffGrade(of: $0, for: club) })
        }
    }

    private struct ContractRoster {
        let team: GameClub
        let weeks: Int
        let recovery: Int
    }

    private func contractAssessment(of player: Athlete, for club: Int, releasing: Int?, extensionMarket: LeagueMarket?, scout: Int?,
                                    workload: Double? = nil) -> Valuation {
        let roster = contractRoster(for: club, releasing: releasing, extensionMarket: extensionMarket, playerID: player.id)
        return contractAssessment(of: player, on: roster, extensionMarket: extensionMarket, scout: scout, workload: workload)
    }

    private func contractRoster(for club: Int, releasing: Int?, extensionMarket: LeagueMarket?, playerID: Int?) -> ContractRoster {
        var team = clubs[club].includingInjuredReserve(market?.reserves) { staffGrade(of: $0, for: club) }
        if let releasing { team.players.removeAll { $0.id == releasing } }
        var weeks = market?.phase == .season ? max(1, (week > 18 ? 23 : 19) - week) : 18
        var contractOffset = 0
        if let ledger = extensionMarket, let playerID {
            let replacesTag = (ledger.phase == .retention && ledger.taggedPlayers?[club] == playerID) || ledger.isHoldingOut(playerID)
            let offset = replacesTag ? 0 : (ledger.contracts[playerID]?.years ?? 0)
            team.players.removeAll { player in
                let signed = (ledger.contracts[player.id]?.years ?? 0) + (ledger.extensions[player.id]?.years ?? 0)
                return player.id != playerID && signed <= offset
            }
            contractOffset = offset
            if offset > 0 { weeks = 18 }
        }
        let recovery = MedicalCalendar.beforeContract(phase: market?.phase ?? .season, week: week,
                                                     played: completedPreseasonGames, offset: contractOffset)
        if recovery > 0 {
            for i in team.players.indices where team.players[i].weeksOut > 0 {
                team.players[i].weeksOut = max(0, team.players[i].weeksOut - recovery)
            }
        }
        return ContractRoster(team: team, weeks: weeks, recovery: recovery)
    }

    private func contractAssessment(of p: Athlete, on roster: ContractRoster, extensionMarket: LeagueMarket?, scout: Int?,
                                    workload: Double? = nil, projectedDepth: [Athlete]? = nil, includesReport: Bool = true,
                                    depthRead: ((Athlete) -> Int)? = nil) -> Valuation {
        let team = roster.team
        let weeks = roster.weeks
        var atStart = p
        if roster.recovery > 0 {
            atStart.weeksOut = max(0, p.weeksOut - roster.recovery)
        }
        let evidence = recentContractFilm(p.id)
        let read = personnelRead(of: p, by: scout)
        let lastFullSeason = market?.phase == .season || market?.phase == .review ? year - 1 : year
        let priorFilm = priorSeasons(p.id)
        let hasDesignedRuns = p.position == .qb && (evidence.rushUsage?.runs[.optionKeep] != nil ||
            priorFilm.suffix(3).contains { $0.line.rushUsage?.runs[.optionKeep] != nil })
        let running = hasDesignedRuns ? QuarterbackRunContext(passer: atStart, club: team, film: recentContractFilm) : nil
        let value = Evaluation.value(atStart, to: team, line: evidence, cap: market?.cap ?? LeagueMarket.standardCap,
                                     projectedDepth: projectedDepth, priorSeasons: priorFilm,
                                     includesEvidence: includesReport, lastFullSeason: lastFullSeason, weeksRemaining: weeks,
                                     quarterbackRuns: running, assessedGrade: read.grade,
                                     depthObserver: scout ?? Evaluation.independentObserver, workload: workload,
                                     skillRead: read.skills,
                                     outlookClub: includesReport && [.wr, .te].contains(p.position) ? passingView(of: team, for: scout) : nil,
                                     includesReceivingOutlook: includesReport,
                                     depthRead: depthRead ?? { overallRead(of: $0, by: scout) },
                                     filmBaseline: filmBaseline(for: p.position))
        if let m = market, extensionMarket == nil, isFirstRookieContract(p, market: m),
           let offer = RookieScale.undraftedOffer(for: value) {
            return Valuation(estimate: offer.originalAnnual, projectedGrade: value.projectedGrade,
                             expectedRole: value.expectedRole, fit: value.fit, evidence: "Undrafted rookie pay scale.",
                             receiving: value.receiving, undraftedOffer: offer)
        }
        let history = (medicalArchive.records(for: p.id) ?? []).filter { $0.year >= year - 2 && $0.expectedWeeks > 0 }
        // A single short absence carries little information. Repeated, substantial absences
        // temper the projected salary even after the player returns to full availability.
        let missed = history.reduce(0) { $0 + $1.weeksForValuation }
        let durability = history.count >= 2 ? 1.0 - min(0.12, Double(max(0, missed - 6)) * 0.007) : 1
        let asking = max(750, Int(Double(value.estimate) * durability / 50) * 50)
        var notes = ""
        if includesReport {
            let health = history.isEmpty ? "" : " The medical file lists \(history.count) injury \(history.count == 1 ? "absence" : "absences") in three seasons."
            let period = contractFilmPeriod(p.id).map { $0 + " · " } ?? ""
            notes = period + value.evidence + health
            let previousWork = market?.lastTrainingSeason?.note(for: p.id)
            let currentWork = market?.trainingThisSeason?.note(for: p.id)
            if previousWork != nil || currentWork != nil {
                if let previousWork { notes += " " + previousWork }
                if let currentWork { notes += " " + currentWork }
                if (statistics[p.id]?.snaps ?? 0) == 0 {
                    if let last = filedSeasons(for: p.id)?.last(where: { $0.line.snaps > 0 }) {
                        if last.year != value.earlierFilmYear { notes += " Most recent game snaps on file came in \(last.year)." }
                    } else if evidence.snaps == 0 {
                        notes += " No regular-season snaps on file."
                    }
                }
            }
        }
        let carried = market?.unsignedSpringMarket, released = market?.releasedFreeAgents
        let unsigned = market?.phase == .season && extensionMarket == nil && market?.contracts[p.id] == nil
        let springRound = unsigned && carried?.year == year && carried?.players.contains(p.id) == true ? carried?.round : nil
        let release = unsigned && springRound == nil && released?.year == year ? released?.players[p.id] : nil
        let seasonAsk = springRound.map { _ in SeasonAsk(round: LeagueMarket.seasonOpeningStage, fromWeek: 1, week: week) }
            ?? release.map { SeasonAsk(round: $0.round, fromWeek: $0.week, week: week) }
        let reference = market?.comparablePay(for: atStart, value: value, durability: durability)
        if includesReport, let reference { notes += " Based on \(reference.deals) comparable deals." }
        let job = ReturnJobValue.assess(atStart, club: team, film: evidence, weeks: weeks, filmFor: recentContractFilm) {
            overallRead(of: $0, by: scout)
        }
        let extra = job?.annual(cap: market?.cap ?? LeagueMarket.standardCap, durability: durability) ?? 0
        if includesReport, extra > 0, let job { notes += " Projected return job · " + job.label + "." }
        let estimate = (reference?.pay ?? asking) + extra
        var priced = Valuation(estimate: estimate, projectedGrade: value.projectedGrade, expectedRole: value.expectedRole,
                               fit: value.fit, evidence: notes, earlierFilmYear: value.earlierFilmYear, receiving: value.receiving,
                               unsignedSpringRound: springRound, seasonAsk: seasonAsk,
                               returnJob: extra > 0 ? job : nil,
                               provingYear: unsigned ? seasonAsk != nil : extensionMarket == nil && market?.contracts[p.id] == nil
                                  && market?.phase.preparesNextSeason == true && (market?.askStage ?? 0) >= 2,
                               situation: includesReport ? contractSituation(of: p, club: team.id, estimate: estimate,
                                                                             expectedRole: value.expectedRole) : nil)
        if market?.phase == .camp, extensionMarket == nil, market?.contracts[p.id] == nil {
            priced.campAskFall = LeagueMarket.campAskFall(exhibitionsPlayed: completedPreseasonGames)
        }
        return priced
    }

    mutating func release(_ playerID: Int) throws {
        guard let id = userClub else { throw DealError.notEligible }
        try release(playerID, from: id)
    }

    internal mutating func release(_ playerID: Int, from id: Int, capCheckedWithTrade: Bool = false) throws {
        guard var m = market, let i = clubs[id].players.firstIndex(where: { $0.id == playerID }) else { throw DealError.notEligible }
        try m.checkActiveRelease(playerID, from: clubs[id], capCheckedWithTrade: capCheckedWithTrade)
        let player = clubs[id].players.remove(at: i)
        clubs[id].vacateReturns(playerID)
        m.recordRelease(player, from: clubs[id])
        market = m
    }

    private func extensionReservation(for player: Athlete, club: GameClub, value: Valuation, market: LeagueMarket)
        -> (target: Double, tender: Deal?) {
        let marketTarget = Evaluation.exclusiveReservation(for: player, club: club, value: value)
        guard market.phase == .retention, market.taggedPlayers?[club.id] == player.id,
              let tender = market.contracts[player.id] else { return (marketTarget, nil) }
        let keepTender = Evaluation.appeal(of: tender, to: player, club: club, value: value)
        return (max(marketTarget, keepTender), tender)
    }

    mutating func offerExtension(_ playerID: Int, deal: Deal) throws {
        guard let id = userClub, var m = market, let p = clubs[id].players.first(where: { $0.id == playerID }),
              let old = m.contracts[p.id] else { throw DealError.notEligible }
        let holdout = m.isHoldingOut(p.id)
        switch extensionStatus(for: p.id) {
        case .open: break
        case .closed(.leagueYearClosed): throw DealError.wrongPhase
        case .closed: throw DealError.notEligible
        }
        let replacesTag = m.phase == .retention && m.taggedPlayers?[id] == p.id
        guard try contractOutlook(for: p, club: id, deal: deal, extending: true).fitsCap else { throw DealError.overCap }
        let value = agentEvaluation(of: p, for: id, extensionMarket: market)
        let appeal = Evaluation.appeal(of: deal, to: p, club: clubs[id], value: value)
        let reservation = extensionReservation(for: p, club: clubs[id], value: value, market: m)
        guard appeal >= reservation.target else { throw NegotiationError.moreSecurity }
        if holdout {
            // The new deal replaces the one he held out over, from this season on.
            m.contracts[p.id] = deal
            m.holdouts?.players[p.id]?.ended = .extended
        } else if old.years == 0 || replacesTag {
            m.contracts[p.id] = deal
            m.rights[p.id] = nil
            if replacesTag { m.taggedPlayers?[id] = nil }
            if m.renewedDuringRetention == nil { m.renewedDuringRetention = [] }
            m.renewedDuringRetention?.insert(p.id)
        } else { m.extensions[p.id] = deal }
        m.counters?[p.id] = nil
        // An existing trade call priced the previous contract. The other club must make a new offer.
        tradeInbox?.removeAll { $0.wanted.players.contains(p.id) || $0.offered.players.contains(p.id) }
        let summary = holdout
            ? "\(p.name) ended his holdout with a \(deal.years)-year extension with \(clubs[id].name)."
            : "\(p.name) agreed to a \(deal.years)-year extension with \(clubs[id].name)."
        m.appendNews(summary, clubs: [id], players: [p.id],
                     headline: holdout ? .holdout : m.contractHeadline(for: deal), figures: TransactionFigures(deal: deal))
        market = m
    }

    func agentCounter(for playerID: Int, extending: Bool) -> AgentCounter? {
        guard let m = market, let counter = m.counters?[playerID], counter.club == userClub,
              counter.phase == m.phase, counter.year == year, counter.round == m.round,
              counter.extensionOffer == extending else { return nil }
        if extending {
            guard counter.week == week, clubs[counter.club].players.contains(where: { $0.id == playerID }) else { return nil }
        } else if !m.freeAgents.contains(where: { $0.id == playerID }) { return nil }
        if counter.week == week { return counter }
        // An in-season offer settles as the week turns, so its counter is dated to the week just played (#468).
        // It stands for the new week at the same annual terms, with this week's remaining pay.
        guard !extending, m.phase == .season, counter.week == week - 1, week <= 18,
              let terms = try? counter.terms.annualOffer.starting(in: week, guaranteeIsCash: false) else { return nil }
        return AgentCounter(club: counter.club, year: counter.year, week: week, round: counter.round, phase: counter.phase,
                            extensionOffer: false, terms: terms, reason: counter.reason, releasing: counter.releasing)
    }

    mutating func negotiateExtension(_ playerID: Int, deal: Deal) throws {
        do { try offerExtension(playerID, deal: deal) }
        catch NegotiationError.moreSecurity {
            guard let id = userClub, var m = market, let player = clubs[id].players.first(where: { $0.id == playerID }) else {
                throw DealError.notEligible
            }
            let value = agentEvaluation(of: player, for: id, extensionMarket: m)
            let reservation = extensionReservation(for: player, club: clubs[id], value: value, market: m)
            guard let counter = Evaluation.counter(to: deal, player: player, club: clubs[id], value: value,
                                                   target: reservation.target, cap: m.cap) else {
                throw NegotiationError.moreSecurity
            }
            let reason = reservation.tender.map {
                String(format: "He can keep his $%.2fM guaranteed franchise tender.", Double($0.guaranteed) / 1_000)
            } ?? counter.reason
            if m.counters == nil { m.counters = [:] }
            m.counters?[playerID] = AgentCounter(club: id, year: year, week: week, round: m.round, phase: m.phase,
                extensionOffer: true, terms: counter.terms, reason: reason)
            market = m
        }
    }

    func franchiseTagQuote(for player: Athlete) -> FranchiseTagQuote? {
        guard let id = userClub, let m = market, m.phase == .retention,
              m.rights[player.id] == id, !m.tagged.contains(id) else { return nil }
        let price = m.tagPrice(player, clubs: clubs)
        return FranchiseTagQuote(price: price, roomAfter: signingRoom(m, club: clubs[id], signing: player.position) - price)
    }

    /// The player the GM can still take his franchise tag off: tagged this spring, not yet extended, free agency
    /// not yet open.
    var withdrawableTag: Athlete? {
        guard let id = userClub, let m = market, m.phase == .retention, let tagged = m.taggedPlayers?[id],
              m.tagReplaced?[tagged] != nil, m.extensions[tagged] == nil,
              m.renewedDuringRetention?.contains(tagged) != true else { return nil }
        return clubs[id].players.first { $0.id == tagged }
    }

    /// Takes the franchise tag back before free agency opens (#545). The player returns to the club's expiring
    /// contracts and reaches the market unless he is re-signed. As in the NFL, the club's tag stays spent.
    mutating func withdrawTag() throws {
        guard let id = userClub, var m = market, let p = withdrawableTag, let expiring = m.tagReplaced?[p.id] else {
            throw DealError.notEligible
        }
        m.contracts[p.id] = expiring
        m.rights[p.id] = id
        m.taggedPlayers?[id] = nil
        m.tagReplaced?[p.id] = nil
        m.appendNews("\(clubs[id].name) withdrew its franchise tag from \(p.name).", clubs: [id], players: [p.id])
        market = m
    }

    mutating func useTag(on playerID: Int) throws {
        guard let id = userClub, var m = market, m.phase == .retention,
              m.rights[playerID] == id, let p = clubs[id].players.first(where: { $0.id == playerID }) else {
            throw DealError.notEligible
        }
        guard !m.tagged.contains(id) else { throw DealError.tagUsed }
        guard let quote = franchiseTagQuote(for: p) else { throw DealError.notEligible }
        guard quote.roomAfter >= 0 else { throw DealError.overCap }
        let price = quote.price
        if let expiring = m.contracts[p.id] { m.tagReplaced = (m.tagReplaced ?? [:]).merging([p.id: expiring]) { $1 } }
        m.contracts[p.id] = try Deal(annual: price, years: 1, guaranteed: price, shape: .even)
        m.rights[p.id] = nil
        m.tagged.insert(id)
        m.counters?[p.id] = nil
        if m.taggedPlayers == nil { m.taggedPlayers = [:] }
        m.taggedPlayers?[id] = p.id
        m.appendNews("\(clubs[id].name) used its franchise tag on \(p.name).", clubs: [id], players: [p.id])
        market = m
    }

    mutating func makeOffer(to playerID: Int, deal: Deal, fallback: Bool = false, releasing: Int? = nil) throws {
        guard let id = userClub, var m = market, let p = m.freeAgents.first(where: { $0.id == playerID }) else {
            throw DealError.notEligible
        }
        guard m.takesOffers else { throw DealError.wrongPhase }
        if let term = initialRookieTerm(for: p, club: id), term != deal.years { throw DealError.rookieTerm }
        let opening = try signingOpening(in: m, club: clubs[id], for: p, releasing: releasing)
        let deal = try deal.starting(in: regularSigningWeek, guaranteeIsCash: true)
        guard deal.fits(room: offerRoom(in: m, opening: opening, position: p.position, years: deal.years)) else { throw DealError.overCap }
        var offer = MarketOffer(playerID: playerID, clubID: id, deal: deal, fallbackAtPosition: fallback,
                                releasing: releasing, releaseTerms: ReleaseTerms(releasing, ledger: m))
        // Keep the report the bid was built on, whatever the staff learns afterwards (#193).
        offer.filedReport = [proScoutingReport(for: p, observer: id).film] + freeAgentTraitCall(for: p, observer: id).lines
            + closerLookLines(for: p, observer: id)
        if let i = m.offers.firstIndex(where: { $0.playerID == playerID && $0.clubID == id }) { m.offers[i] = offer }
        else { m.offers.append(offer) }
        m.counters?[playerID] = nil
        market = m
    }

    mutating func withdrawOffer(to playerID: Int) {
        let user = userClub
        market?.offers.removeAll { $0.playerID == playerID && $0.clubID == user }
    }

    mutating func prioritizeOffer(to playerID: Int) {
        guard let user = userClub, var ledger = market,
              let i = ledger.offers.firstIndex(where: { $0.playerID == playerID && $0.clubID == user }) else { return }
        let preferred = ledger.offers.remove(at: i)
        ledger.offers.insert(preferred, at: 0)
        market = ledger
    }

    /// The rivals' bidding plan for a round. Offseason bidders first study their largest planned guarantees,
    /// then plan again on what they learned (#193). The second plan replays the first plan's draws, so the
    /// looks add nothing to the shared random stream.
    internal mutating func rivalPlanAfterCloserLooks(in m: inout LeagueMarket, priority: [Athlete], user: Int?,
                                                     limit: Int) throws -> RivalMarketPlan {
        let planDraws = random
        let plan = try rivalMarketPlan(in: m, priority: priority, user: user, limit: limit)
        guard [.freeAgency, .camp].contains(m.phase), spendRivalCloserLooks(plan, user: user) else { return plan }
        m.closerLooks = market?.closerLooks
        random = planDraws
        return try rivalMarketPlan(in: m, priority: priority, user: user, limit: limit)
    }

    mutating func resolveMarketRound() throws {
        guard userClub != nil else { throw DealError.wrongPhase }
        try resolveMarketRound(settlingWaivers: true)
    }

    /// `roundBidders` is for a read on a copy (`rivalOfferCounts`): it receives the clubs whose cap-backed offers
    /// reached each player during the round, and the copy's market is left unsaved.
    internal mutating func resolveMarketRound(settlingWaivers: Bool, automaticCampRecruitment: Bool = false,
                                              roundBidders: (([Int: Set<Int>]) -> Void)? = nil) throws {
        guard market?.takesOffers == true else { throw DealError.wrongPhase }
        if settlingWaivers { settleWaivers() }
        let user = userClub
        guard var m = market, m.takesOffers else {
            throw DealError.wrongPhase
        }
        // Clubs do their own veteran shopping once the draft is over. While it runs, the only players in play are
        // the ones the GM has bid on, and a rival with a job for one of them can still answer his offer (#547).
        let draftWeek = m.phase == .draft
        if draftWeek && m.offers.isEmpty { return }
        let freeAgency = m.phase == .freeAgency
        let rookies = campRookieIDs(in: m)
        let exhibition = completedPreseasonGames + 1
        let recruiting = m.phase == .camp && remainingPreseasonGames > 0 && draft?.recruitedForExhibition != exhibition
        // A pending rookie bid settles with the GM's entire ordered offer list. Other offers keep their usual deadline.
        let requested = Set(m.offers.map(\.playerID))
        let holdOffers = automaticCampRecruitment && rookies.isDisjoint(with: requested)
        let pool = automaticCampRecruitment ? m.freeAgents.filter {
            rookies.contains($0.id) || (!holdOffers && requested.contains($0.id))
        } : draftWeek ? m.freeAgents.filter { requested.contains($0.id) } : m.freeAgents
        let priority = LeagueMarket.neutralListing(pool)
        let limit = m.phase == .season ? 53 : 90
        let regular = m.phase == .camp ? priority.filter { !rookies.contains($0.id) } : priority
        let plan = regular.isEmpty ? RivalMarketPlan() : try rivalPlanAfterCloserLooks(in: &m, priority: regular, user: user, limit: limit)
        var searches = plan.searches
        if recruiting {
            searches += campRookieSearches(in: m, players: priority.filter { rookies.contains($0.id) },
                                               user: user, limit: limit, exhibition: exhibition)
        }
        // An upgrade review can turn to a club's next choice after a bid fails, as spring and camp searches do.
        let reviewing = dueForUpgradeReview
        if reviewing {
            searches += try rivalReplacementSearches(in: m, priority: priority, user: user)
            m.lastUpgradeReviewYear = year
            m.lastUpgradeReviewWeek = week
        }
        let agents = Dictionary(uniqueKeysWithValues: priority.map { ($0.id, $0) })
        var userOffers = holdOffers ? [] : m.offers
        // Later passes can reach any candidate in a search, but players outside the bid lists never settle.
        var settlementCandidates = Set(userOffers.lazy.map(\.playerID))
        for search in searches {
            settlementCandidates.formUnion(search.candidates.lazy.map(\.playerID))
        }
        let rank = marketSettlementRank(settlementCandidates.compactMap { agents[$0] })
        var outcomes: [Int: BidOutcome] = [:]
        var interestedClubs: [Int: Int] = [:]
        var earlierResponses: [Int: BidOutcome] = [:]
        var personalResponses: [Int: String] = [:]
        var biddersByPlayer: [Int: Set<Int>] = [:]
        var answers: [Int: OfferAnswer] = [:]
        var signed = Set<Int>(), userFilled = Set<Position>()
        repeat {
            try RivalOfferForecast.checkCancellation()
            var bids = Dictionary(grouping: userOffers, by: \.playerID)
            var pursuers: [Int: [(search: Int, after: LostMarketBid?)]] = [:]
            // A spring club's offers in one pass settle against the same room. It sends its preferred offer first,
            // and an offer its room cannot fund beside the others waits for the next pass.
            var committed: [Int: [Int]] = [:]
            let order = freeAgency ? searches.indices.sorted { a, b in
                let first = searches[a], second = searches[b]
                if first.club != second.club { return first.club < second.club }
                return first.preference != second.preference ? first.preference > second.preference : a < b
            } : Array(searches.indices)
            for i in order where searches[i].active {
                let club = clubs[searches[i].club]
                // An in-season conversion is sized to one candidate and that candidate's roster opening.
                let onlyCurrent = m.phase == .season && searches[i].candidates.contains { $0.mayRestructure == true }
                while searches[i].active {
                    let next = searches[i].candidates[searches[i].cursor]
                    guard let player = agents[next.playerID],
                          let opening = try? signingOpening(in: m, club: club, for: player, releasing: next.releasing) else {
                        searches[i].cursor += 1
                        continue
                    }
                    var room = offerRoom(in: m, opening: opening, position: player.position, years: 4)
                    let pending = freeAgency ? committed[club.id, default: Array(repeating: 0, count: room.count)] : nil
                    if next.mayRestructure == true,
                       let payable = try? next.deal.starting(in: regularSigningWeek, guaranteeIsCash: false) {
                        let shortfall = payable.current - room[0] + (pending?.first ?? 0)
                        if let conversion = rivalSalaryConversion(for: club, signing: player.position, shortfall: shortfall, ledger: m) {
                            room[0] += conversion.quote.roomCreated
                        }
                    }
                    let cursor = searches[i].cursor
                    let made = searches[i].nextOffers(signed: signed, room: room, committed: pending,
                                                      signingWeek: regularSigningWeek, onlyCurrent: onlyCurrent) { offer, available in
                        // The club's own signing used the room behind this waiting offer (#51): keep the terms, move the timing.
                        guard let p = agents[offer.playerID],
                              let terms = try? signingOpening(in: m, club: club, for: p, releasing: offer.releasing),
                              let revised = Self.rescheduledTerms(offer.deal, for: p, club: terms.club,
                                  value: agentEvaluation(of: p, for: club.id, releasing: offer.releasing), room: available, ledger: m) else { return nil }
                        var moved = offer
                        moved.deal = revised
                        moved.negotiationNote = [offer.negotiationNote, Self.rescheduledOfferNote].compactMap { $0 }.joined(separator: " ")
                        return moved
                    }
                    for bid in made {
                        if freeAgency {
                            for (year, salary) in bid.offer.deal.salaries.enumerated() where year < room.count {
                                committed[club.id, default: Array(repeating: 0, count: room.count)][year] += salary
                            }
                        }
                        bids[bid.offer.playerID, default: []].append(bid.offer)
                        pursuers[bid.offer.playerID, default: []].append((i, bid.after))
                    }
                    if onlyCurrent, made.isEmpty, searches[i].cursor != cursor { continue }
                    break
                }
            }
            guard !bids.isEmpty else { break }
            let preferred = userOffers.map(\.playerID).filter { id in
                guard freeAgency, let player = agents[id], let offers = bids[id] else { return true }
                // A bid the player would consider can lead the GM's spending queue.
                // A rejected bid still gets a response at its normal place in the league's market.
                let review = assessMarketBids(offers, for: player, user: user, filled: userFilled, ledger: m)
                return AssessedMarketBid.acceptable(from: review.funded).contains { $0.offer.clubID == user }
            }
            let requested = Set(preferred)
            let remaining = bids.keys.filter { !requested.contains($0) }.sorted { rank[$0]! < rank[$1]! }
            userOffers = []
            for pid in preferred + remaining {
                guard let player = agents[pid], let offers = bids[pid] else { continue }
                let interested = pursuers[pid] ?? []
                var followups: [Int: (id: Int, note: String)] = [:]
                for bid in interested {
                    if let lost = bid.after, let first = agents[lost.player] {
                        let club = clubs[searches[bid.search].club]
                        followups[club.id] = (first.id, "\(club.name) turned to \(player.name) after \(first.name) signed with \(clubs[lost.destination].name).")
                    }
                }
                let choice = settleBids(offers, for: player, user: user, filled: userFilled,
                                        followups: followups, inquiries: plan.inquiries[pid] ?? [],
                                        earlierBidders: biddersByPlayer[pid] ?? [], personalResponses: &personalResponses,
                                        answers: &answers, ledger: &m)
                biddersByPlayer[pid, default: []].formUnion(choice.contenders)
                if let outcome = choice.userOutcome { outcomes[pid] = outcome }
                if let club = choice.interestedClub { interestedClubs[pid] = club }
                if let buyer = choice.winner {
                    signed.insert(pid)
                    if buyer == user { userFilled.insert(player.position) }
                    else if let prior = outcomes[pid], [.countered, .declined, .waiting].contains(prior) {
                        earlierResponses[pid] = prior
                        outcomes[pid] = .elsewhere
                    }
                }
                for bid in interested {
                    let i = bid.search
                    if choice.winner == searches[i].club { searches[i].openings -= 1 }
                    else if let buyer = choice.winner, choice.contenders.contains(searches[i].club) {
                        searches[i].lostBids.append((pid, buyer))
                    } else if let prior = bid.after { searches[i].lostBids.append(prior) }
                }
            }
        } while (freeAgency || recruiting || reviewing) && searches.contains(where: \.active)
        if let roundBidders {
            roundBidders(biddersByPlayer)
            return
        }
        m.freeAgents.removeAll { signed.contains($0.id) }
        m.unsignedSpringMarket?.players.subtract(signed)
        for id in signed { m.releasedFreeAgents?.players[id] = nil }
        if user != nil {
            // A player who turned the GM down and then signed with a rival in a later pass of this settlement.
            for (id, answer) in answers where answer.outcome != .elsewhere && answer.outcome != .signed && signed.contains(id) {
                if let signing = m.signings?[id] { answers[id] = offerAnswer(answer, thenSigned: signing) }
            }
            let order = Dictionary(m.offers.enumerated().map { ($1.playerID, $0) }, uniquingKeysWith: { first, _ in first })
            m.fileOfferAnswers(answers.values.sorted { (order[$0.id] ?? Int.max, $0.id) < (order[$1.id] ?? Int.max, $1.id) },
                               leagueYear: personnelYear)
        }
        if freeAgency {
            if let user {
                m.lastBiddingRound = SpringBiddingRound.capture(
                    m, year: m.newsYear ?? year + 1, user: user, agents: agents, signed: signed, outcomes: outcomes,
                    interestedClubs: interestedClubs, earlierResponses: earlierResponses, personalResponses: personalResponses
                ) { proScoutingReport(for: $0, observer: user).range }
            }
            m.round += 1
        }
        if !holdOffers { m.offers = [] }
        if recruiting { draft?.recruitedForExhibition = exhibition }
        market = m
    }

    /// Bids the GM has not placed first settle in the order of the independent public read agents price with.
    /// No club knows every free agent's true overall, so that rating cannot decide who reaches the cap room first.
    internal func marketSettlementRank(_ players: [Athlete]) -> [Int: Int] {
        let read = Dictionary(uniqueKeysWithValues: players.map {
            ($0.id, overallRead(of: $0, by: nil))
        })
        let ordered = players.sorted { read[$0.id]! == read[$1.id]! ? $0.id < $1.id : read[$0.id]! > read[$1.id]! }
        return Dictionary(uniqueKeysWithValues: ordered.enumerated().map { ($1.id, $0) })
    }

    private func betterStartingInquiry(for player: Athlete, than offer: MarketOffer, appeal: OfferAppeal,
                                       inquiries: [MarketOffer], ledger: LeagueMarket) -> Int? {
        // A conversation can fall through. Take the signed money unless the possible job is substantially better.
        let discount = ledger.round == 1 ? 0.75 : 0.65
        var best = appeal.total
        var interestedClub: Int?
        for inquiry in inquiries where inquiry.clubID != offer.clubID {
            let club = clubs[inquiry.clubID]
            guard let opening = try? signingOpening(in: ledger, club: club, for: player, releasing: nil),
                  inquiry.deal.fits(room: offerRoom(in: ledger, opening: opening, position: player.position, years: inquiry.deal.years)) else { continue }
            let value = evaluation(of: player, for: club.id)
            let depth = club.depth(at: player.position) + (ledger.reserves?.injured[club.id] ?? []).filter { $0.position == player.position }
            let starters = player.position.startingJobs(in: club.plan)
            let grades = depth.map { evaluation(of: $0, for: club.id).projectedGrade }.sorted(by: >)
            guard value.expectedRole >= 0.6, grades.count < starters || value.projectedGrade >= grades[starters - 1] + 5 else { continue }
            let personal = agentEvaluation(of: player, for: club.id)
            let possible = Evaluation.appeal(of: inquiry.deal, to: player, club: club, value: personal) * discount
            if possible > best { best = possible; interestedClub = club.id }
        }
        return interestedClub
    }

    private func assessMarketBids(_ offers: [MarketOffer], for p: Athlete, user: Int?, filled: Set<Position>,
                                  ledger m: LeagueMarket) -> (funded: [AssessedMarketBid], userOutcome: BidOutcome?) {
        var assessed: [AssessedMarketBid] = []
        var userOutcome: BidOutcome?
        for var offer in offers {
            let ours = offer.clubID == user
            if ours && offer.fallbackAtPosition == true && filled.contains(p.position) {
                userOutcome = .fallback
                continue
            }
            let club = clubs[offer.clubID]
            guard offer.releaseTerms == ReleaseTerms(offer.releasing, ledger: m),
                  let opening = try? signingOpening(in: m, club: club, for: p, releasing: offer.releasing) else {
                if ours { userOutcome = offer.releasing == nil ? .full : .replacementUnavailable }
                continue
            }
            let value = agentEvaluation(of: p, for: club.id, releasing: offer.releasing)
            guard let payable = try? offer.deal.starting(in: regularSigningWeek, guaranteeIsCash: ours) else {
                if ours { userOutcome = .cap }
                continue
            }
            let room = offerRoom(in: m, opening: opening, position: p.position, years: offer.deal.years)
            var conversion: RivalSalaryConversion?
            if payable.fits(room: room) {
                offer.deal = payable
            } else if !ours, offer.mayRestructure == true, payable.years == 1,
                      let plan = rivalSalaryConversion(for: club, signing: p.position, shortfall: payable.current - room[0], ledger: m) {
                offer.deal = payable
                conversion = plan
            } else if !ours, m.phase == .freeAgency,
                      let revised = Self.rescheduledTerms(payable, for: p, club: opening.club, value: value, room: room, ledger: m) {
                // The club's own earlier signing this round used the room behind this offer.
                offer.deal = revised
                offer.negotiationNote = [offer.negotiationNote, Self.rescheduledOfferNote].compactMap { $0 }.joined(separator: " ")
            } else {
                if ours { userOutcome = .cap }
                continue
            }
            if ours { userOutcome = .declined }
            let appeal = Evaluation.assess(offer.deal, for: p, club: opening.club, value: value)
            assessed.append(AssessedMarketBid(offer: offer, appeal: appeal, expectedRole: value.expectedRole,
                                              meetsAsk: appeal.total >= m.acceptanceTarget(for: value), conversion: conversion))
        }
        return (assessed, userOutcome)
    }

    static let rescheduledOfferNote = "The club changed the salary timing to fit its other signings."

    /// A rival's offers settle after all of them are sent, so its earlier signing can use the room behind another one.
    /// Keep the annual salary, term and guarantee, and move only the timing to a schedule that fits every contract
    /// year and that the player would still sign. The offer lapses as before when no schedule does.
    static func rescheduledTerms(_ deal: Deal, for player: Athlete, club: GameClub, value: Valuation,
                                 room: [Int], ledger: LeagueMarket) -> Deal? {
        guard deal.years > 1, deal.developmentalPay == nil, deal.activeSalary == nil, deal.postseasonBaseAnnual == nil else { return nil }
        let target = ledger.acceptanceTarget(for: value)
        func appeal(_ terms: Deal) -> Double { Evaluation.appeal(of: terms, to: player, club: club, value: value) }
        guard appeal(deal) >= target else { return nil }
        let total = deal.salaries.reduce(0, +)
        return SalaryShape.allCases.compactMap { shape -> (terms: Deal, appeal: Double)? in
            guard shape != deal.shape,
                  let terms = try? Deal(annual: deal.originalAnnual, years: deal.years, guaranteed: deal.guaranteed, shape: shape),
                  terms.salaries.reduce(0, +) == total, terms.fits(room: room) else { return nil }
            let score = appeal(terms)
            return score >= target ? (terms, score) : nil
        }.max { $0.appeal < $1.appeal }?.terms
    }

    private mutating func settleBids(_ offers: [MarketOffer], for p: Athlete, user: Int?, filled: Set<Position>,
                                     followups: [Int: (id: Int, note: String)], inquiries: [MarketOffer],
                                     earlierBidders: Set<Int>, personalResponses: inout [Int: String],
                                     answers: inout [Int: OfferAnswer],
                                     ledger m: inout LeagueMarket) -> (winner: Int?, contenders: Set<Int>, userOutcome: BidOutcome?, interestedClub: Int?) {
        let freeAgency = m.phase == .freeAgency
        let funded = assessMarketBids(offers, for: p, user: user, filled: filled, ledger: m)
        let assessed = funded.funded
        var userOutcome = funded.userOutcome
        let viable = assessed.map(\.offer)
        let acceptable = AssessedMarketBid.acceptable(from: assessed).sorted { $0.appeal.total > $1.appeal.total }
        // The GM's offer and what the agent made of it, for the answer he is owed (#468).
        var review: OfferReview?
        if let user, let sent = offers.first(where: { $0.clubID == user }), let outcome = userOutcome {
            review = OfferReview(offer: sent, outcome: outcome)
            if let ours = assessed.first(where: { $0.offer.clubID == user }) {
                let value = agentEvaluation(of: p, for: user, releasing: ours.offer.releasing)
                review = OfferReview(offer: ours.offer, outcome: outcome, bid: ours, value: value, target: m.acceptanceTarget(for: value))
            }
        }
        // File the answer on every way out of this decision, with the outcome as it stands then.
        defer {
            if var filed = review, let outcome = userOutcome {
                filed.outcome = outcome
                answers[p.id] = offerAnswer(filed, player: p, ledger: m)
            }
        }
        if let best = acceptable.first {
            let winner = best.offer
            if viable.count == 1, let interested = betterStartingInquiry(for: p, than: winner, appeal: best.appeal, inquiries: inquiries, ledger: m) {
                if winner.clubID == user {
                    userOutcome = .waiting
                    review?.interestedClub = interested
                }
                return (nil, [winner.clubID], userOutcome, winner.clubID == user ? interested : nil)
            }
            if let conversion = best.conversion {
                let quote = conversion.quote
                guard (try? postRestructure(conversion.player, club: winner.clubID, quote: quote, ledger: &m)) != nil
                else { return (nil, Set(viable.map(\.clubID)), userOutcome, nil) }
            }
            if userOutcome == .declined { userOutcome = winner.clubID == user ? .signed : .elsewhere }
            let finalBidders = Set(viable.map(\.clubID))
            var reason: String
            if let alternative = acceptable.dropFirst().first {
                reason = best.appeal.signingReason(over: alternative.appeal, deal: winner.deal, other: alternative.offer.deal)
            } else if viable.count > 1 {
                reason = "This was the only offer that met his terms for the job."
            } else if !earlierBidders.isEmpty {
                reason = "He accepted the later offer."
            } else {
                reason = "This was the only cap-backed offer that reached his agent."
            }
            var context = ""
            if let note = winner.negotiationNote { context += " " + note }
            if let conversion = best.conversion {
                context += " The club restructured \(conversion.player.name)'s contract to make room."
            }
            if let followup = followups[winner.clubID] { context += " " + followup.note }
            if let outgoing = winner.releasing,
               let index = clubs[winner.clubID].players.firstIndex(where: { $0.id == outgoing }) {
                let released = clubs[winner.clubID].players.remove(at: index)
                clubs[winner.clubID].vacateReturns(released.id)
                m.recordRelease(released, from: clubs[winner.clubID])
                context += " \(clubs[winner.clubID].name) released \(released.name) to make room."
            }
            reason += context
            if winner.clubID == user {
                review?.comparison = reason
            } else if let ours = review?.bid {
                review?.winner = best
                review?.metAsk = acceptable.contains { $0.offer.clubID == user }
                review?.comparison = best.appeal.signingReason(over: ours.appeal, deal: winner.deal, other: ours.offer.deal)
            }
            if freeAgency, winner.clubID != user, let ours = assessed.first(where: { $0.offer.clubID == user }) {
                if acceptable.contains(where: { $0.offer.clubID == user }) {
                    let comparison = best.appeal.signingReason(over: ours.appeal, deal: winner.deal, other: ours.offer.deal)
                    personalResponses[p.id] = "Against your offer · " + comparison + context
                } else {
                    personalResponses[p.id] = "Your offer fell short of his terms for this job." + context
                }
            }
            if m.signings == nil { m.signings = [:] }
            m.signings?[p.id] = SigningReport(year: year, week: week, club: winner.clubID,
                bidders: finalBidders.count, terms: winner.deal, reason: reason,
                roundBidders: freeAgency ? earlierBidders.union(finalBidders).count : nil, previousTarget: followups[winner.clubID]?.id,
                releasedPlayerID: winner.releasing)
            clubs[winner.clubID].players.append(p)
            m.noteCompensatorySigning(p.id, club: winner.clubID, deal: winner.deal, leagueYear: year + 1)
            m.contracts[p.id] = winner.deal
            if m.phase == .season { m.payPostseasonSigning(p.id, club: winner.clubID, week: week) }
            m.counters?[p.id] = nil
            // A rival's staff slots every spring and in-season signing by its read. One who fills an open roster
            // spot is placed like one who replaces a released player, or he would sit behind the man he was signed
            // to play ahead of (#570).
            if (freeAgency || m.phase == .season || winner.releasing != nil) && winner.clubID != user {
                let depth = clubs[winner.clubID].depth(at: p.position)
                if let place = staffNewcomerRank(for: p, among: depth.dropLast(), club: winner.clubID) {
                    clubs[winner.clubID].move(p.id, to: place)
                }
            }
            let years = winner.deal.years == 1 ? "one year" : "\(winner.deal.years) years"
            let pay = String(format: "$%.2fM", Double(winner.deal.originalAnnual) / 1_000)
            let terms = winner.deal.partialSeasonPay ?? "\(years) at \(pay) per year"
            m.appendNews("\(p.name) chose \(clubs[winner.clubID].name) for \(terms). \(reason)", clubs: [winner.clubID], players: [p.id],
                         headline: m.contractHeadline(for: winner.deal), figures: TransactionFigures(deal: winner.deal))
        } else if let user, filled.contains(p.position) && offers.contains(where: { $0.playerID == p.id && $0.fallbackAtPosition == true }) {
            m.appendNews("\(clubs[user].name) withdrew its fallback bid for \(p.name) after signing a \(p.position.rawValue).")
        } else if let user, let declined = viable.first(where: { $0.clubID == user }) {
            let value = agentEvaluation(of: p, for: user, releasing: declined.releasing)
            if let counter = Evaluation.counter(to: declined.deal.annualOffer, player: p, club: clubs[user], value: value,
                                                target: m.acceptanceTarget(for: value), cap: m.adjustedCap(for: user), signingWeek: regularSigningWeek) {
                if m.counters == nil { m.counters = [:] }
                m.counters?[p.id] = AgentCounter(club: user, year: year, week: week, round: m.round + (freeAgency ? 1 : 0),
                    phase: m.phase, extensionOffer: false, terms: counter.terms, reason: counter.reason, releasing: declined.releasing)
                userOutcome = .countered
                review?.counter = counter
                m.appendNews("\(p.name)'s agent sent \(clubs[user].name) a counteroffer.")
            }
        } else if let user, userOutcome == .replacementUnavailable {
            m.appendNews("\(clubs[user].name)'s offer for \(p.name) lapsed because its agreed roster move was unavailable.", clubs: [user], players: [p.id])
        } else if offers.contains(where: { $0.clubID == user }) {
            m.appendNews("\(p.name) kept his options open after reviewing the offers.")
        }
        return (acceptable.first?.offer.clubID, Set(viable.map(\.clubID)), userOutcome, nil)
    }
}

public enum NegotiationError: String, LocalizedError {
    case moreSecurity = "The agent wants a stronger offer. Increase the guarantee or revisit the salary."
    public var errorDescription: String? { rawValue }
}
