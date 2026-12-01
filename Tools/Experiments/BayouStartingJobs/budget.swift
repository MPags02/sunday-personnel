import Foundation
@testable import PersonnelCore

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
let career = try disk.load(try disk.ids()[0])
let club = career.clubs[8]
let market = career.market!
struct Budget: Encodable {
    let club: String
    let cap: Int
    let committed, quarterbackRoom: [Int]
}
let budget = Budget(club: club.name, cap: market.cap,
                    committed: (0..<4).map { market.committed(club, year: $0) },
                    quarterbackRoom: (0..<4).map { career.signingRoom(market, club: club, signing: .qb, offset: $0) })
print(String(decoding: try JSONEncoder().encode(budget), as: UTF8.self))
