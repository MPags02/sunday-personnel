import Foundation
@testable import PersonnelCore

struct Line: Codable {
    var targets = 0
    var catches = 0
    var intercepted = 0
    var brokenUp = 0
    var drops = 0
    var incompleteWithoutContact = 0
    var openAtRelease = 0
    var openAtReleaseBreakups = 0
    var openAtReleaseUncreditedMisses = 0

    mutating func record(_ pass: PassEvidence) {
        targets += 1
        if pass.targetOpen == true { openAtRelease += 1 }
        switch pass.result {
        case .caught: catches += 1
        case .intercepted: intercepted += 1
        case .incomplete:
            if pass.breakupByID != nil {
                brokenUp += 1
                if pass.targetOpen == true { openAtReleaseBreakups += 1 }
            }
            else if pass.drop == true { drops += 1 }
            else {
                incompleteWithoutContact += 1
                if pass.targetOpen == true { openAtReleaseUncreditedMisses += 1 }
            }
        default: preconditionFailure("Unexpected targeted pass")
        }
    }
}

let cohort = CommandLine.arguments.dropFirst().first.flatMap { UInt64($0) } ?? 51272
let career = Career(seed: cohort)
var stats: [String: [String: Line]] = [:]
var games = 0
for fixture in career.schedule where fixture.week <= 18 {
    var game = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                seed: 714073 + UInt64(fixture.id) * 53)
    while !game.record.final { _ = game.advance() }
    games += 1
    for event in game.record.events {
        guard let pass = event.pass, let air = pass.targetAirYards, air >= 6, air < 100 - event.spot,
              let target = event.targetID, let marker = event.targetDefender,
              let athlete = career.clubs[event.offenseID].players.first(where: { $0.id == target }),
              [.wr, .te].contains(athlete.position), pass.screen == nil, pass.bracket == nil,
              [.caught, .incomplete, .intercepted].contains(pass.result) else { continue }
        let band = air <= 12 ? "6-12" : air <= 19 ? "13-19" : "20+"
        let arrival: String
        if let closest = pass.catchPointDefenderID { arrival = closest == marker ? "assigned" : "helper" }
        else { arrival = "none recorded" }
        stats[band, default: [:]][arrival, default: Line()].record(pass)
    }
}
precondition(games == 272)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
print(String(decoding: try encoder.encode(stats), as: UTF8.self))
