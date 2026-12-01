import Foundation
@testable import PersonnelCore

struct Week: Decodable {
    let week: Int
    let fixture: Fixture
    let seed: UInt64
    let home, away: GameClub
    let game: GameRecord
    var bayou: GameClub { home.id == 8 ? home : away }
    var opponent: GameClub { home.id == 8 ? away : home }

    func reproduce() throws {
        var sim = try FootballGame(home: home, away: away, seed: seed)
        let replay = sim.finish()
        precondition(replay.events == game.events && replay.players == game.players)
        precondition(replay.homePoints == game.homePoints && replay.awayPoints == game.awayPoints)
    }
}

func weeks(_ path: String) throws -> [Int: Week] {
    let directory = URL(fileURLWithPath: path)
    let files = try FileManager.default.contentsOfDirectory(at: directory, includingPropertiesForKeys: nil)
    var result: [Int: Week] = [:]
    for file in files where file.pathExtension == "json" {
        let week = try JSONDecoder().decode(Week.self, from: Data(contentsOf: file))
        try week.reproduce()
        result[week.week] = week
    }
    precondition(result.count == 17)
    return result
}

func substituting(_ positions: [Position], in original: GameClub, from alternate: GameClub) -> GameClub {
    var result = original
    for position in positions {
        let slots = original.players.indices.filter { original.players[$0].position == position }
        var replacements = Array(alternate.depth(at: position).prefix(slots.count))
        // If a comparison team carries fewer reserves at one job, retain the original deepest emergency cover.
        let used = Set(replacements.map(\.id))
        let deep = original.depth(at: position).reversed().filter { !used.contains($0.id) }
        replacements += deep.prefix(slots.count - replacements.count).reversed()
        precondition(replacements.count == slots.count)
        for (slot, player) in zip(slots, replacements) { result.players[slot] = player }
    }
    precondition(Set(result.players.map(\.id)).count == result.players.count)
    return result
}

struct Totals: Encodable {
    var points = 0, allowed = 0, attempts = 0, passYards = 0, passTD = 0, picks = 0, sacks = 0
    var rushYards = 0, opponentPassYards = 0, opponentPassTD = 0, opponentPicks = 0
    var linePassBlocks = 0, linePressures = 0
    mutating func add(_ game: GameRecord, club: GameClub, opponent: GameClub) {
        points += game.homeID == club.id ? game.homePoints : game.awayPoints
        allowed += game.homeID == club.id ? game.awayPoints : game.homePoints
        for p in club.players {
            guard let line = game.players[p.id] else { continue }
            attempts += line.attempts
            passYards += line.passYards
            passTD += line.passTD
            picks += line.interceptions
            sacks += line.sacksTaken
            rushYards += line.rushYards
            if [.ot, .og, .c].contains(p.position), let film = line.film {
                linePassBlocks += film.passBlocks
                linePressures += film.pressuresAllowed
            }
        }
        for p in opponent.players {
            guard let line = game.players[p.id] else { continue }
            opponentPassYards += line.passYards
            opponentPassTD += line.passTD
            opponentPicks += line.interceptions
        }
    }
}

struct Result: Encodable {
    let week, opponent, samples: Int
    let football: [String: Totals]
    let overlaps: [Int]
}

let args = CommandLine.arguments
let control = try weeks(args[1]), alternative = try weeks(args[2])
let reps = Int(args[3])!
var ledger = [Result]()
for week in control.keys.sorted() {
    guard let actual = control[week], let trial = alternative[week] else { continue }
    let base = actual.bayou, other = actual.opponent, room = trial.bayou
    var options = [
        "original": base,
        "passer": substituting([.qb], in: base, from: room),
        "protectionAndCorners": substituting([.ot, .og, .cb], in: base, from: room),
        "fourRooms": substituting([.qb, .ot, .og, .cb], in: base, from: room)
    ]
    if !args.dropFirst(5).contains("--rooms-only") { options["fullWeeklyTeam"] = room }
    let opposingIDs = Set(other.players.map(\.id))
    let overlaps = Set(options.values.flatMap { $0.players.map(\.id) }).intersection(opposingIDs)
    guard overlaps.isEmpty else {
        ledger.append(Result(week: week, opponent: other.id, samples: 0, football: [:], overlaps: overlaps.sorted()))
        continue
    }
    var totals: [String: Totals] = [:]
    for (name, team) in options {
        var sum = Totals()
        for i in 0..<reps {
            let seed = UInt64(33_881_000 + week * 1_000 + i)
            let bayouIsHome = actual.home.id == base.id
            var sim = try FootballGame(home: bayouIsHome ? team : other, away: bayouIsHome ? other : team, seed: seed)
            sum.add(sim.finish(), club: team, opponent: other)
        }
        totals[name] = sum
    }
    ledger.append(Result(week: week, opponent: other.id, samples: reps, football: totals, overlaps: []))
}
try JSONEncoder().encode(ledger).write(to: URL(fileURLWithPath: args[4]))
