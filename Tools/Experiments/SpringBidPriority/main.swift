import Foundation
@testable import PersonnelCore

struct Bid: Encodable {
    let club, player, annual, guaranteed, years, depth, starters, rushYards: Int
    let position: Position
    let score, grade, role, agentAsk, appeal: Double
}

struct ClubJobs: Encodable {
    let club: Int
    let plannedPosition: String
    let first, back: Bid?
    let punterOpen: Bool
}

struct Signing: Encodable {
    let club, player, annual, rushYards: Int
    let position: Position
}

struct SpringRound: Encodable {
    let seed: UInt64
    let round: Int
    let gm: Int?
    let bids: [ClubJobs]
    let signings: [Signing]
    let productiveBacksAtStart: [Int]
    let productiveBacksStillUnsigned: [Int]
}

func production(_ player: Athlete, in career: Career) -> Int {
    career.priorSeasons(player.id).first { $0.year == career.year }?.line.rushYards ?? 0
}

// Apply the first market pass to a copy. Earlier offers from another club do
// not commit this club's room before the engine starts matching bids.
func firstBid(_ search: RivalMarketSearch, club: GameClub, agents: [Int: Athlete],
              market: LeagueMarket, career: Career) -> Bid? {
    var trial = search
    while trial.active {
        let initial = trial.candidates[trial.cursor]
        guard let player = agents[initial.playerID],
              let opening = try? career.signingOpening(in: market, club: club, for: player, releasing: initial.releasing) else {
            trial.cursor += 1
            continue
        }
        let room = career.offerRoom(in: market, opening: opening, position: player.position, years: 4)
        let score = trial.preference
        guard let next = trial.nextOffers(signed: [], room: room, signingWeek: career.regularSigningWeek).first,
              let target = agents[next.offer.playerID] else { return nil }
        let deal = next.offer.deal
        let depth = club.depth(at: target.position)
            + (market.reserves?.injured[club.id] ?? []).filter { $0.position == target.position }
        let valuation = career.springBidValuation(of: target, for: club.id)
        let agent = career.agentEvaluation(of: target, for: club.id)
        return Bid(club: club.id, player: target.id, annual: deal.originalAnnual, guaranteed: deal.guaranteed,
                   years: deal.years, depth: depth.count, starters: target.position.startingJobs(in: club.plan),
                   rushYards: production(target, in: career), position: target.position, score: score,
                   grade: valuation.projectedGrade, role: valuation.expectedRole, agentAsk: market.acceptanceTarget(for: agent),
                   appeal: Evaluation.appeal(of: deal, to: target, club: opening.club, value: agent))
    }
    return nil
}

func springRound(_ career: inout Career, seed: UInt64, trackedBacks: Set<Int>) throws -> SpringRound {
    var preview = career
    preview.settleWaivers()
    guard var market = preview.market, market.phase == .freeAgency else { throw DealError.wrongPhase }
    let leagueYear = preview.personnelYear
    let players = LeagueMarket.neutralListing(market.freeAgents)
    let agents = Dictionary(uniqueKeysWithValues: players.map { ($0.id, $0) })
    let plan = try preview.rivalPlanAfterCloserLooks(in: &market, priority: players, user: preview.userClub, limit: 90)
    let byClub = Dictionary(grouping: plan.searches.enumerated(), by: { $0.element.club })
    let bids = preview.clubs.map { club in
        let punters = club.depth(at: .p).count
            + (market.reserves?.injured[club.id] ?? []).filter { $0.position == .p }.count
        let searches = (byClub[club.id] ?? []).sorted { lhs, rhs in
            lhs.element.preference == rhs.element.preference
                ? lhs.offset < rhs.offset : lhs.element.preference > rhs.element.preference
        }.map(\.element)
        let first = searches.lazy.compactMap { firstBid($0, club: club, agents: agents, market: market, career: preview) }.first
        let back = searches.lazy.filter { $0.position == .rb }
            .compactMap { firstBid($0, club: club, agents: agents, market: market, career: preview) }.first
        let plannedPosition = searches.first(where: \.active)?.position.rawValue ?? "noSearch"
        return ClubJobs(club: club.id, plannedPosition: plannedPosition, first: first, back: back,
                        punterOpen: punters < Position.p.startingJobs(in: club.plan))
    }

    let oldTransactions = career.market?.transactionSeasons?[leagueYear]?.count ?? 0
    try career.resolveMarketRound(settlingWaivers: true)
    guard let after = career.market, after.round == market.round + 1 else { throw DealError.wrongPhase }
    let news = after.transactionSeasons?[leagueYear]?.dropFirst(oldTransactions) ?? []
    let signings = news.compactMap { event -> Signing? in
        guard event.phase == .freeAgency, let player = event.playerIDs?.first,
              let target = agents[player], let club = event.clubIDs?.first, let report = after.signings?[player],
              report.club == club, event.summary.hasPrefix("\(target.name) chose ") else { return nil }
        return Signing(club: club, player: player, annual: report.terms.originalAnnual,
                       rushYards: production(target, in: career), position: target.position)
    }
    let possibleSignings = Set(players.map(\.id)).subtracting(after.freeAgents.map(\.id))
    precondition(Set(signings.map(\.player)) == possibleSignings, "Spring announcements should reconcile with the pool.")
    let unsigned = trackedBacks.intersection(after.freeAgents.map(\.id))
    return SpringRound(seed: seed, round: market.round, gm: preview.userClub, bids: bids, signings: signings,
                       productiveBacksAtStart: trackedBacks.intersection(agents.keys).sorted(),
                       productiveBacksStillUnsigned: unsigned.sorted())
}

let arguments = CommandLine.arguments.dropFirst()
guard !arguments.isEmpty, arguments.allSatisfy({ UInt64($0) != nil }) else {
    fputs("Usage: spring-bid-priority SEED [SEED ...] > rounds.jsonl\n", stderr)
    exit(2)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
let output = FileHandle.standardOutput
for seed in arguments.compactMap(UInt64.init) {
    var career = Career(seed: seed)
    guard let gm = career.openings.first else { throw CareerError.noVacancy }
    try career.acceptJob(gm)
    while !career.seasonEnded { try career.advanceWeek() }
    try career.openRetention()
    try career.openFreeAgency()
    let productiveBacks = Set((career.market?.freeAgents ?? [])
        .filter { $0.position == .rb && $0.weeksOut == 0 && production($0, in: career) >= 1_000 }.map(\.id))
    for _ in 1...6 {
        let round = try springRound(&career, seed: seed, trackedBacks: productiveBacks)
        output.write(try encoder.encode(round))
        output.write(Data([10]))
    }
}
