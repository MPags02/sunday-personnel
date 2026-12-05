import Foundation

public struct WaiverPlayer: Identifiable, Equatable, Codable {
    public var id: Int { athlete.id }
    public var athlete: Athlete
    public let formerClub: Int
    public internal(set) var contract: Deal
    public var agreedExtension: Deal?
    public var claims: [Int]
    var exits: [Int: WaiverExit]?
    public func releasing(for club: Int) -> Int? { exits?[club]?.player }
}

public struct ReserveLists: Equatable, Codable {
    public var practice: [Int: [Athlete]] = [:]
    public var injured: [Int: [Athlete]] = [:]
    public var depthBeforeInjury: [Int: Int]?
    /// Peers ahead on the full chart, including teammates also on IR.
    var peersAheadOnReturn: [Int: [Int]]?
    var openingPriority: [Int]?
    public var waivers: [WaiverPlayer] = []

    func returnRank(for id: Int, among active: [Athlete]) -> Int? {
        guard let peers = peersAheadOnReturn?[id] else { return depthBeforeInjury?[id] }
        return active.filter { peers.contains($0.id) }.count
    }

    mutating func rememberReturnOrder(_ depth: [Athlete], returning: [Athlete]) {
        let ids = Set(returning.map(\.id))
        if peersAheadOnReturn == nil { peersAheadOnReturn = [:] }
        for (rank, player) in depth.enumerated() where ids.contains(player.id) {
            peersAheadOnReturn?[player.id] = depth.prefix(rank).map(\.id)
        }
    }
}

extension Career {
    mutating func restoreInjuredDepthOrder() {
        guard var lists = market?.reserves else { return }
        var changed = false
        for (club, group) in lists.injured where clubs.indices.contains(club) {
            let missing = group.filter { lists.depthBeforeInjury?[$0.id] != nil && lists.peersAheadOnReturn?[$0.id] == nil }
            for (position, players) in Dictionary(grouping: missing, by: \.position) {
                let depth = clubs[club].depthIncludingReserves(at: position, reserves: lists)
                lists.rememberReturnOrder(depth, returning: players)
                changed = true
            }
        }
        if changed { market?.reserves = lists }
    }
}

extension LeagueMarket {
    mutating func recoverOffRosterPlayers(_ review: (inout Athlete) -> Void) {
        func recover(_ players: inout [Athlete]) {
            for index in players.indices where players[index].weeksOut > 0 {
                review(&players[index])
            }
        }
        recover(&freeAgents)
        guard var lists = reserves else { return }
        for club in Array(lists.injured.keys) { recover(&lists.injured[club, default: []]) }
        for club in Array(lists.practice.keys) { recover(&lists.practice[club, default: []]) }
        for index in lists.waivers.indices where lists.waivers[index].athlete.weeksOut > 0 {
            review(&lists.waivers[index].athlete)
        }
        reserves = lists
    }
}

public struct InjuryReturnReview {
    public let player: Athlete
    public let active, limit: Int
    public let priorRank: Int?
    public let currentDepth: String
    public let openSlot: String?
    public let options: [Exit]
    public var full: Bool { active >= limit }

    public struct Exit: Identifiable {
        public let release: ReleaseOption
        public let returnSlot, depthAfter: String
        public let roomAfter: Int
        public var id: Int { release.id }
        public var guarantee: Int { release.charges.reduce(0, +) }
    }
}

private extension GameClub {
    mutating func activate(_ player: Athlete, restoring rank: Int?) {
        players.append(player)
        if let rank { move(player.id, to: rank) }
    }

    func returnDepth(at position: Position) -> String {
        let players = depth(at: position).prefix(position.startingJobs(in: plan) + 1)
        return players.enumerated().map { index, athlete in
            "\(position.rawValue)\(index + 1) \(athlete.name)" + (athlete.weeksOut > 0 ? " (out \(athlete.weeksOut) wk)" : "")
        }.joined(separator: " · ")
    }
}

public extension Career {
    /// A deliberate roster move sets the corresponding place on the chart after clearance too.
    mutating func moveOnDepthChart(_ id: Int, to requestedRank: Int, for club: Int) {
        let team = clubs[club]
        guard let player = team.players.first(where: { $0.id == id }) else { return }
        let active = team.depth(at: player.position)
        let rank = min(max(requestedRank, 0), active.count - 1)
        guard active[rank].id != id else { return }
        if let reserves = market?.reserves, let injured = reserves.injured[club] {
            let returning = injured.filter { $0.position == player.position && reserves.depthBeforeInjury?[$0.id] != nil }
            if !returning.isEmpty {
                var depth = team.depthIncludingReserves(at: player.position, reserves: reserves)
                depth.removeAll { $0.id == id }
                let others = active.filter { $0.id != id }
                let after = rank > 0 ? depth.firstIndex { $0.id == others[rank - 1].id }.map { $0 + 1 } : nil
                depth.insert(player, at: after ?? 0)
                market?.reserves?.rememberReturnOrder(depth, returning: returning)
            }
        }
        clubs[club].move(id, to: rank)
    }

