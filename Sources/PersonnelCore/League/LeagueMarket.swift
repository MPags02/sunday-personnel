import Foundation

public enum LeaguePhase: String, Codable {
    case season = "Season", review = "Season review", retention = "Retention", freeAgency = "Free agency"
    case draft = "Draft", camp = "Training camp"
}

public struct MarketOffer: Identifiable, Codable, Equatable {
    public var id: Int { playerID }
    public var playerID, clubID: Int
    public var deal: Deal
    public var fallbackAtPosition: Bool?
}

public struct SigningReport: Equatable, Codable {
    public let year, week, club, bidders: Int
    public let terms: Deal
    public let reason: String
}

public struct AgentCounter: Equatable, Codable {
    public let club, year, week, round: Int
    public let phase: LeaguePhase
    public let extensionOffer: Bool
    public let terms: Deal
    public let reason: String
}

public struct LeagueTransaction: Codable, Equatable {
    public let phase: LeaguePhase
    public let week: Int
    public let summary: String
    public var clubIDs: [Int]?
    public var playerIDs: [Int]?
}

public struct LeagueMarket: Codable, Equatable {
    /// Thousands of dollars per club. Existing careers retain the ceiling recorded in their save.
    public static let standardCap = 255_000
    public var phase: LeaguePhase = .season
    public let cap: Int
    public var contracts: [Int: Deal]
    public var extensions: [Int: Deal] = [:]
    public var renewedDuringRetention: Set<Int>?
    public var dead: [Int: [Int]] = [:]
    public var freeAgents: [Athlete] = []
    public var rights: [Int: Int] = [:]
    public var tagged: Set<Int> = []
    public var round = 0
    public var offers: [MarketOffer] = []
    public var news: [String] = []
    public var transactionSeasons: [Int: [LeagueTransaction]]?
    var newsYear, newsWeek: Int?
    public var lastSeason: [Int: PlayerLine] = [:]
    public var comparables: [String: SalaryComparable]?
    public var taggedPlayers: [Int: Int]?
    public var frozenTagPrices: [String: Int]?
    public var reserves: ReserveLists?
    public var signings: [Int: SigningReport]?
    public var counters: [Int: AgentCounter]?

    init(clubs: [GameClub], random: inout RandomSource) {
        cap = Self.standardCap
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
        for index in 0..<70 {
            let position = Position.allCases[index % Position.allCases.count]
            let age = random.integer(22...34)
            let level = Double(random.integer(47...75))
            freeAgents.append(RosterFactory.athlete(id: 4_000 + index, position: position, age: age, level: level, random: &random))
        }
    }

    public func committed(_ club: GameClub, year: Int = 0) -> Int {
        let charges = dead[club.id] ?? []
        let deadCap = charges.indices.contains(year) ? charges[year] : 0
        let retained = (reserves?.practice[club.id] ?? []) + (reserves?.injured[club.id] ?? [])
        return deadCap + (club.players + retained).reduce(0) { sum, p in
            let term = contracts[p.id]?.salaries ?? []
            if term.indices.contains(year) { return sum + term[year] }
            let extensionYear = year - term.count
            let later = extensions[p.id]?.salaries ?? []
            return sum + (later.indices.contains(extensionYear) ? later[extensionYear] : 0)
        }
    }

    public func canExtend(_ playerID: Int) -> Bool {
        guard [.season,.retention].contains(phase), let current = contracts[playerID],
              current.years <= 1, extensions[playerID] == nil else { return false }
        return phase != .retention || renewedDuringRetention?.contains(playerID) != true
    }

    public func tagPrice(_ p: Athlete, clubs: [GameClub]) -> Int {
        let peers = clubs.flatMap(\.players).filter { $0.position == p.position }
            .compactMap { contracts[$0.id]?.originalAnnual }.sorted(by: >).prefix(5)
        let average = frozenTagPrices?[p.position.rawValue] ?? peers.reduce(0,+) / max(1, peers.count)
        return max(750, average, (contracts[p.id]?.originalAnnual ?? 750) * 120 / 100)
    }

