import Foundation

public struct WaiverPlayer: Identifiable, Equatable, Codable {
    public var id: Int { athlete.id }
    public var athlete: Athlete
    public let formerClub: Int
    public let contract: Deal
    public var agreedExtension: Deal?
    public var claims: [Int]
    var exits: [Int: WaiverExit]?
    public func releasing(for club: Int) -> Int? { exits?[club]?.player }
}

public struct ReserveLists: Equatable, Codable {
    public var practice: [Int: [Athlete]] = [:]
    public var injured: [Int: [Athlete]] = [:]
    public var depthBeforeInjury: [Int: Int]?
    var openingPriority: [Int]?
    public var waivers: [WaiverPlayer] = []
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
    func clearedFromIR(for club: Int) -> [Athlete] {
        (market?.reserves?.injured[club] ?? []).filter { $0.weeksOut == 0 }
    }

    func injuryReturn(for id: Int, club: Int) -> InjuryReturnReview? {
        guard clubs.indices.contains(club), let ledger = market,
              let player = clearedFromIR(for: club).first(where: { $0.id == id }) else { return nil }
        let team = clubs[club], limit = ledger.phase == .season ? 53 : 90
        let rank = ledger.reserves?.depthBeforeInjury?[id]
        let exits = team.players.count == limit ? releaseOptions(for: player, club: club) : []
        let options = exits.map { release in
            var after = team
            after.players.removeAll { $0.id == release.id }
            // The returning player's contract already counts on IR.
            let room = ledger.cap - ledger.committed(after) - (release.charges.first ?? 0)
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
        return InjuryReturnReview(player: player, active: team.players.count, limit: limit, priorRank: rank.map { $0 + 1 },
                                  currentDepth: team.returnDepth(at: player.position), options: options)
    }

    func considersPracticeJob(_ player: Athlete, club: Int) -> Bool {
        acceptsPracticePay(player, club: club) && !fundedCampInterest().contains(player.id)
    }

    func practiceRecruitment(for club: Int) -> (available: [Athlete], waiting: Set<Int>) {
        guard let ledger = market, [.season, .camp].contains(ledger.phase) else { return ([], []) }
        let interest = fundedCampInterest()
        var available: [Athlete] = [], waiting: Set<Int> = []
        for player in ledger.freeAgents where acceptsPracticePay(player, club: club) {
            if interest.contains(player.id) { waiting.insert(player.id) }
            else { available.append(player) }
        }
        return (available, waiting)
    }

    private func acceptsPracticePay(_ player: Athlete, club: Int) -> Bool {
        guard player.age <= 25, player.grade < 77, market?.offers.contains(where: { $0.playerID == player.id }) != true else { return false }
        if player.grade < 65 { return true }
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
        let player = clubs[club].players.remove(at: index)
        var lists = market?.reserves ?? ReserveLists()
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
        guard let updated = next.market, updated.committed(next.clubs[club]) <= updated.cap else { throw DealError.overCap }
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
                    return salary - alreadyReserved <= m.cap - m.committed(clubs[club], year: year)
                }
                guard affordable else { throw DealError.overCap }
                m.contracts[id] = deal
            }
            player = lists.practice[club]!.remove(at: index)
        } else { throw DealError.notEligible }
        clubs[club].activate(player, restoring: lists.depthBeforeInjury?.removeValue(forKey: id))
        m.reserves = lists
        m.appendNews("\(clubs[club].name) activated \(player.name).", clubs: [club], players: [id])
        market = m
    }

    mutating func signPracticePlayer(_ id: Int) throws {
        guard let club = userClub else { throw DealError.notEligible }
        try signPracticePlayer(id, for: club)
    }

    internal mutating func signPracticePlayer(_ id: Int, for club: Int) throws {
        guard var m = market, [.camp,.season].contains(m.phase),
              let index = m.freeAgents.firstIndex(where: { $0.id == id && $0.age <= 25 }) else { throw DealError.notEligible }
        guard considersPracticeJob(m.freeAgents[index], club: club) else { throw DealError.activeOffer }
        var lists = m.reserves ?? ReserveLists()
        guard (lists.practice[club]?.count ?? 0) < 12 else { throw DealError.fullRoster }
        var terms = Deal(developmental: .practice, week: practicePayWeek)
        if isFirstRookieContract(m.freeAgents[index], market: m) { terms.firstActiveRookieTerm = RookieScale.undraftedYears }
        guard m.cap - m.committed(clubs[club]) >= terms.current + max(0, 53 - clubs[club].players.count) * 750 else { throw DealError.overCap }
        let player = m.freeAgents.remove(at: index)
        lists.practice[club, default: []].append(player)
        m.contracts[id] = terms
        m.reserves = lists
        m.appendNews("\(player.name) joined the \(clubs[club].name) practice squad.", clubs: [club], players: [id])
        market = m
    }

    var openingPracticeRecruitment: Bool { market?.phase == .season && week == 1 && draftArchive != nil }

    mutating func releasePracticePlayer(_ id: Int) throws {
        guard let club = userClub, var ledger = market, [.camp,.season].contains(ledger.phase),
              let index = ledger.reserves?.practice[club]?.firstIndex(where: { $0.id == id }),
              let player = ledger.reserves?.practice[club]?.remove(at: index) else { throw DealError.notEligible }
        let old = ledger.contracts.removeValue(forKey: id)
        if let old { ledger.chargeRelease(old, club: club) }
        if let extensionDeal = ledger.extensions.removeValue(forKey: id) {
            ledger.chargeRelease(extensionDeal, club: club, offset: old?.years ?? 0)
        }
        ledger.rights[id] = nil
        ledger.freeAgents.append(player)
        ledger.appendNews("\(clubs[club].name) released \(player.name) from its practice squad.", clubs: [club], players: [id])
        market = ledger
    }

    internal mutating func fillRivalPracticeSquads() throws {
        for id in clubs.indices where id != userClub {
            guard let ledger = market else { return }
            let club = clubs[id]
            let room = ledger.cap - ledger.committed(club)
            let remainingPlaces = max(0, 3 - (ledger.reserves?.practice[id]?.count ?? 0))
            let openRosterCost = max(0, 53 - club.players.count) * 750
            let promotionBuffer = DevelopmentalPay.active.remaining(from: practicePayWeek) - practiceSigningCharge
            let count = min(remainingPlaces, max(0, (room - openRosterCost - promotionBuffer) / practiceSigningCharge))
            guard count > 0 else { continue }
            let positions = Position.allCases.sorted { a,b in
                let qualityA = club.depth(at: a).last?.grade ?? 0
                let qualityB = club.depth(at: b).last?.grade ?? 0
                return qualityA == qualityB ? a.rawValue < b.rawValue : qualityA < qualityB
            }
            var signed = 0
            for position in positions where signed < count {
                let candidates = market?.freeAgents.filter { $0.position == position && considersPracticeJob($0, club: id) } ?? []
                let ranked = candidates.map { player in
                    let score = CampDepth.score(player, club: club, film: preseasonStatistics?[player.id])
                    return (player: player, score: score)
                }
                guard let player = ranked.max(by: {
                    $0.score == $1.score ? $0.player.id > $1.player.id : $0.score < $1.score
                })?.player else { continue }
                try signPracticePlayer(player.id, for: id)
                signed += 1
            }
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
                    if healthy.count < position.startingJobs(in: team.plan) {
                        // A healthy player can return to an empty job even when his temporary roster slot went to another position.
                        exit = surplusReserve(covering: position, club: team, ledger: ledger)
                            ?? depth.filter { $0.weeksOut > 0 && $0.grade <= returning.grade }.min { $0.grade < $1.grade }
                    } else {
                        exit = depth.filter { $0.grade <= returning.grade }.min { $0.grade < $1.grade }
                    }
                    guard let replacement = exit,
                          let opening = try? signingOpening(in: ledger, club: team, for: returning, releasing: replacement.id),
                          ledger.committed(opening.club) + (opening.releaseCharges.first ?? 0) <= ledger.cap else { continue }
                    try release(replacement.id, from: id)
                }
                try activateReserve(returning.id, for: id)
                let rank = clubs[id].depth(at: returning.position).filter { $0.grade > returning.grade }.count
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
                        && practicePromotionCharge($0.id) <= ledger.cap - ledger.committed(clubs[id])
                }).max(by: { $0.grade < $1.grade }) {
                    try activateReserve(reserve.id, for: id)
                }
                if clubs[id].depth(at: position).filter({ $0.weeksOut == 0 }).count < jobs { needsMarket = true }
            }
        }
        return needsMarket
    }

}
