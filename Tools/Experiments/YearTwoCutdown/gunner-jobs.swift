import Foundation
@testable import PersonnelCore

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
let game = try disk.load(UUID(uuidString: CommandLine.arguments[2])!)
let ledger = game.market!
var experienced = 0, cuts = 0, liveJobs = 0
func accomplishments(_ id: Int) -> Int {
    let line = ledger.lastSeason[id]
    return (line?.puntStops ?? 0) + (line?.puntsDowned ?? 0)
}
func gunners(_ team: GameClub) throws -> [Athlete] {
    let active = try AvailableRoster(team)
    let eleven = active.specialTeams(.puntCoverage, specialist: active.byPosition[.p]?.first)
    return Array(eleven[SpecialTeamsUnit.puntGunnerSlots])
}
for club in game.clubs {
    let team = club.id
    var updated = game
    try updated.completeCampRoster(for: team)
    let actual = updated.clubs[team]
    let left = try gunners(actual)
    let recorded = club.players.filter { $0.weeksOut == 0 && accomplishments($0.id) >= 2 }
    experienced += recorded.count
    let cutsHere = recorded.filter { p in !actual.players.contains { $0.id == p.id } }
    for player in cutsHere {
        cuts += 1
        // Preserve the real chart and signing; compare a retained player only against the existing gunners.
        // A reserve returned to a club where the coach cannot use him is a negative control.
        var proposed = club
        proposed.players = club.players.filter { p in p.id == player.id || actual.players.contains { $0.id == p.id } }
        let already = Set(proposed.players.map(\.id))
        proposed.players += actual.players.filter { !already.contains($0.id) }
        if game.userClub != team { _ = game.setRivalOpeningDepth(&proposed, previousSeason: ledger.lastSeason) }
        let right = try gunners(proposed)
        let slot = right.firstIndex(where: { $0.id == player.id })
        if slot != nil { liveJobs += 1 }
        let capSpace = updated.market!.cap - updated.market!.committed(actual)
        if let slot {
            let other = left[slot]
            let cost = (ledger.contracts[player.id]?.current ?? 0) - (ledger.contracts[player.id]?.releaseCharges.first ?? 0)
            let saving = (updated.market!.contracts[other.id]?.current ?? 0) - (updated.market!.contracts[other.id]?.releaseCharges.first ?? 0)
            print("Roster swap", player.name, "for", other.name, "cost over existing plan ($000)", cost - saving, "actual cap space ($000)", capSpace)
        }
        let line = ledger.lastSeason[player.id]!
        print("Case", club.name, player.id, player.name, player.position.rawValue, "work", line.specialSnaps ?? 0,
              "stops", line.puntStops ?? 0, "downed", line.puntsDowned ?? 0, "camp", game.preseasonStatistics?[player.id]?.snaps ?? 0,
              "takes job", right.contains(where: { $0.id == player.id }), "current gunners",
              left.map { "\($0.name) [\(accomplishments($0.id))]" }.joined(separator: ", "))
    }
}
print("32 clubs,", experienced, "healthy incumbents with at least two recorded coverage plays,", cuts, "cut,", liveJobs, "could take a current gunner assignment")