    mutating func appendNews(_ text: String, clubs: [Int]? = nil, players: [Int]? = nil) {
        news.append(text)
        if news.count > 100 { news.removeFirst(news.count - 100) }
        if let year = newsYear {
            if transactionSeasons == nil { transactionSeasons = [:] }
            transactionSeasons?[year, default: []].append(LeagueTransaction(phase: phase, week: newsWeek ?? 1, summary: text,
                                                                           clubIDs: clubs, playerIDs: players))
        }
    }

    mutating func chargeRelease(_ deal: Deal, club: Int, offset: Int = 0) {
        var amounts = dead[club] ?? []
        let charges = Array(repeating: 0, count: offset) + deal.releaseCharges
        while amounts.count < charges.count { amounts.append(0) }
        for year in charges.indices { amounts[year] += charges[year] }
        dead[club] = amounts
    }

    mutating func recordRelease(_ player: Athlete, from club: GameClub) {
        let contract = contracts.removeValue(forKey: player.id)
        let agreed = extensions.removeValue(forKey: player.id)
        rights[player.id] = nil
        if let contract { chargeRelease(contract, club: club.id) }
        if let agreed { chargeRelease(agreed, club: club.id, offset: contract?.years ?? 0) }
        if let contract, player.age <= 25, contract.years > 0 {
            if reserves == nil { reserves = ReserveLists() }
            reserves?.waivers.append(WaiverPlayer(athlete: player, formerClub: club.id, contract: contract, agreedExtension: agreed, claims: []))
        } else { freeAgents.append(player) }
        appendNews("\(club.name) released \(player.name).", clubs: [club.id], players: [player.id])
    }
}

