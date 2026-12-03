import Foundation

/// One spring's compensatory free agents (#275). Saved; a career saved before this spring has none and earns no
/// compensatory picks for that spring.
struct CompensatoryLedger: Codable, Equatable {
    /// The league year the free agents signed for. The draft that follows that season holds the picks.
    let year: Int
    /// Unrestricted free agents whose contracts expired, with the club that lost each one.
    var departures: [Int: Int] = [:]
    /// Those free agents who signed with another club during the spring market.
    var signings: [Int: CompensatorySigning] = [:]
}

struct CompensatorySigning: Codable, Equatable {
    let club, annual: Int
    /// The signing club released him before the cutoff week, so he no longer counts for either club.
    var released: Bool?
}

/// A compensatory free agent valued by the public formula: his new contract's average salary rank,
/// his share of his new club's snaps and his postseason honors. No rating enters the formula.
public struct CompensatoryFreeAgent: Equatable {
    public let playerID: Int
    public let name: String
    public let position: Position
    public let formerClub, newClub: Int
    public let annual: Int
    public let salaryPoints, snapPoints, honorPoints: Int
    /// Share of the league's players valued above him, from 0 (the best) to 1.
    public let percentile: Double
    /// The round he is worth, or nil when he falls outside the top 35 percent and does not qualify.
    public let round: Int?
    public var points: Int { salaryPoints + snapPoints + honorPoints }
}

public enum CompensatoryPickKind: String, Codable {
    case regular = "Net loss", netValue = "Net value", supplemental = "Supplemental"
}

/// A compensatory pick added to a draft (#275). Older drafts have none.
public struct CompensatoryAward: Codable, Equatable {
    public let club, round: Int
    /// Its place among the compensatory picks at the end of its round, from 1.
    public let order: Int
    public let kind: CompensatoryPickKind
    /// The lost free agent the pick replaces. Net value and supplemental picks have none.
    public let playerID: Int?
    public let playerName: String?
    public let points: Int
}

/// The NFL's published method (CBA Article 26 and Appendix V, as described by the league and Over the Cap):
/// qualifying unrestricted free agents are ranked by contract value, playing time and honors; the top 35 percent
/// qualify, in rounds 3 to 7 by percentile; signings cancel losses round for round; at most 4 picks per club and
/// 32 in all, with supplemental seventh-round picks filling any shortfall.
public enum CompensatoryFormula {
    /// Percentile ceilings for rounds 3 to 7.
    public static let roundCutoffs: [(round: Int, share: Double)] = [(3, 0.05), (4, 0.10), (5, 0.15), (6, 0.25), (7, 0.35)]
    public static let honorPoints = 20
    public static let minimumSnapShare = 25
    public static let perClub = 4
    public static let leagueTotal = 32
    public static let netValueMargin = 300
    /// A new club that releases its compensatory free agent before this regular-season week takes him out of the formula.
    public static let releaseCutoffWeek = 10

    public static let summary = [
        "Counts unrestricted free agents whose contracts expired and who signed elsewhere during the spring market. Released players do not count.",
        "Value = average-salary rank among league contracts + share of the new club's offensive, defensive or kicking snaps (25 percent minimum, up to 100) + 20 for a season award.",
        "Top 5 percent of league players earn round 3, then 10 percent round 4, 15 percent round 5, 25 percent round 6, 35 percent round 7.",
        "Each qualifying signing cancels a lost free agent of the same round first, then a lower one, then a higher one. Unmatched losses become picks at the end of their round.",
        "At most 4 picks per club and 32 in the league. Equal losses and signings can still earn a round 7 pick when the losses are worth 300 more points.",
    ]

    static func round(for percentile: Double) -> Int? {
        roundCutoffs.first { percentile < $0.share }?.round
    }

