import Foundation
import PersonnelCore

struct Sample: Codable {
    var plays = 0, losses = 0, namedLosses = 0
    var byPosition = [String: Int]()

    mutating func record(_ play: PlayEvent, players: [Int: Athlete]) {
        plays += 1
        guard play.yards < 0 else { return }
        losses += 1
        guard let tackle = play.tackle, let player = players[tackle.playerID] else { return }
        namedLosses += 1
        byPosition[player.position.rawValue, default: 0] += 1
    }
}

struct Season: Codable {
    let seed: UInt64
    var games = 0, points = 0
    var samples = [String: Sample]()
}

let seed = UInt64(CommandLine.arguments[1])!
var league = Career(seed: seed)
try league.acceptJob(league.openings[0])
var report = Season(seed: seed)
for fixture in league.schedule where fixture.week <= 18 {
    let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
    let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
    var sim = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
    let book = sim.finish()
    report.games += 1
    report.points += book.homePoints + book.awayPoints
    for p in book.events {
        guard [.run, .scramble, .completion].contains(p.kind) else { continue }
        report.samples[p.kind.rawValue, default: Sample()].record(p, players: people)
        if p.kind == .completion {
            let designed = p.pass?.screen != nil
            report.samples[designed ? "screen catch" : "other catch", default: Sample()].record(p, players: people)
            if let depth = p.pass?.targetAirYards, depth < 0 {
                report.samples["catch behind line", default: Sample()].record(p, players: people)
            }
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(report), as: UTF8.self))
