import Foundation
@testable import PersonnelCore

struct Signing: Encodable {
    let year, round, buyer, player: Int
    let name, position, projectedRole, scoutRange: String
    let buyingClubPositionSnaps, otherClubsPositionSnaps: Int
    let startingJobs: Int
    let springDepthRank, seasonWorkloadRank: Int?
    let projectedStarters: [String]
}

func load(_ path: String) throws -> Career {
    let disk = CareerDisk(directory: URL(fileURLWithPath: path))
    guard let id = try disk.ids().first else { throw CocoaError(.fileReadCorruptFile) }
    return try disk.load(id)
}

func reject(_ reason: String) -> NSError {
    NSError(domain: "FreeAgentRoles", code: 1, userInfo: [NSLocalizedDescriptionKey: reason])
}

var spring = try load(CommandLine.arguments[1])
let following = try load(CommandLine.arguments[3])
let year = spring.personnelYear
guard spring.id == following.id, spring.market?.phase == .freeAgency, spring.market?.round == 1,
      following.history.contains(where: { $0.year == year }),
      let seasonLedger = following.market?.transactionSeasons?[year],
      following.playerHistory?.values.contains(where: { $0.contains(where: { $0.year == year }) }) == true else {
    throw reject("Use the first round of spring bidding and a later save of that same career with the signed season on file.")
}

var results: [Signing] = []
var linesByClub: [Int: [Position: [Int: Int]]] = [:]
var clubsWithUnidentifiedPositions = Set<Int>()
for (id, seasons) in following.playerHistory ?? [:] {
    guard let record = seasons.first(where: { $0.year == year }) else { continue }
    for (club, line) in record.splits ?? [record.club: record.line] {
        guard let position = record.position else {
            if line.snaps > 0 { clubsWithUnidentifiedPositions.insert(club) }
            continue
        }
        linesByClub[club, default: [:]][position, default: [:]][id] = line.positionSnaps(at: position)
    }
}
for round in 1...6 {
    let before = spring
    try spring.resolveMarketRound()
    guard let decisions = spring.market?.lastBiddingRound, decisions.year == year, decisions.number == round else {
        throw reject("Missing spring bidding results.")
    }
    for entry in decisions.entries {
        guard let deal = entry.signing else { continue }
        let player = entry.player
        let value = before.evaluation(of: player, for: deal.club)
        var projectedTeam = before.clubs[deal.club].includingInjuredReserve(before.market?.reserves)
        projectedTeam.players.append(player)
        let recovery = MedicalCalendar.beforeContract(phase: .freeAgency, week: before.week, played: before.completedPreseasonGames, offset: 0)
        for i in projectedTeam.players.indices where projectedTeam.players[i].weeksOut > 0 {
            projectedTeam.players[i].weeksOut = max(0, projectedTeam.players[i].weeksOut - recovery)
        }
        // Run the coach's opening-depth evaluation using only information held before this bid.
        // The projected team is a copy and has no future rookies, camp reps or injuries.
        _ = before.setRivalOpeningDepth(&projectedTeam, previousSeason: before.market?.lastSeason ?? [:])
        let depth = projectedTeam.depth(at: player.position).filter { $0.weeksOut == 0 }
        let seats = player.position.startingJobs(in: projectedTeam.plan)
        let saved = following.priorSeasons(player.id).first { $0.year == year }
        let position = saved?.position ?? player.position
        let total = saved?.line.positionSnaps(at: position) ?? 0
        let atBuyer: Int
        if let splits = saved?.splits {
            atBuyer = splits[deal.club]?.positionSnaps(at: position) ?? 0
        } else {
            atBuyer = saved?.club == deal.club ? total : 0
        }
        let workload = linesByClub[deal.club]?[position]
        let playedRank = !clubsWithUnidentifiedPositions.contains(deal.club) && atBuyer > 0
            ? workload.map { 1 + $0.values.filter { $0 > atBuyer }.count } : nil
        results.append(Signing(year: year, round: round, buyer: deal.club, player: player.id, name: player.name,
                               position: position.rawValue, projectedRole: value.job,
                               scoutRange: before.proScoutingReport(for: player, observer: deal.club).range,
                               buyingClubPositionSnaps: atBuyer, otherClubsPositionSnaps: total - atBuyer,
                               startingJobs: seats, springDepthRank: depth.firstIndex { $0.id == player.id }.map { $0 + 1 },
                               seasonWorkloadRank: playedRank, projectedStarters: depth.prefix(seats).map(\.name)))
    }
}
let observed = seasonLedger.filter { $0.phase == .freeAgency }
let replay = spring.market?.transactionSeasons?[year]?.filter { $0.phase == .freeAgency }
guard !observed.isEmpty, replay == observed else {
    throw reject("The replay and the saved spring had different transactions. Their snap totals cannot be compared.")
}
try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
