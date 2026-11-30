// A full calendar of ordinary games with saved lineups and coaches. Compile independently against control and candidate.
// Usage: observer <fixture-directory> [game-limit]. Each *-match-*.json contains seed, week, fixture, home and away.
import Foundation
@testable import PersonnelCore

struct Fixture: Decodable { let seed: UInt64, week: Int, fixture: Int, home, away: GameClub }
struct Audit: Codable {
    var games = 0, points = 0, dropbacks = 0, sacks = 0, pressures = 0, insideFirst = 0, insideSacks = 0
    var rushAttempts = 0, rushYards = 0, passingYards = 0, attempts = 0, completions = 0
    var namedCenterSets = 0, namedGuardSets = 0, centerSacks = 0, guardSacks = 0
    var firstTimes = 0.0, summedRelease = 0.0, releases = 0
}
let folder = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let inputs = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil)
    .filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
let count = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? 272 : 272
var stats = Audit()
for url in inputs.prefix(count) {
    let f = try JSONDecoder().decode(Fixture.self, from: Data(contentsOf: url))
    let names = Dictionary(uniqueKeysWithValues: (f.home.players + f.away.players).map { ($0.id, $0) })
    var game = try FootballGame(home: f.home, away: f.away, seed: f.seed)
    let record = game.finish()
    stats.games += 1
    for play in record.events where play.quarter <= 4 {
        stats.points += play.points(for: f.home.id) + play.points(for: f.away.id)
        if play.kind == .run || play.kind == .scramble { stats.rushAttempts += 1; stats.rushYards += play.yards }
        guard let pass = play.pass, play.spike != true else { continue }
        stats.dropbacks += 1
        if pass.pressured {
            stats.pressures += 1
            stats.firstTimes += pass.pressureTime
            if pass.rushLane == .interior { stats.insideFirst += 1 }
        }
        if play.kind == .sack {
            stats.sacks += 1
            if pass.rushLane == .interior { stats.insideSacks += 1 }
        }
        if [.completion,.incompletion,.interception].contains(play.kind) {
            stats.attempts += 1
            stats.summedRelease += pass.actionTime
            stats.releases += 1
        }
        if play.kind == .completion { stats.completions += 1; stats.passingYards += play.yards }
    }
    for (id,line) in record.players {
        guard let work = line.film?.sackProtection else { continue }
        switch names[id]?.position {
        case .c: stats.namedCenterSets += work.sets; stats.centerSacks += work.sacksAllowed
        case .og: stats.namedGuardSets += work.sets; stats.guardSacks += work.sacksAllowed
        default: break
        }
    }
}
print(String(decoding: try JSONEncoder().encode(stats), as: UTF8.self))
