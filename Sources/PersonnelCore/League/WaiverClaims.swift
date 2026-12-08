import Foundation

struct WaiverExit: Equatable, Codable {
    let player: Int
    let terms: ReleaseTerms
}

extension WaiverPlayer {
    public var salaries: [Int] { contract.salaries + (agreedExtension?.salaries ?? []) }
    public var remainingGuarantee: Int { contract.guaranteed + (agreedExtension?.guaranteed ?? 0) }
}

extension Career {
    public var waiverPriority: [Int] {
        if market?.phase != .season { return upcomingDraftPriority }
        if week >= 4 { return Standings.ranked(Standings.table(schedule)).reversed().map(\.id) }
        if let order = market?.reserves?.openingPriority, order.count == clubs.count { return order }
        // Older saves predate storage of the draft order. Use their actual prior standings when available.
        if let finish = history.last { return Standings.ranked(finish.standings).reversed().map(\.id) }
        return clubs.indices.sorted { a, b in
            let lhs = offices[a].lastWins, rhs = offices[b].lastWins
            return lhs == rhs ? a < b : lhs < rhs
        }
    }

    private func claimRoom(_ waiver: WaiverPlayer, opening: SigningOpening, ledger: LeagueMarket) -> [Int] {
        let pay = waiver.salaries, dead = opening.releaseCharges
        let guaranteedYears = dead.lastIndex(where: { $0 > 0 }).map { $0 + 1 } ?? 0
        return (0..<max(pay.count, guaranteedYears)).map { year in
            let salary = pay.indices.contains(year) ? pay[year] : 0
            let room: Int
            if ledger.phase.preparesNextSeason {
                room = signingRoom(ledger, club: opening.club, signing: waiver.athlete.position, offset: year)
            } else { room = ledger.capRoom(for: opening.club, year: year) }
            return room - salary - opening.capExpense(in: ledger, year: year)
        }
    }

    public func waiverRoom(_ waiver: WaiverPlayer, for club: Int, releasing: Int?) throws -> [Int] {
        guard let ledger = market else { throw DealError.notEligible }
        let opening = try signingOpening(in: ledger, club: clubs[club], for: waiver.athlete, releasing: releasing)
        return claimRoom(waiver, opening: opening, ledger: ledger)
    }

    public mutating func claim(_ id: Int, releasing: Int? = nil) throws {
        guard let club = userClub, let ledger = market, var lists = ledger.reserves,
              let i = lists.waivers.firstIndex(where: { $0.id == id }), lists.waivers[i].formerClub != club else {
            throw DealError.notEligible
        }
        guard try waiverRoom(lists.waivers[i], for: club, releasing: releasing).allSatisfy({ $0 >= 0 }) else {
            throw DealError.overCap
        }
        if !lists.waivers[i].claims.contains(club) { lists.waivers[i].claims.append(club) }
        if let releasing, let terms = ReleaseTerms(releasing, ledger: ledger) {
            if lists.waivers[i].exits == nil { lists.waivers[i].exits = [:] }
            lists.waivers[i].exits?[club] = WaiverExit(player: releasing, terms: terms)
        } else { lists.waivers[i].exits?[club] = nil }
        market?.reserves = lists
    }

    public mutating func withdrawClaim(_ id: Int) throws {
        guard let club = userClub, let i = market?.reserves?.waivers.firstIndex(where: { $0.id == id }),
              market?.reserves?.waivers[i].claims.contains(club) == true else { throw DealError.notEligible }
        market?.reserves?.waivers[i].claims.removeAll { $0 == club }
        market?.reserves?.waivers[i].exits?[club] = nil
    }

    /// The slot a club's staff gives a newcomer: ahead of the first player in `depth` it reads lower, by its own read
    /// of him and of each player already there. A waiver claim also goes ahead of an injured player.
    func staffNewcomerRank(for newcomer: Athlete, among depth: ArraySlice<Athlete>, club: Int, aheadOfInjured: Bool = false) -> Int? {
        let grade = staffGrade(of: newcomer, for: club)
        return depth.firstIndex { (aheadOfInjured && $0.weeksOut > 0) || staffGrade(of: $0, for: club) < grade }
    }

    /// The club's staff read of the player in its last starting seat, ranking healthy starters and starters due back
    /// from injured reserve by that read. Nil when the club lacks a full set. A rival's waiver and upgrade screens
    /// compare newcomers with it.
    func weakestStarterRead(_ club: GameClub, at position: Position, ledger: LeagueMarket,
                            healthyDepth: [Athlete]? = nil) -> Int? {
        let seats = position.startingJobs(in: club.plan)
        let healthy = healthyDepth ?? club.depth(at: position).filter { $0.weeksOut == 0 }
        let returning = ledger.reserves?.injured[club.id]?.filter { $0.position == position } ?? []
        let grades = (Array(healthy.prefix(seats)) + returning).map { staffGrade(of: $0, for: club.id) }.sorted(by: >)
        return grades.count < seats ? nil : grades[seats - 1]
    }