    func clearedFromIR(for club: Int) -> [Athlete] {
        (market?.reserves?.injured[club] ?? []).filter { $0.weeksOut == 0 }
    }

    func injuryReturn(for id: Int, club: Int) -> InjuryReturnReview? {
        guard clubs.indices.contains(club), let ledger = market,
              let player = clearedFromIR(for: club).first(where: { $0.id == id }) else { return nil }
        let team = clubs[club], limit = ledger.phase == .season ? 53 : 90
        let priorRank = ledger.reserves?.depthBeforeInjury?[id]
        let activeDepth = team.depth(at: player.position)
        let projected = ledger.reserves?.returnRank(for: id, among: activeDepth) ?? activeDepth.count
        let openSlot = team.players.count < limit ? "\(player.position.rawValue)\(min(activeDepth.count, max(0, projected)) + 1)" : nil
        let exits = team.players.count == limit ? releaseOptions(for: player, club: club) : []
        let options = exits.map { release in
            var after = team
            after.players.removeAll { $0.id == release.id }
            // The returning player's contract already counts on IR.
            let room = ledger.capRoom(for: after) - (release.charges.first ?? 0)
            let rank = ledger.reserves?.returnRank(for: id, among: after.depth(at: player.position))
            after.activate(player, restoring: rank)
            let slot = after.depth(at: player.position).firstIndex { $0.id == id }!
            return InjuryReturnReview.Exit(release: release, returnSlot: "\(player.position.rawValue)\(slot + 1)",
                                           depthAfter: after.returnDepth(at: release.player.position), roomAfter: room)
        }.sorted { a, b in
            let sameA = a.release.player.position == player.position, sameB = b.release.player.position == player.position
            if sameA != sameB { return sameA }
            if a.release.player.position != b.release.player.position {
                return a.release.player.position.rawValue < b.release.player.position.rawValue
            }
            return a.release.rank > b.release.rank
        }
        return InjuryReturnReview(player: player, active: team.players.count, limit: limit, priorRank: priorRank.map { $0 + 1 },
                                  currentDepth: team.returnDepth(at: player.position), openSlot: openSlot, options: options)
    }

    func considersPracticeJob(_ player: Athlete, club: Int) -> Bool {
        acceptsPracticePay(player, club: club) && !practiceActiveInterest().contains(player.id)
    }

    func practiceRecruitment(for club: Int) -> (available: [Athlete], waiting: Set<Int>) {
        guard let ledger = market, [.season, .camp].contains(ledger.phase) else { return ([], []) }
        let interest = practiceActiveInterest()
        var available: [Athlete] = [], waiting: Set<Int> = []
        for player in ledger.freeAgents where acceptsPracticePay(player, club: club) {
            if interest.contains(player.id) { waiting.insert(player.id) }
            else { available.append(player) }
        }
        return (available, waiting)
    }

    /// The player and his agent judge a practice job by the public read of him, never his true overall.
    internal func acceptsPracticePay(_ player: Athlete, club: Int) -> Bool {
        guard player.age <= 25 else { return false }
        let standing = overallRead(of: player, by: nil)
        guard standing < 77 else { return false }
        if standing < 65 { return true }
        let projection = evaluation(of: player, for: club)
        let patience = PlayerPreferences(player).ambition
        return projection.estimate <= Int(2_000 + (1 - patience) * 1_000)
    }

    mutating func placeOnIR(_ id: Int) throws {
        guard let club = userClub else { throw DealError.notEligible }
        try placeOnIR(id, for: club)
    }

    internal mutating func placeOnIR(_ id: Int, for club: Int) throws {
        guard let index = clubs[club].players.firstIndex(where: { $0.id == id && $0.weeksOut >= 2 }),
              market?.phase == .season else { throw DealError.notEligible }
        let position = clubs[club].players[index].position
        let rank = clubs[club].players[..<index].filter { $0.position == position }.count
        var lists = market?.reserves ?? ReserveLists()
        let fullDepth = clubs[club].depthIncludingReserves(at: position, reserves: lists)
        let player = clubs[club].players.remove(at: index)
        lists.rememberReturnOrder(fullDepth, returning: [player])
        if lists.depthBeforeInjury == nil { lists.depthBeforeInjury = [:] }
        lists.depthBeforeInjury?[id] = rank
        lists.injured[club, default: []].append(player)
        market?.reserves = lists
        market?.appendNews("\(clubs[club].name) moved \(player.name) to injured reserve with \(player.weeksOut) weeks projected recovery.", clubs: [club], players: [id])
    }

