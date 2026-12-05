import Foundation

typealias LostMarketBid = (player: Int, destination: Int)

struct RivalMarketPlan {
    var searches: [RivalMarketSearch] = []
    /// Early calls about a starting job, before the club commits to an offer.
    var inquiries: [Int: [MarketOffer]] = [:]
}

/// One club's ranked alternatives for the same job during a bidding round.
struct RivalMarketSearch {
    let club: Int
    let position: Position
    let candidates: [MarketOffer]
    var openings: Int
    var cursor = 0
    var lostBids: [LostMarketBid] = []
    /// The club's own bid score for each candidate. In spring the club sends its preferred offer first.
    var preferences: [Double] = []
    /// A candidate whose offer is waiting for the club's other offers in an earlier pass to settle.
    var waiting: Int?

    var active: Bool { openings > 0 && cursor < candidates.count }

    /// The club's score for the candidate it would call next.
    var preference: Double { active && cursor < preferences.count ? preferences[cursor] : 0 }

    /// `committed` holds what the club's other offers in this pass already pay in each contract year. An offer the
    /// room covers alone but not beside them waits for the next pass and keeps its place. If the club's own signing
    /// then used the room, it may move to another schedule with the same terms (`reschedule`, #51).
    mutating func nextOffers(signed: Set<Int>, room: [Int], committed: [Int]? = nil, signingWeek: Int = 1,
                             onlyCurrent: Bool = false,
                             reschedule: (MarketOffer, [Int]) -> MarketOffer? = { _, _ in nil }) -> [(offer: MarketOffer, after: LostMarketBid?)] {
        var offers: [(offer: MarketOffer, after: LostMarketBid?)] = []
        var used = committed.map { $0 + Array(repeating: 0, count: max(0, room.count - $0.count)) }
        let first = cursor
        while active && offers.count < openings && (!onlyCurrent || cursor == first) {
            var offer = candidates[cursor]
            guard !signed.contains(offer.playerID),
                  let payable = try? offer.deal.starting(in: signingWeek, guaranteeIsCash: false) else {
                cursor += 1
                continue
            }
            offer.deal = payable
            let available = used.map { zip(room, $0).map { $0 - $1 } } ?? room
            if !payable.fits(room: available) {
                if used != nil, payable.fits(room: room) {
                    waiting = cursor
                    break
                }
                guard waiting == cursor, let revised = reschedule(offer, available) else {
                    cursor += 1
                    continue
                }
                offer = revised
            }
            if let paid = used {
                used = paid.enumerated().map { year, amount in amount + (year < offer.deal.salaries.count ? offer.deal.salaries[year] : 0) }
            }
            cursor += 1
            offers.append((offer, lostBids.isEmpty ? nil : lostBids.removeFirst()))
        }
        return offers
    }
}

extension Deal {
    func fits(room: [Int]) -> Bool {
        years <= room.count && zip(salaries, room).allSatisfy { $0 <= $1 }
    }
}

extension RivalMarketSearch {
    static func restructureTerms(maximum: Int, room: Int, guaranteePercent: Int, player: Athlete,
                                 club: GameClub, value: Valuation, market: LeagueMarket) -> Deal? {
        func acceptable(at salary: Int) -> Deal? {
            guard let deal = try? Deal(annual: salary, years: 1, guaranteed: salary * guaranteePercent / 100, shape: .even),
                  Evaluation.appeal(of: deal, to: player, club: club, value: value) >= market.acceptanceTarget(for: value)
            else { return nil }
            return deal
        }
        guard maximum > room, var terms = acceptable(at: maximum),
              room < LeagueMarket.minimumSalary || acceptable(at: room) == nil else { return nil }
        // Terms with the same proportion guaranteed become steadily more attractive as salary rises.
        var low = max(LeagueMarket.minimumSalary, room + 1)
        var high = maximum
        while low < high {
            let middle = low + (high - low) / 2
            if let accepted = acceptable(at: middle) {
                high = middle
                terms = accepted
            } else {
                low = middle + 1
            }
        }
        return terms
    }