public extension Career {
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
        let replacements = max(53 - ranks.count - 1, positionVacancies) * 750
        let offseason = ledger.phase != .season && ledger.phase != .review
        let payrollYear = year + (offseason ? 1 : 0) + offset
        let draftPending = offset > 0 || [.retention,.freeAgency,.draft].contains(ledger.phase)
        let pool = draftPending ? (pickRights ?? []).filter { $0.year == payrollYear && $0.owner == club.id }.reduce(0) {
            $0 + RookieScale.annual(slot: ($1.round - 1) * 32 + 1, round: $1.round)
        } : 0
        return ledger.cap - ledger.committed(club, year: offset) - replacements - pool
    }

    mutating func prepareManagement() {
        if market == nil {
            market = LeagueMarket(clubs: clubs, random: &random)
            if seasonEnded { market?.phase = .review }
        }
        if market?.comparables == nil { updateComparables() }
        if market?.newsYear == nil {
            let offseason = market?.phase != .season && market?.phase != .review
            market?.newsYear = offseason ? year + 1 : year
            market?.newsWeek = week
        }
        if draft == nil { draft = DraftOffice(year: year + 1, random: &random) }
        if draft?.board.first?.publicRank == nil { draft?.rankPublicBoard() }
        if staffOffice == nil {
            staffOffice = StaffOffice(clubs: clubs, offices: offices, random: &random)
            for id in clubs.indices { refreshScheme(id) }
        }
        if pickRights == nil {
            pickRights = ((year + 1)...(year + 3)).flatMap { season in
                (1...7).flatMap { round in
                    (0..<32).map { PickRight(year: season, round: round, original: $0, owner: $0) }
                }
            }
        }
    }

    func evaluation(of p: Athlete, for club: Int) -> Valuation {
        let current = statistics[p.id]
        let prior = market?.lastSeason[p.id]
        var evidence = prior ?? PlayerLine()
        if let current { evidence.add(current) }
        let scout = staffMember(.scouting, club: club)
        let quality = (scout?.evaluation ?? 65) + (scout?.specialty == p.position ? 8 : 0)
        let returnees = market?.reserves?.injured[club]?.filter { $0.position == p.position } ?? []
        var projectedDepth: [Athlete]?
        if !returnees.isEmpty {
            let ranks = market?.reserves?.depthBeforeInjury ?? [:]
            var depth = clubs[club].depth(at: p.position)
            let ordered = returnees.sorted { a, b in
                let left = ranks[a.id] ?? Int.max, right = ranks[b.id] ?? Int.max
                return left == right ? a.id < b.id : left < right
            }
            for returning in ordered {
                let rank = ranks[returning.id] ?? depth.filter { $0.grade >= returning.grade }.count
                depth.insert(returning, at: min(depth.count, max(0, rank)))
            }
            projectedDepth = depth
        }
        let value = Evaluation.value(p, to: clubs[club], line: evidence, cap: market?.cap ?? LeagueMarket.standardCap,
                                     scoutQuality: quality, projectedDepth: projectedDepth)
        let history = (injuriesByPlayer?[p.id] ?? []).filter { $0.year >= year - 2 }
        // A single short absence carries little information. Repeated, substantial absences
        // temper the projected salary even after the player returns to full availability.
        let missed = history.reduce(0) { $0 + $1.weeksForValuation }
        let durability = history.count >= 2 ? 1.0 - min(0.12, Double(max(0, missed - 6)) * 0.007) : 1
        let asking = max(750, Int(Double(value.estimate) * durability / 50) * 50)
        let health = history.isEmpty ? "" : " The medical file lists \(history.count) injury absence(s) in three seasons."
        let band = "\(p.position.rawValue)-\(Int(value.projectedGrade) / 8)"
        guard let m = market, let reference = m.comparables?[band], reference.count >= 3 else {
            return Valuation(estimate: asking, projectedGrade: value.projectedGrade, expectedRole: value.expectedRole,
                             fit: value.fit, evidence: value.evidence + health)
        }
        let comparable = Double(reference.median) * Double(m.cap) / Double(reference.cap)
        let neighborhood = min(Double(value.estimate) * 1.5, max(Double(value.estimate) * 0.62, comparable))
        let estimate = Int((Double(asking) * 0.79 + neighborhood * 0.21) / 50) * 50
        return Valuation(estimate: max(750, estimate), projectedGrade: value.projectedGrade, expectedRole: value.expectedRole,
                         fit: value.fit, evidence: value.evidence + health + " Based on \(reference.count) comparable deals.")
    }

    mutating func release(_ playerID: Int) throws {
        guard let id = userClub else { throw DealError.notEligible }
        try release(playerID, from: id)
    }

    internal mutating func release(_ playerID: Int, from id: Int) throws {
        guard var m = market, let i = clubs[id].players.firstIndex(where: { $0.id == playerID }),
              m.contracts[playerID] != nil else { throw DealError.notEligible }
        guard [.season,.retention,.freeAgency,.camp].contains(m.phase) else { throw DealError.wrongPhase }
        guard m.phase != .season || clubs[id].players.count > 22 else { throw DealError.notEligible }
        let player = clubs[id].players.remove(at: i)
        m.recordRelease(player, from: clubs[id])
        market = m
    }

    mutating func offerExtension(_ playerID: Int, deal: Deal) throws {
        guard let id = userClub, var m = market, let p = clubs[id].players.first(where: { $0.id == playerID }),
              let old = m.contracts[p.id] else { throw DealError.notEligible }
        guard [.season,.retention].contains(m.phase) else { throw DealError.wrongPhase }
        let replacesTag = m.phase == .retention && m.taggedPlayers?[id] == p.id
        guard m.canExtend(p.id) else { throw DealError.notEligible }
        if replacesTag { m.contracts[p.id] = nil }
        let newSeason = replacesTag ? 0 : old.years
        for (i, salary) in deal.salaries.enumerated() {
            guard salary <= signingRoom(m, club: clubs[id], signing: p.position, offset: i + newSeason) else { throw DealError.overCap }
        }
        let value = evaluation(of: p, for: id)
        let appeal = Evaluation.appeal(of: deal, to: p, club: clubs[id], value: value)
        guard appeal >= Double(value.estimate) * 1.02 else { throw NegotiationError.moreSecurity }
        if old.years == 0 || replacesTag {
            m.contracts[p.id] = deal
            m.rights[p.id] = nil
            if replacesTag { m.taggedPlayers?[id] = nil }
            if m.renewedDuringRetention == nil { m.renewedDuringRetention = [] }
            m.renewedDuringRetention?.insert(p.id)
        } else { m.extensions[p.id] = deal }
        m.counters?[p.id] = nil
        m.appendNews("\(p.name) agreed to a \(deal.years)-year extension with \(clubs[id].name).", clubs: [id], players: [p.id])
        market = m
    }

    func agentCounter(for playerID: Int, extending: Bool) -> AgentCounter? {
        guard let m = market, let counter = m.counters?[playerID], counter.club == userClub,
              counter.phase == m.phase, counter.year == year, counter.week == week, counter.round == m.round,
              counter.extensionOffer == extending else { return nil }
        if extending {
            guard clubs[counter.club].players.contains(where: { $0.id == playerID }) else { return nil }
        } else if !m.freeAgents.contains(where: { $0.id == playerID }) { return nil }
        return counter
    }

    mutating func negotiateExtension(_ playerID: Int, deal: Deal) throws {
        do { try offerExtension(playerID, deal: deal) }
        catch NegotiationError.moreSecurity {
            guard let id = userClub, var m = market, let player = clubs[id].players.first(where: { $0.id == playerID }) else {
                throw DealError.notEligible
            }
            let value = evaluation(of: player, for: id)
            guard let counter = Evaluation.counter(to: deal, player: player, club: clubs[id], value: value,
                                                   target: Double(value.estimate) * 1.02, cap: m.cap) else {
                throw NegotiationError.moreSecurity
            }
            if m.counters == nil { m.counters = [:] }
            m.counters?[playerID] = AgentCounter(club: id, year: year, week: week, round: m.round, phase: m.phase,
                extensionOffer: true, terms: counter.terms, reason: counter.reason)
            market = m
        }
    }

    mutating func useTag(on playerID: Int) throws {
        guard let id = userClub, var m = market, m.phase == .retention,
              m.rights[playerID] == id, let p = clubs[id].players.first(where: { $0.id == playerID }) else {
            throw DealError.notEligible
        }
        guard !m.tagged.contains(id) else { throw DealError.tagUsed }
        let price = m.tagPrice(p, clubs: clubs)
        guard price <= signingRoom(m, club: clubs[id], signing: p.position) else { throw DealError.overCap }
        m.contracts[p.id] = try Deal(annual: price, years: 1, guaranteed: price, shape: .even)
        m.rights[p.id] = nil
        m.tagged.insert(id)
        m.counters?[p.id] = nil
        if m.taggedPlayers == nil { m.taggedPlayers = [:] }
        m.taggedPlayers?[id] = p.id
        m.appendNews("\(clubs[id].name) used its franchise tag on \(p.name).", clubs: [id], players: [p.id])
        market = m
    }

    mutating func makeOffer(to playerID: Int, deal: Deal, fallback: Bool = false) throws {
        guard let id = userClub, var m = market, let p = m.freeAgents.first(where: { $0.id == playerID }) else {
            throw DealError.notEligible
        }
        guard [.season,.freeAgency,.camp].contains(m.phase) else { throw DealError.wrongPhase }
        let limit = m.phase == .season ? 53 : 90
        guard clubs[id].players.count < limit else { throw DealError.fullRoster }
        for (year, salary) in deal.salaries.enumerated() {
            guard salary <= signingRoom(m, club: clubs[id], signing: p.position, offset: year) else { throw DealError.overCap }
        }
        let offer = MarketOffer(playerID: playerID, clubID: id, deal: deal, fallbackAtPosition: fallback)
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

    mutating func resolveMarketRound() throws {
        guard userClub != nil, let phase = market?.phase, [.freeAgency,.season,.camp].contains(phase) else { throw DealError.wrongPhase }
        settleWaivers()
        guard let user = userClub, var m = market, [.freeAgency,.season,.camp].contains(m.phase) else {
            throw DealError.wrongPhase
        }
        let freeAgency = m.phase == .freeAgency
        let priority = m.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
        // Every bidder faces the same replacements, accounting checks and player preferences.
        // Build rival shortlists before resolving offers so simultaneous pursuits can conflict.
        var rivalOffers: [Int: [MarketOffer]] = [:]
        let solicited = Set(m.offers.map(\.playerID))
        let rosterLimit = m.phase == .season ? 53 : 90
        let draftSupply = freeAgency ? draft?.remainingSupply ?? [:] : [:]
        for id in clubs.indices where id != user && clubs[id].players.count < rosterLimit {
            // Keep the vacancy and salary behind a pending trade call available to the GM.
            let call = m.phase == .season ? tradeInbox?.first { $0.buyer == id && $0.seller == user && $0.reason != nil } : nil
            let wanted = clubs[user].players.filter { call?.wanted.players.contains($0.id) == true }
            let sent = call?.offered.players ?? []
            guard clubs[id].players.count + max(0, wanted.count - sent.count) < rosterLimit else { continue }
            let incomingPay = wanted.reduce(0) { $0 + (m.contracts[$1.id]?.current ?? 0) }
            let outgoingPay = sent.reduce(0) { $0 + (m.contracts[$1]?.current ?? 0) }
            let room = m.cap - m.committed(clubs[id]) - max(0, incomingPay - outgoingPay)
            guard room >= 750 else { continue }
            let budget = max(750, room / (freeAgency ? 3 : 2))
            let healthy = Dictionary(grouping: clubs[id].players.filter { $0.weeksOut == 0 }, by: \.position)
            let earlyPicks = freeAgency ? availablePicks(id).filter { $0.year == draft?.year && $0.round <= 3 }.count : 0
            let reservedPositions = Set(wanted.map(\.position))
            let candidates = priority.filter { $0.weeksOut == 0 && !reservedPositions.contains($0.position) && (freeAgency || solicited.contains($0.id) ||
                (healthy[$0.position]?.count ?? 0) < $0.position.startingJobs) }
            var bids: [(Double, MarketOffer)] = []
            for p in candidates {
                let value = evaluation(of: p, for: id)
                let supply = draftSupply[p.position]?.veteranBidFactor(at: p.position, earlyPicks: earlyPicks) ?? 1
                let salary = min(budget, max(750, Int(Double(value.estimate * random.integer(86...113)) * supply / 100)))
                let term = m.phase == .season ? 1 : (p.age >= 30 ? random.integer(1...2) : random.integer(1...4))
                let deal = try Deal(annual: salary, years: term, guaranteed: salary * term * random.integer(35...75) / 100, shape: .even)
                let interest = value.expectedRole * (0.6 + random.unit() * 0.45) * min(1.0, Double(salary) / Double(value.estimate))
                bids.append((interest, MarketOffer(playerID: p.id, clubID: id, deal: deal)))
            }
            for (_, offer) in bids.sorted(by: { $0.0 > $1.0 }).prefix(freeAgency ? 5 : 1) {
                rivalOffers[offer.playerID, default: []].append(offer)
            }
        }
        let agents = Dictionary(uniqueKeysWithValues: m.freeAgents.map { ($0.id, $0) })
        let orderedOffers = m.offers.compactMap { agents[$0.playerID] }
        let decisions = orderedOffers + priority.filter { !solicited.contains($0.id) }
        var signed = Set<Int>()
        var filledPositions = Set<Position>()
        for p in decisions {
            let offers = m.offers.filter { $0.playerID == p.id } + (rivalOffers[p.id] ?? [])
            var best: (offer: MarketOffer, appeal: Double)?
            var viable: [MarketOffer] = []
            for offer in offers {
                if offer.clubID == user && offer.fallbackAtPosition == true && filledPositions.contains(p.position) { continue }
                let club = clubs[offer.clubID]
                guard club.players.count < rosterLimit else { continue }
                guard offer.deal.salaries.enumerated().allSatisfy({ $0.element <= signingRoom(m, club: club, signing: p.position, offset: $0.offset) }) else { continue }
                viable.append(offer)
                let value = evaluation(of: p, for: club.id)
                let appeal = Evaluation.appeal(of: offer.deal, to: p, club: club, value: value)
                let patience = max(0.58, 0.91 - Double(m.round) * 0.07)
                if appeal >= Double(value.estimate) * patience && appeal > (best?.appeal ?? 0) { best = (offer, appeal) }
            }
            if let winner = best?.offer {
                let reason: String
                let competitors = viable.filter { $0.clubID != winner.clubID }
                if competitors.isEmpty {
                    reason = "This was the only cap-backed offer that reached his agent."
                } else if winner.deal.years <= 2 && competitors.contains(where: { $0.deal.years > winner.deal.years && $0.deal.guaranteed > winner.deal.guaranteed }) {
                    reason = "He chose a shorter route back to free agency and backed his chance to produce here."
                } else if winner.deal.guaranteed > (competitors.map { $0.deal.guaranteed }.max() ?? 0) {
                    reason = "The guaranteed money made this the strongest security offer."
                } else {
                    reason = "The salary, projected role and staff fit made this his preferred destination."
                }
                if m.signings == nil { m.signings = [:] }
                m.signings?[p.id] = SigningReport(year: year, week: week, club: winner.clubID,
                    bidders: viable.count, terms: winner.deal, reason: reason)
                clubs[winner.clubID].players.append(p)
                m.contracts[p.id] = winner.deal
                m.counters?[p.id] = nil
                signed.insert(p.id)
                if winner.clubID == user { filledPositions.insert(p.position) }
                m.appendNews("\(p.name) chose \(clubs[winner.clubID].name) for \(winner.deal.years) year(s) at $\(winner.deal.originalAnnual)k per year. \(reason)", clubs: [winner.clubID], players: [p.id])
            } else if filledPositions.contains(p.position) && m.offers.contains(where: { $0.playerID == p.id && $0.fallbackAtPosition == true }) {
                m.appendNews("\(clubs[user].name) withdrew its fallback bid for \(p.name) after signing a \(p.position.rawValue).")
            } else if let declined = viable.first(where: { $0.clubID == user }) {
                let value = evaluation(of: p, for: user)
                let threshold = max(0.58, 0.91 - Double(m.round) * 0.07)
                if let counter = Evaluation.counter(to: declined.deal, player: p, club: clubs[user], value: value,
                                                    target: Double(value.estimate) * threshold, cap: m.cap) {
                    if m.counters == nil { m.counters = [:] }
                    m.counters?[p.id] = AgentCounter(club: user, year: year, week: week, round: m.round + (freeAgency ? 1 : 0),
                        phase: m.phase, extensionOffer: false, terms: counter.terms, reason: counter.reason)
                    m.appendNews("\(p.name)'s agent sent \(clubs[user].name) a counteroffer.")
                }
            } else if solicited.contains(p.id) {
                m.appendNews("\(p.name) kept his options open after reviewing the offers.")
            }
        }
        m.freeAgents.removeAll { signed.contains($0.id) }
        m.offers = []
        if freeAgency { m.round += 1 }
        market = m
    }
}

public enum NegotiationError: String, LocalizedError {
    case moreSecurity = "The agent wants a stronger offer. Increase the guarantee or revisit the salary."
    public var errorDescription: String? { rawValue }
}
