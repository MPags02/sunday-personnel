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

public enum InjuredReserveEligibility: Equatable {
    case eligible
    case gamesRemaining(Int)
    case seasonEnding
    case clubLimit
    case playerLimit
}

struct InjuredReserveSeason: Equatable, Codable {
    enum Return: String, Codable {
        case inSeason, designatedAtCutdown, seasonEnding
    }

    struct Placement: Equatable, Codable {
        let firstWeek: Int
        let entry: Return
    }

    var placements: [Int: Placement] = [:]
    var clubDesignations: [Int: Int] = [:]
    var playerDesignations: [Int: Int] = [:]
    var cutdownDesignations: [Int: Int] = [:]

    mutating func designate(_ id: Int, club: Int) {
        clubDesignations[club, default: 0] += 1
        playerDesignations[id, default: 0] += 1
    }
}

public struct ReserveLists: Equatable, Codable {
    var injuredReserveSeason: InjuredReserveSeason?
    public var practice: [Int: [Athlete]] = [:]
    public var injured: [Int: [Athlete]] = [:]
    public var depthBeforeInjury: [Int: Int]?
    /// Peers ahead on the full chart, including teammates also on IR.
    var peersAheadOnReturn: [Int: [Int]]?
    var openingPriority: [Int]?
    public var waivers: [WaiverPlayer] = []
    /// The practice players the GM has protected from other clubs (#508). Careers saved before this have none.
    var practiceProtected: [Int: [Int]]?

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

extension GameClub {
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
        (market?.reserves?.injured[club] ?? []).filter {
            $0.weeksOut == 0 && injuredReserveEligibility(for: $0.id, club: club) == .eligible
        }
    }

    func injuredReserveEligibility(for id: Int, club: Int) -> InjuredReserveEligibility {
        let season = market?.reserves?.injuredReserveSeason
        let placement = season?.placements[id]
        if placement?.entry == .seasonEnding { return .seasonEnding }
        if market?.phase == .camp, placement?.entry == .designatedAtCutdown { return .gamesRemaining(4) }
        guard market?.phase == .season else { return .seasonEnding }
        if week > 18 && !hasPostseasonGame(for: club) { return .seasonEnding }
        if let placement {
            var games = schedule.lazy.filter { $0.played && $0.week >= placement.firstWeek && $0.includes(club) }.count
            // A top seed's Wild Card bye counts. A regular-season bye has no completed fixture.
            if placement.firstWeek <= 19, week > 19,
               schedule.contains(where: { $0.week == 20 && $0.includes(club) }),
               !schedule.contains(where: { $0.week == 19 && $0.includes(club) }) {
                games += 1
            }
            if games < 4 { return .gamesRemaining(4 - games) }
        }
        // Earlier saves have no placement date. They can use the new budget after medical clearance.
        if placement?.entry != .designatedAtCutdown {
            if (season?.playerDesignations[id] ?? 0) >= 2 { return .playerLimit }
            if injuredReserveReturnsRemaining(for: club) == 0 { return .clubLimit }
        }
        return .eligible
    }

    /// The most players a club may hold on its practice squad.
    /// The NFL's sixteen (#508). Every club has the same limit.
    static var practiceSquadLimit: Int { 16 }

    /// Practice players a club may shield from other clubs at one time, as the NFL allows each week.
    static var practiceProtectionLimit: Int { 4 }

    func injuredReserveReturnsRemaining(for club: Int) -> Int {
        let postseason = week > 18 && market?.phase == .season
        if postseason && !hasPostseasonGame(for: club) { return 0 }
        let limit = postseason ? 10 : 8
        return max(0, limit - (market?.reserves?.injuredReserveSeason?.clubDesignations[club] ?? 0))
    }

    func cutdownInjuryDesignationsRemaining(for club: Int) -> Int {
        guard market?.phase == .camp, (campGamesPlayed ?? 0) >= 3 else { return 0 }
        let used = market?.reserves?.injuredReserveSeason?.cutdownDesignations[club] ?? 0
        return max(0, 2 - used)
    }

