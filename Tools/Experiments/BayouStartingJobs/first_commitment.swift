import Foundation
@testable import PersonnelCore

func load(_ path: String) throws -> Career {
    let disk = CareerDisk(directory: URL(fileURLWithPath: path))
    return try disk.load(try disk.ids()[0])
}
let before = try load(CommandLine.arguments[1]), after = try load(CommandLine.arguments[2])
let signing = 1846, buyer = 8
let defender = after.clubs[buyer].players.first { $0.id == signing }!
var club = before.clubs[buyer], ledger = before.market!
precondition(!club.players.contains(where: { $0.id == signing }))
club.players.append(defender)
ledger.contracts[signing] = after.market!.contracts[signing]
let room = (0..<4).map { before.signingRoom(ledger, club: club, signing: .qb, offset: $0) }
print(String(decoding: try JSONEncoder().encode(room), as: UTF8.self))
