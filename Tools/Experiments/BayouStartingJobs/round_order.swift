import Foundation
@testable import PersonnelCore

let disk = CareerDisk(directory: URL(fileURLWithPath: CommandLine.arguments[1]))
var game = try disk.load(try disk.ids()[0])
let m = game.market!
let targets = m.freeAgents.sorted { $0.grade == $1.grade ? $0.id < $1.id : $0.grade > $1.grade }
let plan = try game.rivalMarketPlan(in: m, priority: targets, user: game.userClub, limit: 90)
let searches = plan.searches.filter { $0.club == 8 }
struct Row: Encodable {
    let player, position: String
    let globalRank, rankForClubJob: Int?
    let unobservedGrade: Int
    let bayouProjectedGrade: Double
}
let rows = targets.enumerated().compactMap { offset, player -> Row? in
    guard ["Solomon Boyd", "Samuel Quinn", "Walter Brooks", "Louis Jackson", "Noel Davenport"].contains(player.name) else { return nil }
    let list = searches.first { $0.position == player.position }?.candidates ?? []
    return Row(player: player.name, position: player.position.rawValue,
               globalRank: offset + 1, rankForClubJob: list.firstIndex(where: { $0.playerID == player.id }).map { $0 + 1 },
               unobservedGrade: player.grade, bayouProjectedGrade: game.evaluation(of: player, for: 8).projectedGrade)
}
print(String(decoding: try JSONEncoder().encode(rows), as: UTF8.self))