    private func hasPostseasonGame(for club: Int) -> Bool {
        if schedule.contains(where: { $0.week == week && $0.includes(club) }) { return true }
        return week == 19 && Standings.seeds(Standings.table(schedule), conference: club / 16).first == club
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
            let room = ledger.capRoom(for: after) - (release.charges.first ?? 0) - ledger.bonusAcceleration(for: release.id)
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

    mutating func placeOnIR(_ id: Int, designatingReturn: Bool = false) throws {
        guard let club = userClub else { throw DealError.notEligible }
        try placeOnIR(id, for: club, designatingReturn: designatingReturn)
    }

    internal mutating func placeOnIR(_ id: Int, for club: Int, designatingReturn: Bool = false) throws {
        guard clubs.indices.contains(club), let phase = market?.phase, [.season, .camp].contains(phase),
              let index = clubs[club].players.firstIndex(where: { $0.id == id && $0.weeksOut >= 2 }) else {
            throw DealError.notEligible
        }
        if designatingReturn {
            guard cutdownInjuryDesignationsRemaining(for: club) > 0,
                  clubs[club].players[index].weeksOut >= 4 else { throw DealError.notEligible }
        }
        let entry: InjuredReserveSeason.Return
        if phase == .season { entry = .inSeason }
        else { entry = designatingReturn ? .designatedAtCutdown : .seasonEnding }
        let position = clubs[club].players[index].position
        let rank = clubs[club].players[..<index].filter { $0.position == position }.count
        var lists = market?.reserves ?? ReserveLists()
        let fullDepth = clubs[club].depthIncludingReserves(at: position, reserves: lists)
        let player = clubs[club].players.remove(at: index)
        lists.rememberReturnOrder(fullDepth, returning: [player])
        if lists.depthBeforeInjury == nil { lists.depthBeforeInjury = [:] }
        lists.depthBeforeInjury?[id] = rank
        lists.injured[club, default: []].append(player)
        var season = lists.injuredReserveSeason ?? InjuredReserveSeason()
        season.placements[id] = .init(firstWeek: phase == .camp ? 1 : week, entry: entry)
        if entry == .designatedAtCutdown {
            season.designate(id, club: club)
            season.cutdownDesignations[club, default: 0] += 1
        }
        lists.injuredReserveSeason = season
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
              let returning = clearedFromIR(for: club).first(where: { $0.id == id }),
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
        if let index = lists.injured[club]?.firstIndex(where: { $0.id == id }) {
            guard lists.injured[club]?[index].weeksOut == 0,
                  injuredReserveEligibility(for: id, club: club) == .eligible else { throw DealError.notEligible }
            player = lists.injured[club]!.remove(at: index)
            var season = lists.injuredReserveSeason ?? InjuredReserveSeason()
            let placement = season.placements.removeValue(forKey: id)
            if placement?.entry != .designatedAtCutdown { season.designate(id, club: club) }
            lists.injuredReserveSeason = season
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
        guard (lists.practice[club]?.count ?? 0) < Self.practiceSquadLimit else { throw DealError.fullRoster }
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
        let available = max(0, Self.practiceSquadLimit - (ledger.reserves?.practice[club.id]?.count ?? 0))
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
        // Each rival's open places and its rooms, thinnest first, judged by its staff's read.
        var seats: [(club: GameClub, places: Int, positions: [Position], taken: [Position: Int])] = []
        for club in clubs where club.id != userClub {
            let places = practicePlaces(for: club, ledger: ledger)
            guard places > 0 else { continue }
            let positions = Position.allCases.sorted { a, b in
                let qualityA = club.depth(at: a).last.map { staffGrade(of: $0, for: club.id) } ?? 0
                let qualityB = club.depth(at: b).last.map { staffGrade(of: $0, for: club.id) } ?? 0
                return qualityA == qualityB ? a.rawValue < b.rawValue : qualityA < qualityB
            }
            seats.append((club, places, positions, [:]))
        }
        // The clubs take turns, one player a round, so a pool smaller than the open places is shared and
        // not emptied by the first club in line. A room takes at most half its roster size in practice
        // players, so a squad of sixteen spreads across the positions (#508).
        var added = true
        while added {
            added = false
            for index in seats.indices where seats[index].places > 0 {
                let club = seats[index].club
                for position in seats[index].positions
                where seats[index].taken[position, default: 0] < max(1, position.rosterSize / 2) {
                    guard let player = practiceCandidate(at: position, for: club, excluding: invited) else { continue }
                    invited.insert(player.id)
                    invitations.append(PracticeInvitation(club: club.id, player: player))
                    seats[index].taken[position, default: 0] += 1
                    seats[index].places -= 1
                    added = true
                    break
                }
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

    internal mutating func placeRivalCutdownInjuries(for club: Int) throws {
        guard (campGamesPlayed ?? 0) >= 3, market?.phase == .camp else { return }
        let team = clubs[club]
        let candidates = team.players.filter { player in
            player.weeksOut >= 4 && team.depth(at: player.position).prefix(player.position.rosterSize).contains { $0.id == player.id }
        }.sorted { a, b in
            let first = staffGrade(of: a, for: club), second = staffGrade(of: b, for: club)
            return first != second ? first > second : a.id < b.id
        }
        for player in candidates {
            let canReturn = player.weeksOut <= 14 && cutdownInjuryDesignationsRemaining(for: club) > 0
            try placeOnIR(player.id, for: club, designatingReturn: canReturn)
        }
    }

    /// A rival can seek a temporary starter when injuries exhaust its normal depth.
    internal mutating func prepareRivalRosters() throws -> Bool {
        var needsMarket = false
        for id in clubs.indices where id != userClub {
            for returning in clearedFromIR(for: id) where injuredReserveEligibility(for: returning.id, club: id) == .eligible {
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
                          opening.capExpense(in: ledger, year: 0) <= ledger.capRoom(for: opening.club) else { continue }
                    try release(replacement.id, from: id)
                }
                try activateReserve(returning.id, for: id)
                let returningRead = staffGrade(of: returning, for: id)
                let rank = clubs[id].depth(at: returning.position).filter { staffGrade(of: $0, for: id) > returningRead }.count
                clubs[id].move(returning.id, to: rank)
            }
            if market?.phase == .season {
                let longInjuries = clubs[id].players.filter { $0.weeksOut >= 4 }.sorted {
                    $0.weeksOut != $1.weeksOut ? $0.weeksOut > $1.weeksOut : $0.id < $1.id
                }
                for player in longInjuries {
                    // IR keeps the salary on the books. Only open another discretionary spot when the club can fund it.
                    let open = max(0, 53 - clubs[id].players.count)
                    let room = market?.capRoom(for: clubs[id]) ?? 0
                    guard room >= (open + 1) * LeagueMarket.minimumSalary else { break }
                    try placeOnIR(player.id, for: id)
                    needsMarket = true
                }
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
                // Still short: a player on another club's practice squad can be signed to the 53 when the staff
                // reads him above every free agent at the position (#508).
                if clubs[id].depth(at: position).filter({ $0.weeksOut == 0 }).count < jobs,
                   let target = practiceTarget(at: position, for: id) {
                    try? signFromPracticeSquad(target.id, for: id)
                }
                if clubs[id].depth(at: position).filter({ $0.weeksOut == 0 }).count < jobs { needsMarket = true }
            }
        }
        return needsMarket
    }

}