    /// A concrete reserve search uses the same club evaluation and agent response as an offer from the GM.
    static func reserveOffer(_ initial: Deal, player: Athlete, club: GameClub, value: Valuation, personal: @autoclosure () -> Valuation,
                             market: LeagueMarket, funding: [Int], budget: Int,
                             read: Skills? = nil, assessment: Int? = nil) -> (terms: Deal, priority: Double, note: String?)? {
        guard let room = funding.first, initial.fits(room: funding) else { return nil }
        let personal = personal()
        let target = market.acceptanceTarget(for: personal)
        let ceiling = min(market.adjustedCap(for: club.id), budget, value.estimate)
        func acceptable(_ terms: Deal) -> Bool {
            Evaluation.appeal(of: terms, to: player, club: club, value: personal) >= target
        }
        let deal: Deal
        let note: String?
        if acceptable(initial) {
            deal = initial
            note = nil
        } else if let counter = Evaluation.counter(to: initial, player: player, club: club, value: personal, target: target, cap: ceiling),
                  counter.terms.fits(room: funding),
                  acceptable(counter.terms) {
            deal = counter.terms
            note = "The club met his agent's counter. " + counter.reason
        } else { return nil }
        let grade = CampDepth.recruitingGrade(player, for: club, camp: nil, lastSeason: market.lastSeason[player.id], read: read,
                                              assessment: assessment)
        // If he misses the roster, the club pays the guarantees and still needs a minimum-salary replacement.
        let charges = deal.releaseCharges
        let openingCost = max(deal.current, 750 + (charges.first ?? 0))
        let currentShare = Double(openingCost - 750) / Double(room + 750)
        let futureShare = zip(charges.dropFirst(), funding.dropFirst()).reduce(0.0) { sum, year in
            sum + Double(year.0) / Double(year.1 + 750)
        }
        let work = max(0.15, (grade - 50) / 30) * value.expectedRole + (value.returnJob?.bidPriority ?? 0)
        let priority = work / (1 + currentShare + futureShare)
        return (deal, priority, note)
    }

    static func startingOffer(_ initial: Deal, player: Athlete, club: GameClub, gradeOfIncumbent: Double,
                              value: Valuation, agent: @autoclosure () -> Valuation, funding: [Int], market: LeagueMarket) -> (deal: Deal, priority: Double, note: String?) {
        let upgrade = value.projectedGrade - gradeOfIncumbent
        guard upgrade >= 5, value.expectedRole >= 0.6, let room = funding.first, room >= 750 else { return (initial, 0, nil) }
        let personal = agent()
        let ceiling = min(room, value.estimate), target = market.acceptanceTarget(for: personal)
        func acceptable(_ terms: Deal) -> Bool {
            terms.originalAnnual <= ceiling && terms.fits(room: funding) &&
                Evaluation.appeal(of: terms, to: player, club: club, value: personal) >= target
        }
        let deal: Deal
        let note: String?
        if acceptable(initial) {
            deal = initial
            note = nil
        } else if let counter = Evaluation.counter(to: initial, player: player, club: club, value: personal, target: target, cap: market.adjustedCap(for: club.id)),
                  acceptable(counter.terms) {
            deal = counter.terms
            note = "The club met his agent's counter. " + counter.reason
        } else if value.undraftedOffer == nil, let bridge = Evaluation.leastExpensiveTerms(upTo: ceiling, terms: { annual in
            try! Deal(annual: annual, years: 1, guaranteed: annual, shape: .even)
        }, accepted: acceptable) {
            deal = bridge
            note = "One guaranteed season gives him a chance to start and return to the market next spring."
        } else { return (initial, 0, nil) }
        // A second starting job still needs funding even if this acquisition would fill the first.
        let budgetShare = Double(deal.salaries[0]) / Double(room)
        let priority = min(2.5, upgrade / 15) * sqrt(Double(player.position.starterSalary) / 14_500) / (1 + budgetShare)
        return (deal, priority, note)
    }
}

struct SpringReserveCandidate {
    let player: Athlete
    let value: Valuation
    let budget: Int
    let preference: Double
    /// The club's read of his skills and of his overall. Without them, the club has no film behind its read.
    var read: Skills? = nil
    var assessment: Int? = nil
}

