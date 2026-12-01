// Compile against both cores and compare the JSON for the same untouched camp save.
// ARGUMENTS: DIRECTORY UUID. Optional last argument can protect that player's spot for the current GM.
import Foundation
@testable import PersonnelCore

struct Seat: Codable {
    let name, position: String
    let depth, annual, dueOnRelease: Int
    let returns: String?
    let merit: Double?
}

struct Cutdown: Codable {
    let team: String
    let capRoom: Int
    let players: [Int: Seat]
}

let args = CommandLine.arguments
var original = try CareerDisk(directory: URL(fileURLWithPath: args[1], isDirectory: true))
    .load(UUID(uuidString: args[2])!)
if args.count > 3 {
    try original.setCampProtection(Int(args[3])!, keep: true)
}
let old = original.market!
var result = [Int: Cutdown]()
for club in original.clubs {
    var camp = original
    try camp.completeCampRoster(for: club.id)
    let team = camp.clubs[club.id], ledger = camp.market!
    precondition(team.players.count == 53 && ledger.committed(team) <= ledger.cap)
    var seats = [Int: Seat]()
    for p in team.players {
        var film = old.lastSeason[p.id] ?? PlayerLine()
        if let exhibition = original.preseasonStatistics?[p.id] { film.add(exhibition) }
        let role: Double?
        #if RETURN_MARKET
        role = original.campReturnMerit(p, for: club, ledger: old)
        #else
        role = nil
        #endif
        let rank = team.depth(at: p.position).firstIndex { $0.id == p.id }!
        let signed = ledger.contracts[p.id]
        seats[p.id] = Seat(name: p.name, position: p.position.rawValue, depth: rank + 1,
                           annual: signed?.originalAnnual ?? 0, dueOnRelease: signed?.releaseCharges.first ?? 0,
                           returns: film.specialTeamsReturnSummary, merit: role)
    }
    result[club.id] = Cutdown(team: team.name, capRoom: ledger.cap - ledger.committed(team), players: seats)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(result))
