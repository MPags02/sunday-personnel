import Foundation
import PersonnelCore

struct Fixture: Decodable {
    let home, away: GameClub
    let seed: UInt64
    let week, fixture: Int
    struct Expected: Decodable {
        let homePoints, awayPoints, plays: Int
        let individualOffense: [Int: [Int]]
    }
    let expected: Expected
}

struct Counts: Encodable {
    var games = 0, attempts = 0, completions = 0, yards = 0, sacks = 0
    var pressured = 0, deepLooks = 0, deepAttempts = 0
    var clockedPlays = 0, pressureBeforeFirstWindow = 0, keptBlocker = 0
    var pressureTime = 0.0, routeTime = 0.0
    mutating func add(_ game: GameRecord, quarterback: Int) {
        games += 1
        if let line = game.players[quarterback] {
            attempts += line.attempts
            completions += line.completions
            yards += line.passYards
            sacks += line.sacksTaken
            pressured += line.film?.pressuredDropbacks ?? 0
            deepLooks += line.film?.deepLooks ?? 0
            deepAttempts += line.film?.deepAttempts ?? 0
        }
        for play in game.events where play.offenseID == 8 && play.passerID == quarterback {
            guard let pass = play.pass else { continue }
            clockedPlays += 1
            pressureTime += pass.pressureTime
            routeTime += pass.routeTime
            if pass.pressureTime <= pass.routeTime { pressureBeforeFirstWindow += 1 }
            if play.extraBlocker == true { keptBlocker += 1 }
        }
    }
}

guard CommandLine.arguments.count == 3, let repeats = Int(CommandLine.arguments[2]), repeats > 0 else {
    throw NSError(domain: "Supply fixtures.ndjson and a positive number of draws per fixture", code: 1)
}
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let quarterback = 3_027_210
let decoder = JSONDecoder()
let fixtures = try String(contentsOf: input, encoding: .utf8).split(whereSeparator: \.isNewline).map {
    try decoder.decode(Fixture.self, from: Data($0.utf8))
}
guard fixtures.count == 17, Set(fixtures.map(\.week)).count == 17 else { throw NSError(domain: "Expected seventeen played opponents", code: 1) }
let modes = ["actual", "earlyOutlet", "patientSecondRead", "keepHelp", "quickScheme", "startingLineTechnique"]
var result: [String: [String: Counts]] = [:]
for sample in fixtures {
    for mode in modes {
        var home = sample.home, away = sample.away
        var team = home.id == 8 ? home : away
        guard let passer = team.players.firstIndex(where: { $0.id == quarterback }) else { throw NSError(domain: "Quarterback missing from weekly roster", code: 2) }
        switch mode {
        case "earlyOutlet": team.players[passer].style.patience = 0.2
        case "patientSecondRead": team.players[passer].style.patience = 0.8
        case "keepHelp": team.plan.extraProtection = 0.8
        case "quickScheme": team.plan.offense = .quick
        case "startingLineTechnique":
            for position in [Position.ot, .og, .c] {
                let starters = team.players.indices.filter { team.players[$0].position == position && team.players[$0].weeksOut == 0 }.prefix(position == .c ? 1 : 2)
                for i in starters { team.players[i].skills.technique = min(99, team.players[i].skills.technique + 8) }
            }
        default: break
        }
        if team.id == home.id { home = team } else { away = team }
        for repetition in 0..<repeats {
            let seed = sample.seed &+ UInt64(repetition) &* 0x9e3779b97f4a7c15
            var match = try FootballGame(home: home, away: away, seed: seed)
            let game = match.finish()
            if mode == "actual" && repetition == 0 {
                let offense = game.players.mapValues { line in
                    [line.attempts, line.completions, line.passYards, line.sacksTaken, line.rushes,
                     line.rushYards, line.targets, line.catches, line.receivingYards]
                }
                guard offense == sample.expected.individualOffense, game.homePoints == sample.expected.homePoints,
                      game.awayPoints == sample.expected.awayPoints, game.events.count == sample.expected.plays else {
                    throw NSError(domain: "Normal weekly game changed in fixture " + String(sample.fixture), code: 3)
                }
            }
            let panel = repetition == 0 ? "originalDraw" : "additionalMatchedDraws"
            result[mode, default: [:]][panel, default: Counts()].add(game, quarterback: quarterback)
        }
    }
}
guard result["actual"]?["originalDraw"]?.attempts == 435, result["actual"]?["originalDraw"]?.sacks == 101 else {
    throw NSError(domain: "Career QB season did not match", code: 4)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(result))