    mutating func activateReserve(_ id: Int, releasing exit: Int? = nil) throws {
        guard let club = userClub else { throw DealError.notEligible }
        guard let exit else {
            try activateReserve(id, for: club)
            return
        }
        guard let ledger = market,
              let returning = ledger.reserves?.injured[club]?.first(where: { $0.id == id && $0.weeksOut == 0 }),
              clubs[club].players.count == (ledger.phase == .season ? 53 : 90) else { throw DealError.replacementUnavailable }
        _ = try signingOpening(in: ledger, club: clubs[club], for: returning, releasing: exit)
        var next = self
        try next.release(exit, from: club)
        try next.activateReserve(id, for: club)
        guard let updated = next.market, updated.capRoom(for: next.clubs[club]) >= 0 else { throw DealError.overCap }
        self = next
    }

    internal mutating func activateReserve(_ id: Int, for club: Int) throws {
        guard var m = market, var lists = m.reserves else { throw DealError.notEligible }
        guard clubs[club].players.count < (m.phase == .season ? 53 : 90) else { throw DealError.fullRoster }
        let player: Athlete
        if let index = lists.injured[club]?.firstIndex(where: { $0.id == id && $0.weeksOut == 0 }) {
            player = lists.injured[club]!.remove(at: index)
        } else if let index = lists.practice[club]?.firstIndex(where: { $0.id == id }) {
            if let practice = m.contracts[id], practice.developmentalPay == .practice {
                let deal = Deal(developmental: .active, week: practicePayWeek, years: practice.firstActiveRookieTerm ?? 1)
                let affordable = deal.salaries.enumerated().allSatisfy { year, salary in
                    let alreadyReserved = year < practice.years ? practice.salaries[year] : 0
                    return salary - alreadyReserved <= m.capRoom(for: clubs[club], year: year)
                }
                guard affordable else { throw DealError.overCap }
                m.contracts[id] = deal
            }
            player = lists.practice[club]!.remove(at: index)
        } else { throw DealError.notEligible }
        let rank = lists.returnRank(for: id, among: clubs[club].depth(at: player.position))
        clubs[club].activate(player, restoring: rank)
        lists.depthBeforeInjury?.removeValue(forKey: id)
        lists.peersAheadOnReturn?.removeValue(forKey: id)
        m.reserves = lists
        m.appendNews("\(clubs[club].name) activated \(player.name).", clubs: [club], players: [id])
        market = m
    }

    mutating func signPracticePlayer(_ id: Int) throws {
        guard let club = userClub else { throw DealError.notEligible }
        try signPracticePlayer(id, for: club)
    }

    internal mutating func signPracticePlayer(_ id: Int, for club: Int, waiting: Set<Int>? = nil) throws {
        guard var m = market, [.camp,.season].contains(m.phase),
              let index = m.freeAgents.firstIndex(where: { $0.id == id && $0.age <= 25 }) else { throw DealError.notEligible }
        guard acceptsPracticePay(m.freeAgents[index], club: club), !(waiting ?? practiceActiveInterest()).contains(id) else { throw DealError.activeOffer }
        var lists = m.reserves ?? ReserveLists()
        guard (lists.practice[club]?.count ?? 0) < 12 else { throw DealError.fullRoster }
        var terms = Deal(developmental: .practice, week: practicePayWeek)
        if isFirstRookieContract(m.freeAgents[index], market: m) { terms.firstActiveRookieTerm = RookieScale.undraftedYears }
        guard m.capRoom(for: clubs[club]) >= terms.current + max(0, 53 - clubs[club].players.count) * 750 else { throw DealError.overCap }
        let player = m.freeAgents.remove(at: index)
        lists.practice[club, default: []].append(player)
        m.recordPracticeMembership(id, club: club)
        m.contracts[id] = terms
        m.unsignedSpringMarket?.players.remove(id)
        m.releasedFreeAgents?.players[id] = nil
        m.reserves = lists
        m.appendNews("\(player.name) joined the \(clubs[club].name) practice squad.", clubs: [club], players: [id])
        market = m
    }

    var openingPracticeRecruitment: Bool { market?.phase == .season && week == 1 && draftArchive != nil }