    /// Pair a club's signings against its losses (Appendix V, section 3). Returns the unmatched losses and whether
    /// the remaining value earns a net value pick.
    static func net(lost: [CompensatoryFreeAgent], gained: [CompensatoryFreeAgent]) -> (picks: [CompensatoryFreeAgent], netValue: Bool) {
        let ranked = { (a: CompensatoryFreeAgent, b: CompensatoryFreeAgent) -> Bool in
            a.points == b.points ? a.playerID < b.playerID : a.points > b.points
        }
        var open = lost.filter { $0.round != nil }.sorted(by: ranked)
        let signed = gained.filter { $0.round != nil }.sorted(by: ranked)
        for gain in signed {
            guard !open.isEmpty, let tier = gain.round else { break }
            // The same round first, then the most valuable lower loss, then the closest higher loss.
            let index = open.firstIndex { $0.round == tier }
                ?? open.firstIndex { ($0.round ?? 0) > tier }
                ?? open.lastIndex { ($0.round ?? 0) < tier }
            if let index { open.remove(at: index) }
        }
        let lostCount = lost.filter { $0.round != nil }.count
        let netValue = open.isEmpty && lostCount > 0 && lostCount == signed.count
            && lost.filter { $0.round != nil }.map(\.points).reduce(0, +) - signed.map(\.points).reduce(0, +) >= netValueMargin
        return (open, netValue)
    }

    /// Every club's picks under the league caps, ordered within each round by the lost player's value.
    /// `draftOrder` lists clubs in the draft's order and places the supplemental picks.
    static func awards(lost: [Int: [CompensatoryFreeAgent]], gained: [Int: [CompensatoryFreeAgent]],
                       clubs: Int, draftOrder: [Int]) -> [CompensatoryAward] {
        struct Candidate { let club, round, points: Int; let player: CompensatoryFreeAgent?; let kind: CompensatoryPickKind }
        var regular: [Candidate] = [], netValue: [Candidate] = []
        for club in 0..<clubs {
            let result = net(lost: lost[club] ?? [], gained: gained[club] ?? [])
            regular += result.picks.map { Candidate(club: club, round: $0.round!, points: $0.points, player: $0, kind: .regular) }
            if result.netValue { netValue.append(Candidate(club: club, round: 7, points: 0, player: nil, kind: .netValue)) }
        }
        regular.sort { a, b in
            if a.round != b.round { return a.round < b.round }
            if a.points != b.points { return a.points > b.points }
            return (a.player?.playerID ?? a.club) < (b.player?.playerID ?? b.club)
        }
        // Each club keeps its four most valuable picks, then the league keeps its 32 most valuable.
        let netOrder = netValue.sorted { (draftOrder.firstIndex(of: $0.club) ?? $0.club) < (draftOrder.firstIndex(of: $1.club) ?? $1.club) }
        var counts: [Int: Int] = [:], kept: [Candidate] = []
        for candidate in regular + netOrder where kept.count < leagueTotal && counts[candidate.club, default: 0] < perClub {
            kept.append(candidate)
            counts[candidate.club, default: 0] += 1
        }
        // Supplemental picks fill the league's 32 at the end of round 7 in draft order.
        var cursor = 0
        while kept.count < leagueTotal, !draftOrder.isEmpty {
            kept.append(Candidate(club: draftOrder[cursor % draftOrder.count], round: 7, points: 0, player: nil, kind: .supplemental))
            cursor += 1
        }
        var placed: [Int: Int] = [:]
        return kept.map { pick in
            placed[pick.round, default: 0] += 1
            return CompensatoryAward(club: pick.club, round: pick.round, order: placed[pick.round]!, kind: pick.kind,
                                     playerID: pick.player?.playerID, playerName: pick.player?.name, points: pick.points)
        }
    }
}

