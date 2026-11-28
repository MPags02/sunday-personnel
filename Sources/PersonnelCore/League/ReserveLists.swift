import Foundation

public struct WaiverPlayer: Identifiable, Equatable, Codable {
    public var id: Int { athlete.id }
    public var athlete: Athlete
    public let formerClub: Int
    public let contract: Deal
    public var agreedExtension: Deal?
    public var claims: [Int]
}

public struct ReserveLists: Equatable, Codable {
    public var practice: [Int: [Athlete]] = [:]
    public var injured: [Int: [Athlete]] = [:]
    public var depthBeforeInjury: [Int: Int]?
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

public extension Career {
    func considersPracticeJob(_ player: Athlete, club: Int) -> Bool {
        guard player.age <= 25, market?.offers.contains(where: { $0.playerID == player.id }) != true else { return false }
        if player.grade < 65 { return true }
        let projection = evaluation(of: player, for: club)
        let patience = PlayerPreferences(player).ambition
        return projection.estimate <= Int(2_000 + (1 - patience) * 1_000) && player.grade < 77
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

    mutating func activateReserve(_ id: Int) throws {
        guard let club = userClub else { throw DealError.notEligible }
        try activateReserve(id, for: club)
    }

    internal mutating func activateReserve(_ id: Int, for club: Int) throws {
        guard var m = market, var lists = m.reserves else { throw DealError.notEligible }
        guard clubs[club].players.count < (m.phase == .season ? 53 : 90) else { throw DealError.fullRoster }
        let player: Athlete
        if let index = lists.injured[club]?.firstIndex(where: { $0.id == id && $0.weeksOut == 0 }) {
            player = lists.injured[club]!.remove(at: index)
        } else if let index = lists.practice[club]?.firstIndex(where: { $0.id == id }) {
            player = lists.practice[club]!.remove(at: index)
        } else { throw DealError.notEligible }
        clubs[club].players.append(player)
        if let rank = lists.depthBeforeInjury?.removeValue(forKey: id) { clubs[club].move(id, to: rank) }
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
        guard m.cap - m.committed(clubs[club]) >= 750 + max(0, 53 - clubs[club].players.count) * 750 else { throw DealError.overCap }
        let player = m.freeAgents.remove(at: index)
        lists.practice[club, default: []].append(player)
        m.contracts[id] = try Deal(annual: 750, years: 1, guaranteed: 250, shape: .even)
        m.reserves = lists
        m.appendNews("\(player.name) joined the \(clubs[club].name) practice squad.", clubs: [club], players: [id])
        market = m
    }

    internal mutating func fillRivalPracticeSquads() throws {
        for id in clubs.indices where id != userClub {
            guard let ledger = market else { return }
            let club = clubs[id]
            let room = ledger.cap - ledger.committed(club)
            let count = min(3, max(0, (room - 1_500) / 750))
            guard count > 0 else { continue }
            let positions = Position.allCases.sorted { a,b in
                let qualityA = club.depth(at: a).last?.grade ?? 0
                let qualityB = club.depth(at: b).last?.grade ?? 0
                return qualityA == qualityB ? a.rawValue < b.rawValue : qualityA < qualityB
            }
            var signed = 0
            for position in positions where signed < count {
                let candidates = market?.freeAgents.filter { $0.position == position && $0.age <= 25 && $0.grade <= 64 } ?? []
                guard let player = candidates.filter({ considersPracticeJob($0, club: id) }).max(by: { $0.grade < $1.grade }) else { continue }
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
                    let backups = clubs[id].depth(at: returning.position)
                    // Keep the healthy starter if he has won the job. Reopen a slot only if the
                    // returning player is a better choice than the least valuable active reserve.
                    guard let replacement = backups.min(by: { $0.grade < $1.grade }), returning.grade >= replacement.grade else { continue }
                    try release(replacement.id, from: id)
                }
                try activateReserve(returning.id, for: id)
                let rank = clubs[id].depth(at: returning.position).filter { $0.grade > returning.grade }.count
                clubs[id].move(returning.id, to: rank)
            }
            let depth = Dictionary(grouping: clubs[id].players, by: \.position)
            for position in Position.allCases {
                let group = depth[position] ?? []
                guard group.filter({ $0.weeksOut == 0 }).count < position.startingJobs else { continue }
                if clubs[id].players.count >= 53 {
                    guard let injury = group.filter({ $0.weeksOut >= 2 }).max(by: { $0.weeksOut < $1.weeksOut }) else { continue }
                    try placeOnIR(injury.id, for: id)
                }
                if let reserve = market?.reserves?.practice[id]?.filter({ $0.position == position && $0.weeksOut == 0 }).max(by: { $0.grade < $1.grade }) {
                    try activateReserve(reserve.id, for: id)
                }
                if clubs[id].depth(at: position).filter({ $0.weeksOut == 0 }).count < position.startingJobs { needsMarket = true }
            }
        }
        return needsMarket
    }

    mutating func claim(_ id: Int) throws {
        guard let club = userClub, var m = market, var lists = m.reserves,
              let index = lists.waivers.firstIndex(where: { $0.id == id }),
              lists.waivers[index].formerClub != club else { throw DealError.notEligible }
        guard canAssume(lists.waivers[index], club: clubs[club], ledger: m) else { throw DealError.overCap }
        guard clubs[club].players.count < (m.phase == .season ? 53 : 90) else { throw DealError.fullRoster }
        if !lists.waivers[index].claims.contains(club) { lists.waivers[index].claims.append(club) }
        m.reserves = lists
        market = m
    }

    mutating func settleWaivers() {
        guard var m = market, var lists = m.reserves, !lists.waivers.isEmpty else { return }
        let ranked = Standings.ranked(Standings.table(schedule)).reversed().map(\.id)
        for waiver in lists.waivers {
            var winner: Int?
            for id in ranked where id != waiver.formerClub {
                let club = clubs[id]
                let interested = id == userClub ? waiver.claims.contains(id) :
                    club.depth(at: waiver.athlete.position).count < waiver.athlete.position.startingJobs
                if interested && club.players.count < (m.phase == .season ? 53 : 90) &&
                    canAssume(waiver, club: club, ledger: m) { winner = id; break }
            }
            if let winner {
                let repayment = waiver.contract.releaseCharges + (waiver.agreedExtension?.releaseCharges ?? [])
                for i in repayment.indices where m.dead[waiver.formerClub]?.indices.contains(i) == true {
                    m.dead[waiver.formerClub]?[i] -= repayment[i]
                }
                m.contracts[waiver.id] = waiver.contract
                m.extensions[waiver.id] = waiver.agreedExtension
                clubs[winner].players.append(waiver.athlete)
                m.appendNews("\(clubs[winner].name) claimed \(waiver.athlete.name) on waivers from \(clubs[waiver.formerClub].name).",
                             clubs: [winner,waiver.formerClub], players: [waiver.id])
            } else {
                m.freeAgents.append(waiver.athlete)
                m.appendNews("\(waiver.athlete.name) cleared waivers.", clubs: [waiver.formerClub], players: [waiver.id])
            }
        }
        lists.waivers = []
        m.reserves = lists
        market = m
    }

    private func canAssume(_ waiver: WaiverPlayer, club: GameClub, ledger: LeagueMarket) -> Bool {
        let salaries = waiver.contract.salaries + (waiver.agreedExtension?.salaries ?? [])
        return salaries.enumerated().allSatisfy { year, salary in
            ledger.committed(club, year: year) + salary <= ledger.cap
        }
    }
}