extension RivalMarketSearch {
    static func alternatives(_ offers: [MarketOffer], for club: GameClub, reserves: [Int: SpringReserveCandidate],
                             market: LeagueMarket, funding: [Int], openings: Int,
                             agentValue: (Athlete) -> Valuation) -> [MarketOffer] {
        let limit = openings * 6
        guard openings == 1, let first = offers.first, reserves[first.playerID] != nil else {
            return Array(offers.prefix(limit))
        }
        var funded: [(priority: Double, offer: MarketOffer)] = []
        for var offer in offers {
            guard let candidate = reserves[offer.playerID],
                  let result = reserveOffer(offer.deal, player: candidate.player, club: club, value: candidate.value, personal: agentValue(candidate.player),
                                            market: market, funding: funding, budget: candidate.budget, read: candidate.read,
                                            assessment: candidate.assessment) else { continue }
            offer.deal = result.terms
            offer.negotiationNote = result.note
            funded.append((result.priority * (0.85 + candidate.preference * 0.20), offer))
        }
        funded.sort { lhs, rhs in
            lhs.priority == rhs.priority ? lhs.offer.playerID < rhs.offer.playerID : lhs.priority > rhs.priority
        }
        var nextReserve = funded.makeIterator()
        var alternatives: [MarketOffer] = []
        // Starting candidates keep their place. An unaffordable reserve does not use one of the club's six calls.
        for offer in offers {
            if reserves[offer.playerID] == nil { alternatives.append(offer) }
            else if let next = nextReserve.next() { alternatives.append(next.offer) }
            if alternatives.count == limit { break }
        }
        return alternatives
    }
}

extension Career {
    /// For a player who would not start: his grade over the club's current player in the depth slot he would take
    /// (`depth` is the club's read of its room, best first), or over a replacement-level 50 where that slot is empty.
    /// A room holds `rosterSize` men, so a player who would only rank behind all of them adds nothing (#303).
    /// Nil for a player who would start. Never below zero.
    static func depthGain(_ grade: Double, depth: [Double], seats: Int, rosterSize: Int) -> Double? {
        guard depth.count >= seats, seats > 0, grade <= depth[seats - 1] else { return nil }
        let slot = depth.firstIndex { $0 < grade } ?? depth.count
        guard slot < rosterSize else { return 0 }
        return max(0, grade - (slot < depth.count ? depth[slot] : 50))
    }

    /// What a spring signing adds to a club, before his expected role and price. A player who would start is scored by
    /// his grade. A depth signing is worth what he adds over the player now in the slot he would take, by the club's
    /// staff read, at the position's weight (#261).
    static func springContribution(_ grade: Double, position: Position, depth: [Double]?, seats: Int) -> Double {
        if let depth, let gain = depthGain(grade, depth: depth, seats: seats, rosterSize: position.rosterSize) {
            return gain / 30 * sqrt(Double(position.starterSalary) / 14_500)
        }
        return max(0.15, (grade - 50) / 30)
    }

    /// How far above a club's last roster place a veteran must read before the club brings him to camp (#410).
    static let campChallengeMargin = 2.0

    /// The score a club's camp cut would give this player today, read by the club's staff, so a veteran it brings in to
    /// compete is one it expects to keep. Its own players read exactly; others by its staff.
    func campScore(_ p: Athlete, for club: GameClub) -> Double {
        CampDepth.score(p, club: club, film: preseasonStatistics?[p.id], read: staffSkills(of: p, for: club.id),
                        assessment: staffGrade(of: p, for: club.id))
    }