public extension Career {
    /// The compensatory free agents of the current spring or season, valued from the season so far.
    func compensatoryFreeAgents() -> (lost: [Int: [CompensatoryFreeAgent]], gained: [Int: [CompensatoryFreeAgent]]) {
        guard let m = market, let ledger = m.compensatory else { return ([:], [:]) }
        let people = currentPersonnel()
        let leagueYear = ledger.year
        let season = year == leagueYear
        // Every signed player on a roster or injured reserve forms the ranking the free agents are placed in.
        var pool: [(id: Int, club: Int, position: Position, annual: Int)] = []
        for club in clubs {
            for p in club.players + (m.reserves?.injured[club.id] ?? []) {
                if let annual = m.contracts[p.id]?.regularMarketAnnual { pool.append((p.id, club.id, p.position, annual)) }
            }
        }
        var entries: [Int: CompensatorySigning] = [:]
        for (id, signing) in ledger.signings where signing.released != true && people[id] != nil { entries[id] = signing }
        for (id, signing) in entries {
            if let i = pool.firstIndex(where: { $0.id == id }) { pool[i].annual = signing.annual; pool[i].club = signing.club }
            else if let p = people[id]?.player { pool.append((id, signing.club, p.position, signing.annual)) }
        }
        let annuals = pool.map(\.annual).sorted(by: >)
        func salaryPoints(_ annual: Int) -> Int {
            let rank = 1 + (annuals.firstIndex { $0 <= annual } ?? annuals.count)
            return max(0, annuals.count - rank)
        }
        let awarded = Set((honors ?? []).filter { $0.year == leagueYear }.flatMap { [$0.mvp, $0.defender] })
        var sideTotals: [Int: [String: Int]] = [:]
        func side(_ position: Position) -> String {
            switch position {
            case .qb, .rb, .wr, .te, .ot, .og, .c: return "offense"
            case .k: return "kick"
            case .p: return "punt"
            default: return "defense"
            }
        }
        func line(_ id: Int, club: Int) -> PlayerLine? {
            guard season else { return nil }
            if let local = teamStatistics?[club]?[id] { return local }
            return teamStatistics == nil ? statistics[id] : nil
        }
        func share(_ id: Int, position: Position, club: Int) -> Int {
            guard let mine = line(id, club: club)?.positionSnaps(at: position), mine > 0 else { return 0 }
            if sideTotals[club] == nil {
                var totals: [String: Int] = [:]
                let ids = teamStatistics?[club].map { Array($0.keys) } ?? clubs[club].players.map(\.id)
                for other in ids {
                    guard let p = people[other]?.player, let snaps = line(other, club: club)?.positionSnaps(at: p.position) else { continue }
                    totals[side(p.position)] = max(totals[side(p.position)] ?? 0, snaps)
                }
                sideTotals[club] = totals
            }
            let total = max(mine, sideTotals[club]?[side(position)] ?? 0)
            let percent = Int((Double(mine) * 100 / Double(total)).rounded())
            return percent >= CompensatoryFormula.minimumSnapShare ? min(100, percent) : 0
        }
        let values = pool.map { entry in
            salaryPoints(entry.annual) + share(entry.id, position: entry.position, club: entry.club)
                + (awarded.contains(entry.id) ? CompensatoryFormula.honorPoints : 0)
        }.sorted(by: >)
        var lost: [Int: [CompensatoryFreeAgent]] = [:], gained: [Int: [CompensatoryFreeAgent]] = [:]
        for (id, signing) in entries.sorted(by: { $0.key < $1.key }) {
            guard let former = ledger.departures[id], let p = people[id]?.player else { continue }
            let salary = salaryPoints(signing.annual), snaps = share(id, position: p.position, club: signing.club)
            let honor = awarded.contains(id) ? CompensatoryFormula.honorPoints : 0
            let total = salary + snaps + honor
            let above = values.firstIndex { $0 <= total } ?? values.count
            let percentile = Double(above) / Double(max(1, values.count))
            let agent = CompensatoryFreeAgent(playerID: id, name: p.name, position: p.position, formerClub: former,
                newClub: signing.club, annual: signing.annual, salaryPoints: salary, snapPoints: snaps, honorPoints: honor,
                percentile: percentile, round: CompensatoryFormula.round(for: percentile))
            lost[former, default: []].append(agent)
            gained[signing.club, default: []].append(agent)
        }
        return (lost, gained)
    }

    /// The picks the formula gives today. During the season this is a projection from the snaps played so far.
    func projectedCompensatoryAwards() -> [CompensatoryAward] {
        let agents = compensatoryFreeAgents()
        return CompensatoryFormula.awards(lost: agents.lost, gained: agents.gained, clubs: clubs.count,
                                          draftOrder: upcomingDraftPriority)
    }