    private func rivalWaiverOpening(_ waiver: WaiverPlayer, maximumSalary: Int, club: GameClub,
                                    ledger: LeagueMarket) -> SigningOpening? {
        let player = waiver.athlete, pos = player.position
        guard player.weeksOut == 0 else { return nil }
        let seats = pos.startingJobs(in: club.plan)
        let healthy = club.depth(at: pos).filter { $0.weeksOut == 0 }
        // The club judges its own starter and the waiver player by the same staff read its GM's screens would show.
        let starter = weakestStarterRead(club, at: pos, ledger: ledger, healthyDepth: healthy)
        let vacant = starter == nil
        let incumbent = starter ?? 0
        guard vacant || (ledger.phase == .season && staffGrade(of: player, for: club.id) + 8 >= incumbent + 6) else { return nil }
        guard tradeInbox?.contains(where: { $0.buyer == club.id && $0.seller == userClub && $0.reason != nil }) != true else { return nil }
        var exit: Athlete?
        if club.players.count >= (ledger.phase == .season ? 53 : 90) {
            exit = expendableReserve(at: pos, healthy: healthy, seats: seats, club: club, ledger: ledger)
            if exit == nil && vacant {
                // A club missing a healthy starter can use surplus depth elsewhere.
                exit = surplusReserve(covering: pos, club: club, ledger: ledger)
            }
            guard exit != nil else { return nil }
        }
        let value = waiverClaimValuation(of: player, for: club.id, releasing: exit?.id)
        guard vacant || (value.projectedGrade >= Double(incumbent + 6) && value.expectedRole >= 0.6),
              maximumSalary <= value.estimate,
              let opening = try? signingOpening(in: ledger, club: club, for: player, releasing: exit?.id),
              claimRoom(waiver, opening: opening, ledger: ledger).allSatisfy({ $0 >= 0 }) else { return nil }
        return opening
    }

    public mutating func settleWaivers() {
        guard var ledger = market, let queue = ledger.reserves?.waivers, !queue.isEmpty else { return }
        let priority = waiverPriority
        ledger.reserves?.waivers = []
        for waiver in queue {
            let maximumSalary = waiver.salaries.max() ?? 0
            var winner: SigningOpening?
            let filed = userClub.map { waiver.claims.contains($0) } == true
            for id in priority where id != waiver.formerClub {
                let team = clubs[id]
                if id == userClub {
                    guard filed else { continue }
                    let exit = waiver.exits?[id]
                    guard exit?.terms == ReleaseTerms(exit?.player, ledger: ledger),
                          let opening = try? signingOpening(in: ledger, club: team, for: waiver.athlete, releasing: exit?.player),
                          claimRoom(waiver, opening: opening, ledger: ledger).allSatisfy({ $0 >= 0 }) else {
                        ledger.appendNews("Claim expired for \(waiver.athlete.name). The roster, guarantee or cap room changed.",
                                          clubs: [id], players: [waiver.id])
                        continue
                    }
                    winner = opening
                } else {
                    winner = rivalWaiverOpening(waiver, maximumSalary: maximumSalary, club: team, ledger: ledger)
                }
                if winner != nil { break }
            }
            var audience = [waiver.formerClub]
            if filed, let userClub { audience.append(userClub) }
            if let opening = winner {
                let id = opening.club.id
                if let outgoing = opening.released { ledger.recordRelease(outgoing, from: clubs[id]) }
                let repayment = waiver.contract.releaseCharges + (waiver.agreedExtension?.releaseCharges ?? [])
                for year in repayment.indices where ledger.dead[waiver.formerClub]?.indices.contains(year) == true {
                    ledger.dead[waiver.formerClub]?[year] -= repayment[year]
                }
                ledger.contracts[waiver.id] = waiver.contract
                ledger.extensions[waiver.id] = waiver.agreedExtension
                clubs[id] = opening.club
                clubs[id].players.append(waiver.athlete)
                if id != userClub {
                    let depth = opening.club.depth(at: waiver.athlete.position)
                    let rank = staffNewcomerRank(for: waiver.athlete, among: depth[...], club: id, aheadOfInjured: true) ?? depth.count
                    clubs[id].move(waiver.id, to: rank)
                }
                if !audience.contains(id) { audience.append(id) }
                ledger.appendNews("\(clubs[id].name) claimed \(waiver.athlete.name) on waivers from \(clubs[waiver.formerClub].name).",
                                  clubs: audience, players: [waiver.id], waiver: WaiverNotice(name: waiver.athlete.name, former: clubs[waiver.formerClub].name, winner: clubs[id].name))
            } else {
                ledger.freeAgents.append(waiver.athlete)
                ledger.appendNews("\(waiver.athlete.name) cleared waivers.", clubs: audience, players: [waiver.id],
                                  waiver: WaiverNotice(name: waiver.athlete.name, former: clubs[waiver.formerClub].name, winner: nil))
            }
        }
        market = ledger
    }
}