    mutating func releasePracticePlayer(_ id: Int) throws {
        guard let club = userClub, var ledger = market, [.camp,.season].contains(ledger.phase),
              let index = ledger.reserves?.practice[club]?.firstIndex(where: { $0.id == id }),
              let player = ledger.reserves?.practice[club]?.remove(at: index) else { throw DealError.notEligible }
        ledger.recordPracticeMembership(id, club: club)
        let old = ledger.contracts.removeValue(forKey: id)
        if let old { ledger.chargeRelease(old, club: club) }
        if let extensionDeal = ledger.extensions.removeValue(forKey: id) {
            ledger.chargeRelease(extensionDeal, club: club, offset: old?.years ?? 0)
        }
        ledger.rights[id] = nil
        ledger.noteRelease(id)
        ledger.noteOffseasonDeparture(id, from: club)
        ledger.freeAgents.append(player)
        ledger.appendNews("\(clubs[club].name) released \(player.name) from its practice squad.", clubs: [club], players: [id])
        market = ledger
    }

    private func openingActiveOffers() throws -> [MarketOffer] {
        guard market?.phase == .season, week == 1 else { return [] }
        var buyer = self
        buyer.settleWaivers()
        let vacancy = try buyer.prepareRivalRosters()
        guard let ledger = buyer.market, vacancy || buyer.dueForUpgradeReview || !ledger.offers.isEmpty else { return [] }
        let priority = LeagueMarket.neutralListing(ledger.freeAgents)
        var searches = try buyer.rivalMarketPlan(in: ledger, priority: priority, user: userClub, limit: 53).searches
        if buyer.dueForUpgradeReview {
            searches += try buyer.rivalReplacementSearches(in: ledger, priority: priority, user: userClub)
        }
        let available = Dictionary(uniqueKeysWithValues: priority.map { ($0.id, $0) })
        return searches.compactMap { search in
            guard let offer = search.candidates.first, let player = available[offer.playerID],
                  let opening = try? buyer.signingOpening(in: ledger, club: buyer.clubs[offer.clubID], for: player, releasing: offer.releasing),
                  offer.deal.fits(room: buyer.offerRoom(in: ledger, opening: opening, position: player.position, years: offer.deal.years)) else { return nil }
            return offer
        }
    }

    private func practiceActiveInterest() -> Set<Int> {
        let rivalOffers = (try? openingActiveOffers()) ?? []
        return fundedCampInterest().union(rivalOffers.map(\.playerID)).union(market?.offers.map(\.playerID) ?? [])
    }

    struct PracticeInvitation {
        let club: Int
        let player: Athlete
    }

    private func practicePlaces(for club: GameClub, ledger: LeagueMarket) -> Int {
        let room = ledger.capRoom(for: club)
        let openRosterCost = max(0, 53 - club.players.count) * 750
        let promotionBuffer = DevelopmentalPay.active.remaining(from: practicePayWeek) - practiceSigningCharge
        let available = max(0, 3 - (ledger.reserves?.practice[club.id]?.count ?? 0))
        return min(available, max(0, (room - openRosterCost - promotionBuffer) / practiceSigningCharge))
    }

    private func practiceCandidate(at position: Position, for club: GameClub, excluding: Set<Int>) -> Athlete? {
        let current = market?.freeAgents.filter {
            $0.position == position && !excluding.contains($0.id) && acceptsPracticePay($0, club: club.id)
        } ?? []
        let scored: [(player: Athlete, score: Double)] = current.map { player in
            let film = preseasonStatistics?[player.id]
            let read = staffSkills(of: player, for: club.id)
            let assessment = staffGrade(of: player, for: club.id)
            let score = CampDepth.score(player, club: club, film: film, read: read, assessment: assessment)
            return (player, score)
        }
        return scored.max { left, right in
            if left.score != right.score { return left.score < right.score }
            return left.player.id > right.player.id
        }?.player
    }

