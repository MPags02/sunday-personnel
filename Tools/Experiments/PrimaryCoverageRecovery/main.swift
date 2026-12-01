import Foundation
@testable import PersonnelCore

struct Targets: Codable {
    var total = 0, caught = 0, intercepted = 0, drops = 0, broken = 0
    var failedInterception = 0, directTouch = 0

    mutating func count(_ pass: PassEvidence) {
        total += 1
        switch pass.result {
        case .caught: caught += 1
        case .intercepted: intercepted += 1
        case .incomplete:
            if pass.drop == true { drops += 1 }
            if let id = pass.breakupByID {
                broken += 1
                if pass.interceptionAttemptID == id { failedInterception += 1 }
                else { directTouch += 1 }
            }
        default: preconditionFailure("Only aimed passes belong here")
        }
    }
}

struct Example: Codable {
    let fixture, week, snap, air: Int
    let qb, receiver, marker, result: String
}
struct Season: Codable {
    let seed: UInt64
    var games = 0
    var inField: [String: Targets] = [:]
    var openAtRead: [String: [String: Targets]] = [:]
    var examples: [String: Example] = [:]
}
let seed = UInt64(CommandLine.arguments[1])!
let career = Career(seed: seed)
let roster = Dictionary(uniqueKeysWithValues: career.clubs.flatMap { $0.players.map { ($0.id, $0) } })
var season = Season(seed: seed)
for fixture in career.schedule where fixture.week <= 18 {
    var game = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                seed: 714073 + UInt64(fixture.id) * 53)
    while !game.record.final { _ = game.advance() }
    season.games += 1
    for play in game.record.events {
        guard let pass = play.pass, let air = pass.targetAirYards, air < 100 - play.spot,
              let target = play.targetID, let qb = play.passerID,
              [.caught, .intercepted, .incomplete].contains(pass.result) else { continue }
        let band = air < 0 ? "behind line" : air < 6 ? "0–5" : air < 13 ? "6–12" : air < 20 ? "13–19" : "20+"
        season.inField[band, default: Targets()].count(pass)
        guard air >= 6, pass.screen == nil, pass.bracket == nil, pass.targetOpen == true,
              let assigned = play.targetDefender, let position = roster[target]?.position,
              position == .wr || position == .te else { continue }
        let closest = pass.catchPointDefenderID
        let party = closest == assigned ? "marker" : closest == nil ? "no arrival" : "support"
        season.openAtRead[band, default: [:]][party, default: Targets()].count(pass)
        guard air >= 20, closest == assigned else { continue }
        let description: String
        if pass.breakupByID == assigned {
            precondition(pass.result == .incomplete && pass.drop != true)
            description = pass.interceptionAttemptID == assigned ? "interception not secured" : "marker played the ball"
        } else if pass.result == .caught { description = "receiver caught it" }
        else if pass.result == .incomplete && pass.drop != true { description = "no ball contact" }
        else { continue }
        if season.examples[description] == nil {
            season.examples[description] = Example(fixture: fixture.id, week: fixture.week, snap: play.id, air: air,
                qb: roster[qb]!.name, receiver: roster[target]!.name, marker: roster[assigned]!.name, result: description)
        }
    }
}
precondition(season.games == 272)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
print(String(decoding: try encoder.encode(season), as: UTF8.self))
