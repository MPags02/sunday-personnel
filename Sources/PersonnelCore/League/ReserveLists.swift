import Foundation

public struct WaiverPlayer: Identifiable, Equatable, Codable {
    public var id: Int { athlete.id }
    public let athlete: Athlete
    public let formerClub: Int
    public let contract: Deal
    public var agreedExtension: Deal?
    public var claims: [Int]
}

public struct ReserveLists: Equatable, Codable {
    public var practice: [Int: [Athlete]] = [:]
    public var injured: [Int: [Athlete]] = [:]
    public var waivers: [WaiverPlayer] = []
}

public extension Career {
    mutating func placeOnIR(_ id: Int) throws {
        guard let club = userClub, let index = clubs[club].players.firstIndex(where: { $0.id == id && $0.weeksOut >= 2 }),
              market?.phase == .season else { throw DealError.notEligible }
        let player = clubs[club].players.remove(at: index)
        var lists = market?.reserves ?? ReserveLists()
        lists.injured[club, default: []].append(player)
        market?.reserves = lists
        market?.appendNews("\(player.name) moved to injured reserve with \(player.weeksOut) weeks projected recovery.")
    }

    mutating func activateReserve(_ id: Int) throws {
        guard let club = userClub, var m = market, var lists = m.reserves else { throw DealError.notEligible }
        guard clubs[club].players.count < (m.phase == .season ? 53 : 90) else { throw DealError.fullRoster }
        let player: Athlete
        if let index = lists.injured[club]?.firstIndex(where: { $0.id == id && $0.weeksOut == 0 }) {
            player = lists.injured[club]!.remove(at: index)
        } else if let index = lists.practice[club]?.firstIndex(where: { $0.id == id }) {
            player = lists.practice[club]!.remove(at: index)
        } else { throw DealError.notEligible }
        clubs[club].players.append(player)
        m.reserves = lists
        m.appendNews("\(clubs[club].name) activated \(player.name).")
        market = m
    }

    mutating func signPracticePlayer(_ id: Int) throws {
        guard let club = userClub, var m = market, [.camp,.season].contains(m.phase),
              let index = m.freeAgents.firstIndex(where: { $0.id == id && $0.age <= 25 }) else { throw DealError.notEligible }
        var lists = m.reserves ?? ReserveLists()
        guard (lists.practice[club]?.count ?? 0) < 12 else { throw DealError.fullRoster }
        guard m.cap - m.committed(clubs[club]) >= 750 + max(0, 53 - clubs[club].players.count) * 750 else { throw DealError.overCap }
        let player = m.freeAgents.remove(at: index)
        lists.practice[club, default: []].append(player)
        m.contracts[id] = try Deal(annual: 750, years: 1, guaranteed: 250, shape: .even)
        m.reserves = lists
        m.appendNews("\(player.name) joined the \(clubs[club].name) practice squad.")
        market = m
    }

    mutating func claim(_ id: Int) throws {
        guard let club = userClub, var m = market, var lists = m.reserves,
              let index = lists.waivers.firstIndex(where: { $0.id == id }),
              lists.waivers[index].formerClub != club else { throw DealError.notEligible }
        guard m.committed(clubs[club]) + lists.waivers[index].contract.current <= m.cap else { throw DealError.overCap }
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
                    m.committed(club) + waiver.contract.current <= m.cap { winner = id; break }
            }
            if let winner {
                let repayment = waiver.contract.releaseCharges + (waiver.agreedExtension?.releaseCharges ?? [])
                for i in repayment.indices where m.dead[waiver.formerClub]?.indices.contains(i) == true {
                    m.dead[waiver.formerClub]?[i] -= repayment[i]
                }
                m.contracts[waiver.id] = waiver.contract
                m.extensions[waiver.id] = waiver.agreedExtension
                clubs[winner].players.append(waiver.athlete)
                m.appendNews("\(clubs[winner].name) claimed \(waiver.athlete.name) on waivers.")
            } else {
                m.freeAgents.append(waiver.athlete)
                m.appendNews("\(waiver.athlete.name) cleared waivers.")
            }
        }
        lists.waivers = []
        m.reserves = lists
        market = m
    }
}
