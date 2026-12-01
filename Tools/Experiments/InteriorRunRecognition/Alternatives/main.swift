import Foundation
@testable import PersonnelCore

struct Inputs: Decodable {
    let opponents: [GameClub]
    let defense: GameClub
    let players: [Athlete]
}
struct Work: Encodable {
    var games = 0, snaps = 0, pressures = 0, stops = 0, contacts = 0, allowed = 0
    var sacks = 0.0
}
let args = CommandLine.arguments
let inputs = try JSONDecoder().decode(Inputs.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let slot = inputs.defense.players.firstIndex { $0.id == inputs.defense.depth(at: .dt)[1].id }!
var work: [String: Work] = [:]
for player in inputs.players {
    var defense = inputs.defense
    defense.players[slot] = player
    precondition(Set(defense.players.map(\.id)).count == defense.players.count)
    for opponent in inputs.opponents {
        var total = Work()
        for i in 0..<Int(args[2])! {
            var game = try FootballGame(home: opponent, away: defense, seed: UInt64(982420 + i))
            let result = game.finish()
            total.games += 1
            total.allowed += result.homePoints
            if let line = result.players[player.id] {
                total.snaps += line.positionSnaps(at: .dt)
                total.pressures += line.pressures
                total.stops += line.runContacts?.stops ?? 0
                total.contacts += line.runContacts?.contacts ?? 0
                total.sacks += line.defensiveSacks
            }
        }
        work[player.name + " / " + opponent.name] = total
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(work).write(to: URL(fileURLWithPath: args[3]))
