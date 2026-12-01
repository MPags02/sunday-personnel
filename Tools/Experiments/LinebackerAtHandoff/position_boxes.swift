import Foundation
import PersonnelCore

// Use the official box totals here, including quarterback kneels and scrambles.
struct PositionTotals: Codable {
    var rushes = 0, yards = 0, touchdowns = 0
}

var totals = [String: PositionTotals]()
for argument in CommandLine.arguments.dropFirst() {
    let seed = UInt64(argument)!
    var league = Career(seed: seed)
    try league.acceptJob(league.openings[0])
    for fixture in league.schedule where fixture.week <= 18 {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let positions = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0.position.rawValue) })
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        for (id, line) in game.finish().players where line.rushes > 0 {
            guard let position = positions[id] else { preconditionFailure("Carrier missing from this game") }
            totals[position, default: PositionTotals()].rushes += line.rushes
            totals[position, default: PositionTotals()].yards += line.rushYards
            totals[position, default: PositionTotals()].touchdowns += line.rushTD
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
print(String(decoding: try encoder.encode(totals), as: UTF8.self))
