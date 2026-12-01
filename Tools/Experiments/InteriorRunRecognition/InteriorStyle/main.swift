import Foundation
@testable import PersonnelCore

struct Matchup: Decodable {
    let offense, defense: GameClub
}
struct Comparison: Encodable {
    var games = 0, changedGameFilm = 0, missing = 0
}

let args = CommandLine.arguments
let matchup = try JSONDecoder().decode(Matchup.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
var results: [String: Comparison] = [:]
for position in [Position.dt, .edge] {
    let depth = position == .dt ? 1 : 0
    let player = matchup.defense.depth(at: position)[depth]
    let slot = matchup.defense.players.firstIndex { $0.id == player.id }!
    var low = matchup.defense, high = matchup.defense, comparison = Comparison()
    low.players[slot].style = Tendencies(vertical: 0.05, risk: 0.05, patience: 0.05)
    high.players[slot].style = Tendencies(vertical: 0.95, risk: 0.95, patience: 0.95)
    for i in 0..<96 {
        let seed = UInt64(98242 + i)
        var a = try FootballGame(home: matchup.offense, away: low, seed: seed)
        var b = try FootballGame(home: matchup.offense, away: high, seed: seed)
        let lowGame = a.finish(), highGame = b.finish()
        comparison.games += 1
        if lowGame.events != highGame.events { comparison.changedGameFilm += 1 }
        if lowGame.players[player.id] == nil || highGame.players[player.id] == nil { comparison.missing += 1 }
    }
    results[player.name] = comparison
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(results).write(to: URL(fileURLWithPath: args[2]))