    /// Hold the practice invitation and the bidding club's payroll only where an active offer and a practice job compete.
    @discardableResult
    internal mutating func fillRivalPracticeSquads() throws -> [PracticeInvitation] {
        guard let ledger = market else { return [] }
        var invitations: [PracticeInvitation] = [], invited: Set<Int> = []
        for club in clubs where club.id != userClub {
            var places = practicePlaces(for: club, ledger: ledger)
            guard places > 0 else { continue }
            let positions = Position.allCases.sorted { a, b in
                // The club fills its thinnest rooms first, judged by its staff's read.
                let qualityA = club.depth(at: a).last.map { staffGrade(of: $0, for: club.id) } ?? 0
                let qualityB = club.depth(at: b).last.map { staffGrade(of: $0, for: club.id) } ?? 0
                return qualityA == qualityB ? a.rawValue < b.rawValue : qualityA < qualityB
            }
            for position in positions where places > 0 {
                guard let player = practiceCandidate(at: position, for: club, excluding: invited) else { continue }
                invited.insert(player.id)
                invitations.append(PracticeInvitation(club: club.id, player: player))
                places -= 1
            }
        }
        guard !invitations.isEmpty else { return [] }
        let offers = try openingActiveOffers() + ledger.offers
        let pending = Set(offers.map(\.playerID))
        let buyers = Set(offers.filter { invited.contains($0.playerID) }.map(\.clubID))
        var deferred: [PracticeInvitation] = []
        for invitation in invitations {
            if pending.contains(invitation.player.id) || buyers.contains(invitation.club) {
                deferred.append(invitation)
            } else {
                try signPracticePlayer(invitation.player.id, for: invitation.club, waiting: pending)
            }
        }
        return deferred
    }

    mutating func finishPracticeInvitations(_ invitations: [PracticeInvitation]) throws {
        for invitation in invitations {
            let club = clubs[invitation.club]
            guard let ledger = market, practicePlaces(for: club, ledger: ledger) > 0 else { continue }
            let waiting = Set(ledger.offers.map(\.playerID))
            let intended = ledger.freeAgents.first {
                $0.id == invitation.player.id && !waiting.contains($0.id) && acceptsPracticePay($0, club: club.id)
            }
            let player = intended ?? practiceCandidate(at: invitation.player.position, for: club, excluding: waiting)
            if let player { try signPracticePlayer(player.id, for: club.id, waiting: waiting) }
        }
    }

    /// A rival can seek a temporary starter when injuries exhaust its normal depth.
    internal mutating func prepareRivalRosters() throws -> Bool {
        var needsMarket = false
        for id in clubs.indices where id != userClub {
            for returning in market?.reserves?.injured[id] ?? [] where returning.weeksOut == 0 {
                if clubs[id].players.count >= 53 {
                    guard let ledger = market else { continue }
                    let team = clubs[id], position = returning.position
                    let depth = team.depth(at: position)
                    let healthy = depth.filter { $0.weeksOut == 0 }
                    let exit: Athlete?
                    func read(_ player: Athlete) -> Int { staffGrade(of: player, for: id) }
                    let returningRead = read(returning)
                    if healthy.count < position.startingJobs(in: team.plan) {
                        // A healthy player can return to an empty job even when his temporary roster slot went to another position.
                        exit = surplusReserve(covering: position, club: team, ledger: ledger)
                            ?? depth.filter { $0.weeksOut > 0 && read($0) <= returningRead }.min { read($0) < read($1) }
                    } else {
                        exit = depth.filter { read($0) <= returningRead }.min { read($0) < read($1) }
                    }
                    guard let replacement = exit,
                          let opening = try? signingOpening(in: ledger, club: team, for: returning, releasing: replacement.id),
                          (opening.releaseCharges.first ?? 0) <= ledger.capRoom(for: opening.club) else { continue }
                    try release(replacement.id, from: id)
                }
                try activateReserve(returning.id, for: id)
                let returningRead = staffGrade(of: returning, for: id)
                let rank = clubs[id].depth(at: returning.position).filter { staffGrade(of: $0, for: id) > returningRead }.count
                clubs[id].move(returning.id, to: rank)
            }
            let depth = Dictionary(grouping: clubs[id].players, by: \.position)
            for position in Position.allCases {
                let group = depth[position] ?? []
                let jobs = position.startingJobs(in: clubs[id].plan)
                guard group.filter({ $0.weeksOut == 0 }).count < jobs else { continue }
                if clubs[id].players.count >= 53 {
                    guard let injury = group.filter({ $0.weeksOut >= 2 }).max(by: { $0.weeksOut < $1.weeksOut }) else { continue }
                    try placeOnIR(injury.id, for: id)
                }
                if let ledger = market, let reserve = ledger.reserves?.practice[id]?.filter({
                    $0.position == position && $0.weeksOut == 0
                        && practicePromotionCharge($0.id) <= ledger.capRoom(for: clubs[id])
                }).max(by: { staffGrade(of: $0, for: id) < staffGrade(of: $1, for: id) }) {
                    try activateReserve(reserve.id, for: id)
                }
                if clubs[id].depth(at: position).filter({ $0.weeksOut == 0 }).count < jobs { needsMarket = true }
            }
        }
        return needsMarket
    }

}
