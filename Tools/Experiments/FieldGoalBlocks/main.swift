import Foundation
import PersonnelCore

struct Results: Encodable {
    var made = 0
    var missed = 0
    var creditedFieldGoalBlocks = 0
}

struct Sample: Encodable {
    var games = 0
    var kicksByDistance: [String: Results] = [:]
    var kickerGameLines = 0
}

// Reproduce all regular-season matchups. Every club uses its opening-day roster.
// Reconcile each kicker's attempts against the official box in each full game.
let seed: UInt64 = 84793
let league = Career(seed: seed)
var sample = Sample()
for fixture in league.schedule {
    var game = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                seed: seed * 1_000 + UInt64(fixture.id))
    let record = game.finish()
    var kicks = [Int: Results]()
    for event in record.events where event.kind == .fieldGoal || event.kind == .missedKick {
        guard let kicker = event.carrierID else { fatalError("Field-goal kicker missing") }
        let distance = 117 - event.spot
        let band = distance < 40 ? "under40" : (distance < 50 ? "40to49" : "50plus")
        if event.kind == .fieldGoal {
            kicks[kicker, default: Results()].made += 1
            sample.kicksByDistance[band, default: Results()].made += 1
        } else {
            kicks[kicker, default: Results()].missed += 1
            sample.kicksByDistance[band, default: Results()].missed += 1
            if event.detail.localizedCaseInsensitiveContains("blocked") {
                sample.kicksByDistance[band, default: Results()].creditedFieldGoalBlocks += 1
            }
        }
    }
    let boxScores = record.players.filter { $0.value.fieldGoalAttempts > 0 }
    precondition(Set(boxScores.keys) == Set(kicks.keys))
    for (player, line) in boxScores {
        let observations = kicks[player]!
        precondition(line.fieldGoals == observations.made)
        precondition(line.fieldGoalAttempts == observations.made + observations.missed)
    }
    sample.games += 1
    sample.kickerGameLines += kicks.count
}
precondition(sample.games == 272)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
print(String(decoding: try encoder.encode(sample), as: UTF8.self))