    /// The finished season's compensatory picks join the next draft, where they can be traded like any pick.
    internal mutating func awardCompensatoryPicks() {
        guard let ledger = market?.compensatory, ledger.year == year, var office = draft, office.year == year + 1,
              office.compensatoryAwards == nil, office.order.isEmpty else { return }
        let awards = projectedCompensatoryAwards()
        office.compensatoryAwards = awards
        draft = office
        for award in awards {
            pickRights?.append(PickRight(year: office.year, round: award.round, original: award.club, owner: award.club,
                                         compensatory: award.order))
        }
        let byClub = Dictionary(grouping: awards, by: \.club)
        for club in byClub.keys.sorted() {
            let rounds = byClub[club]!.map { "R\($0.round)" }.joined(separator: ", ")
            market?.appendNews("\(clubs[club].name) received \(byClub[club]!.count) compensatory \(byClub[club]!.count == 1 ? "pick" : "picks") for the \(office.year) draft: \(rounds).",
                               clubs: [club])
        }
    }

    /// The club report lines on compensatory picks. Every input is public: contracts, snaps and season awards.
    func compensatoryReport(for club: Int, named: (Athlete) -> String) -> [String] {
        var lines: [String] = []
        if let office = draft, let awards = office.compensatoryAwards {
            for award in awards where award.club == club {
                let slot = office.compensatorySlot(round: award.round, order: award.order)
                let reason = award.playerName.map { "for losing \($0)" } ?? award.kind.rawValue.lowercased() + " pick"
                lines.append("\(office.year) draft · R\(award.round) #\(slot) \(reason)")
            }
        }
        guard let ledger = market?.compensatory, ledger.year >= year, draft?.compensatoryAwards == nil || ledger.year > year else {
            return lines
        }
        let agents = compensatoryFreeAgents()
        let people = currentPersonnel()
        let projected = projectedCompensatoryAwards().filter { $0.club == club }
        let season = ledger.year == year
        func describe(_ agent: CompensatoryFreeAgent, _ other: Int) -> String {
            let name = people[agent.playerID].map { named($0.player) } ?? agent.name
            let worth = agent.round.map { "worth R\($0)" } ?? "does not qualify"
            let snaps = season ? " · \(agent.snapPoints) snap points" : ""
            return "\(agent.position.rawValue) \(name) · \(clubs[other].name) · \(contractDollars(agent.annual)) a year\(snaps) · \(agent.points) points · \(worth)"
        }
        for agent in agents.lost[club] ?? [] { lines.append("Lost · " + describe(agent, agent.newClub)) }
        for agent in agents.gained[club] ?? [] { lines.append("Signed · " + describe(agent, agent.formerClub)) }
        guard !lines.isEmpty || !projected.isEmpty else { return [] }
        let draftYear = ledger.year + 1
        let outlook = projected.isEmpty ? "None" : projected.map { "R\($0.round)" }.joined(separator: ", ")
        lines.append("\(draftYear) projection · \(outlook)" + (season ? " (snaps so far)" : " (before any snaps)"))
        return lines
    }
}

extension LeagueMarket {
    /// A spring free agent whose contract expired with this club (#275).
    mutating func noteCompensatoryDeparture(_ player: Int, from club: Int, leagueYear: Int) {
        if compensatory?.year != leagueYear { compensatory = CompensatoryLedger(year: leagueYear) }
        compensatory?.departures[player] = club
    }

    /// A departed free agent signed with another club during the spring market.
    mutating func noteCompensatorySigning(_ player: Int, club: Int, deal: Deal, leagueYear: Int) {
        guard [.freeAgency, .draft].contains(phase), let ledger = compensatory, ledger.year == leagueYear,
              let former = ledger.departures[player], former != club else { return }
        compensatory?.signings[player] = CompensatorySigning(club: club, annual: deal.originalAnnual)
    }

    /// A new club that cuts its compensatory free agent before the cutoff week takes him out of the formula.
    mutating func noteCompensatoryRelease(_ player: Int, from club: Int) {
        guard let signing = compensatory?.signings[player], signing.club == club, signing.released != true else { return }
        if phase != .season || (newsWeek ?? 1) < CompensatoryFormula.releaseCutoffWeek {
            compensatory?.signings[player]?.released = true
        }
    }
}
