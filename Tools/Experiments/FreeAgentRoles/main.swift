import Foundation
@testable import PersonnelCore

struct Signing: Encodable {
    let year, round, buyer, player: Int
    let name, position, projectedRole, scoutRange: String
    let buyingClubPositionSnaps, otherClubsPositionSnaps: Int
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
        let saved = following.priorSeasons(player.id).first { $0.year == year }
        let position = saved?.position ?? player.position
        let total = saved?.line.positionSnaps(at: position) ?? 0
        let atBuyer: Int
        if let splits = saved?.splits {
            atBuyer = splits[deal.club]?.positionSnaps(at: position) ?? 0
        } else {
            atBuyer = saved?.club == deal.club ? total : 0
        }
        results.append(Signing(year: year, round: round, buyer: deal.club, player: player.id, name: player.name,
                               position: position.rawValue, projectedRole: value.job,
                               scoutRange: before.proScoutingReport(for: player, observer: deal.club).range,
                               buyingClubPositionSnaps: atBuyer, otherClubsPositionSnaps: total - atBuyer))
    }
}
let observed = seasonLedger.filter { $0.phase == .freeAgency }
let replay = spring.market?.transactionSeasons?[year]?.filter { $0.phase == .freeAgency }
guard !observed.isEmpty, replay == observed else {
    throw reject("The replay and the saved spring had different transactions. Their snap totals cannot be compared.")
}
try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