    mutating func rivalMarketPlan(in m: LeagueMarket, priority: [Athlete], user: Int?, limit: Int) throws -> RivalMarketPlan {
        let spring = m.phase == .freeAgency
        // Spring bids buy next season's work. A camp or in-season vacancy needs a player available now.
        let weeksUntilNeeded = spring ? MedicalCalendar.beforeContract(phase: m.phase, week: week,
                                                                       played: completedPreseasonGames, offset: 0) : 0
        let solicited = Set(m.offers.map(\.playerID))
        let draftSupply = spring ? draft?.remainingSupply ?? [:] : [:]
        let listing = LeagueMarket.neutralListing(priority)
        let releasedBy = spring ? [:] : m.activeReleasesSinceSpring(clubs: clubs)
        var plan = RivalMarketPlan()
        for club in clubs where club.id != user && club.players.count < limit {
            let id = club.id
            // A pending trade call already commits this club to a particular vacancy and salary.
            let call = m.phase == .season ? tradeInbox?.first { $0.buyer == id && $0.seller == user && $0.reason != nil } : nil
            let wanted = call.map { proposal in clubs[proposal.seller].players.filter { proposal.wanted.players.contains($0.id) } } ?? []
            let sent = call?.offered.players ?? []
            guard club.players.count + max(0, wanted.count - sent.count) < limit else { continue }
            let incoming = wanted.reduce(0) { $0 + (m.contracts[$1.id]?.current ?? 0) }
            let outgoing = sent.reduce(0) { $0 + (m.contracts[$1]?.current ?? 0) }
            // The cap reserve (#348) comes out of the room planned for depth. A man who would start here may still be paid from it.
            let fullRoom = annualOfferRoom(m.capRoom(for: club) - max(0, incoming - outgoing))
            let room = annualOfferRoom(m.capRoom(for: club) - max(0, incoming - outgoing) - rivalCapCushion(for: club, in: m))
            guard fullRoom >= 750 else { continue }
            let budget = max(750, room / (spring ? 3 : 2))
            let healthy = Dictionary(grouping: club.players.filter { $0.weeksOut == 0 }, by: \.position)
            let picks = spring ? availablePicks(id).filter { $0.year == draft?.year && $0.round <= 3 }.count : 0
            let reserved = Set(wanted.map(\.position))
            var funding: [Position: [Int]] = [:]
            var openings: [Position: Int] = [:]
            var incumbents: [Position: [Double]] = [:]
            var vacantStarters = 0
            var pairing: TightEndPairing?
            if spring {
                let returning = m.reserves?.injured[id] ?? []
                pairing = tightEndPairing(for: club, room: club.depth(at: .te) + returning.filter { $0.position == .te })
                for pos in Position.allCases {
                    funding[pos] = (0..<4).map { signingRoom(m, club: club, signing: pos, offset: $0) }
                    let depth = club.depth(at: pos) + returning.filter { $0.position == pos }
                    incumbents[pos] = depth.map { springClubValuation(of: $0, for: id).projectedGrade }.sorted(by: >)
                    let vacant = max(0, pos.startingJobs(in: club.plan) - depth.count)
                    vacantStarters += vacant
                    openings[pos] = max(1, vacant)
                }
            }
            // In camp a club also brings in veterans to compete for the last places on its 53 (#410): the line is the
            // camp-cut score of the player who would hold the position's last regular roster place. Its own players read exactly.
            var campLine: [Position: Double] = [:]
            if m.phase == .camp {
                for pos in Position.allCases where pos != .k && pos != .p {
                    let grades = (healthy[pos] ?? []).map { campScore($0, for: club) }.sorted(by: >)
                    campLine[pos] = grades.count >= pos.rosterSize ? grades[pos.rosterSize - 1] : 0
                }
            }
            var bids: [(score: Double, position: Position, offer: MarketOffer, starterUpgrade: Bool)] = []
            var restructureTargets: [(score: Double, position: Position, offer: MarketOffer)] = []
            var campChallengers: Set<Int> = []
            var reserves: [Int: SpringReserveCandidate] = [:]
            // Each club reads the pool in a neutral listing. Its own reads, not the listing, decide its bids.
            for p in listing where p.weeksOut <= weeksUntilNeeded && !reserved.contains(p.position) {
                let vacancy = (healthy[p.position]?.count ?? 0) < p.position.startingJobs(in: club.plan)
                let challenger = !vacancy && campLine[p.position].map { campScore(p, for: club) >= $0 + Self.campChallengeMargin } == true
                let campOnly = challenger && !spring && !solicited.contains(p.id)
                guard spring || solicited.contains(p.id) || vacancy || campOnly else { continue }
                let value = springBidValuation(of: p, for: id, includesReport: !spring)
                let supply = draftSupply[p.position]?.veteranBidFactor(at: p.position, earlyPicks: picks) ?? 1
                // A camp challenger's terms come from their own stream so the other bids keep theirs.
                var campDraws = RandomSource(seed: random.state ^ 0x6a09e667f3bcc909 ^ (UInt64(id) << 32) ^ UInt64(p.id))
                let askDraw = campOnly ? campDraws.integer(86...113) : random.integer(86...113)
                let ask = max(750, Int(Double(value.estimate * askDraw) * supply / 100))
                let proposedYears = m.phase == .season ? 1 : (campOnly ? 1 : random.integer(1...4))
                var term = p.age >= 30 ? (proposedYears + 1) / 2 : proposedYears
                // A camp challenger signs for one year with almost nothing guaranteed: he has to win the place.
                var guarantee = campOnly ? campDraws.integer(0...10) : random.integer(35...75)
                if campOnly { term = 1 }
                let preference = campOnly ? campDraws.unit() : random.unit()
                var spending = budget
                let seats = p.position.startingJobs(in: club.plan)
                // A club that cut him since spring has already judged him not worth his roster place (#308). It brings him
                // back that season only when injuries leave a starting job without a healthy player, and then for one year
                // at the league minimum. The draws above are still made, so other clubs' bids keep their random values.
                let cutHere = releasedBy[p.id] == id
                if cutHere {
                    guard (healthy[p.position]?.count ?? 0) < seats else { continue }
                    term = 1
                    guarantee = 0
                }
                // A second end who fills the job beside the lead end better than the current partner (#305).
                var pairGain = 0.0
                if p.position == .te, let pairing {
                    let fit = pairing.partner.estimate(p, baseline: staffGrade(of: p, for: id), read: staffSkills(of: p, for: id))
                    pairGain = Double(max(0, fit - pairing.current))
                }
                let incumbent = incumbents[p.position].map { $0.count < seats ? 58 : $0[seats - 1] }
                if let depth = incumbents[p.position] {
                    // A club can add depth or displace an incumbent. Losing a bid alone creates no new roster spot.
                    let rosterGrade = value.projectedGrade + (value.returnJob?.depthMerit ?? 0)
                    if depth.count >= p.position.rosterSize && rosterGrade <= depth[p.position.rosterSize - 1] && pairGain < 5 { continue }
                    let starter = depth.count < seats || value.projectedGrade > depth[seats - 1]
                    if starter {
                        spending = max(budget, fullRoom / max(2, vacantStarters))
                    } else if ask <= 1_200 || depth.count >= p.position.minimumRosterDepth {
                        term = min(term, 2)
                        guarantee /= 2
                    }
                }
                if let incumbent, value.projectedGrade >= incumbent + 5, value.expectedRole >= 0.6,
                   let limits = funding[p.position], limits.prefix(term).contains(where: { $0 < 750 }) {
                    term = 1
                }
                let capacity = funding[p.position]?.prefix(term).min() ?? spending
                if spring, let incumbent, let available = funding[p.position]?.first,
                   value.projectedGrade >= incumbent + 5, value.expectedRole >= 0.60, value.undraftedOffer == nil {
                    let salary = min(ask, value.estimate)
                    if salary > available,
                       let terms = RivalMarketSearch.restructureTerms(maximum: salary, room: available, guaranteePercent: guarantee,
                           player: p, club: club, value: agentEvaluation(of: p, for: id), market: m) {
                        let contribution = max(0.15, (value.projectedGrade - 50) / 30)
                        let score = contribution * value.expectedRole * (0.85 + preference * 0.20)
                        let offer = MarketOffer(playerID: p.id, clubID: id, deal: terms, mayRestructure: true)
                        restructureTargets.append((score, p.position, offer))
                    }
                }
                let salary = cutHere ? LeagueMarket.minimumSalary : min(spending, capacity, ask)
                guard salary >= 750 else { continue }
                if campOnly { campChallengers.insert(p.id) }
                var deal = try value.undraftedOffer ?? Deal(annual: salary, years: term, guaranteed: salary * term * guarantee / 100, shape: .even)
                var priorityGain = 0.0
                var negotiation: String?
                if let incumbent, let limits = funding[p.position] {
                    // Ask only if either starting offer needs an agent quote. Both checks use the same job.
                    var agentQuote: Valuation?
                    func quote() -> Valuation {
                        if let agentQuote { return agentQuote }
                        let result = agentEvaluation(of: p, for: id)
                        agentQuote = result
                        return result
                    }
                    if p.age >= 30, proposedYears > 2,
                       let alternative = RivalMarketSearch.veteranStartingTerms(short: deal, years: proposedYears,
                            guaranteePercent: guarantee, player: p, club: club, incumbent: incumbent, value: value,
                            agent: quote(), room: limits, market: m) {
                        deal = alternative
                    }
                    (deal, priorityGain, negotiation) = RivalMarketSearch.startingOffer(deal, player: p, club: club, gradeOfIncumbent: incumbent,
                                                                         value: value, agent: quote(), funding: limits, market: m)
                }
                let fraction = min(1, Double(deal.originalAnnual) / Double(value.estimate))
                let score: Double
                if spring {
                    if value.expectedRole < 0.60, let depth = incumbents[p.position], depth.count >= seats {
                        reserves[p.id] = SpringReserveCandidate(player: p, value: value, budget: spending, preference: preference,
                                                                read: staffSkills(of: p, for: id), assessment: staffGrade(of: p, for: id))
                    }
                    // Two men may both start here. Their ability, fit and repeatable production still distinguish them.
                    let contribution = Self.springContribution(value.projectedGrade, position: p.position,
                                                               depth: incumbents[p.position], seats: seats)
                    let returnWork = value.returnJob?.bidPriority ?? 0
                    let pairWork = (pairing?.weight ?? 0) * min(1, pairGain / 10) * 0.30
                    score = ((contribution * value.expectedRole + returnWork + pairWork) * fraction + priorityGain) * (0.85 + preference * 0.20)
                } else {
                    score = value.expectedRole * (0.6 + preference * 0.45) * fraction
                }
                bids.append((score, p.position, MarketOffer(playerID: p.id, clubID: id, deal: deal, negotiationNote: negotiation), priorityGain > 0))
            }
            bids.sort { $0.score == $1.score ? $0.offer.playerID < $1.offer.playerID : $0.score > $1.score }
            if !spring {
                if let first = bids.first {
                    plan.searches.append(RivalMarketSearch(club: id, position: first.position, candidates: [first.offer], openings: 1))
                }
                // In camp every position whose last place a veteran would win gets its own look (#410), not one per club.
                if m.phase == .camp {
                    var looked: Set<Position> = bids.first.map { [$0.position] } ?? []
                    for bid in bids where campChallengers.contains(bid.offer.playerID) && !looked.contains(bid.position)
                        && club.players.count + looked.count < limit {
                        looked.insert(bid.position)
                        plan.searches.append(RivalMarketSearch(club: id, position: bid.position, candidates: [bid.offer], openings: 1))
                    }
                }
                continue
            }
            let targets = restructureTargets.sorted {
                $0.score == $1.score ? $0.offer.playerID < $1.offer.playerID : $0.score > $1.score
            }
            if let target = targets.first(where: { candidate in
                let shortfall = candidate.offer.deal.current - (funding[candidate.position]?.first ?? 0)
                return rivalSalaryConversion(for: club, signing: candidate.position, shortfall: shortfall, ledger: m) != nil
            }) {
                bids.removeAll { $0.offer.playerID == target.offer.playerID }
                plan.searches.append(RivalMarketSearch(club: id, position: target.position, candidates: [target.offer], openings: 1,
                                                       preferences: [target.score]))
            }
            var selected: [Position: Int] = [:]
            var jobs = 0
            for bid in bids where selected[bid.position, default: 0] < openings[bid.position, default: 1] {
                selected[bid.position, default: 0] += 1
                jobs += 1
                if jobs == 5 { break }
            }
            let scores = Dictionary(bids.map { ($0.offer.playerID, $0.score) }, uniquingKeysWith: max)
            for pos in Position.allCases {
                let candidates = bids.lazy.filter { $0.position == pos }
                if (1...2).contains(m.round) {
                    for bid in candidates.prefix(2) where bid.starterUpgrade {
                        plan.inquiries[bid.offer.playerID, default: []].append(bid.offer)
                    }
                }
                if let count = selected[pos] {
                    let alternatives = RivalMarketSearch.alternatives(Array(candidates.map(\.offer)), for: club, reserves: reserves,
                                                                     market: m, funding: funding[pos] ?? [], openings: count) {
                        agentEvaluation(of: $0, for: id)
                    }
                    plan.searches.append(RivalMarketSearch(club: id, position: pos, candidates: alternatives, openings: count,
                                                           preferences: alternatives.map { scores[$0.playerID] ?? 0 }))
                }
            }
        }
        return plan
    }
}
