import Foundation
import PersonnelCore

struct Fixture: Decodable {
    let home, away: GameClub
    let seed: UInt64
    let week: Int
}
struct Tally: Encodable {
    var dropbacks = 0, pressures = 0, sacks = 0, loss = 0, scrambles = 0
    var chartedAttempts = 0, spikes = 0, completions = 0, interceptions = 0, deepAttempts = 0, passingYards = 0
    var touchdowns = 0, quickPressures = 0, quickSacks = 0, aheadOfWindow = 0, sacksAheadOfWindow = 0
    var firstReadOpen = 0, openAtContactSacks = 0, secondReadSacks = 0, stepped = 0
    var sackLosses: [Int: Int] = [:], stepOutcomes: [String: Int] = [:]
    mutating func add(_ event: PlayEvent, _ pass: PassEvidence) throws {
        dropbacks += 1
        if pass.separated { firstReadOpen += 1 }
        if pass.pressured {
            pressures += 1
            if pass.pressureTime <= 2.5 { quickPressures += 1 }
            if pass.pressureTime < pass.routeTime { aheadOfWindow += 1 }
        }
        switch pass.result {
        case .sacked:
            sacks += 1
            loss -= event.yards
            sackLosses[-event.yards, default: 0] += 1
            if pass.pressureTime <= 2.5 { quickSacks += 1 }
            if pass.pressureTime < pass.routeTime { sacksAheadOfWindow += 1 }
            if pass.separated && pass.routeTime <= pass.actionTime { openAtContactSacks += 1 }
            if pass.secondRead != nil { secondReadSacks += 1 }
        case .scrambled:
            scrambles += 1
        default:
            chartedAttempts += 1
            if pass.result == .caught {
                completions += 1
                passingYards += event.yards
                if event.points >= 6 { touchdowns += 1 }
            }
            if pass.result == .intercepted { interceptions += 1 }
            if (pass.targetAirYards ?? 0) >= 20 { deepAttempts += 1 }
        }
        // Original and trial builds read the same protocol. Older versions omit the optional observation.
        if pass.pressured && pass.rushLane == .edge {
            let fields = try JSONSerialization.jsonObject(with: JSONEncoder().encode(pass)) as? [String: Any]
            if fields?["pocketClimbYards"] != nil {
                stepped += 1
                stepOutcomes[pass.result.rawValue, default: 0] += 1
            }
        }
    }
}
guard CommandLine.arguments.count == 3, let times = Int(CommandLine.arguments[2]), times > 0 else {
    throw NSError(domain: "Supply the public Bayou fixture file and number of draws per opponent.", code: 1)
}
let inputs = try String(contentsOfFile: CommandLine.arguments[1], encoding: .utf8).split(whereSeparator: { $0.isNewline }).map {
    try JSONDecoder().decode(Fixture.self, from: Data($0.utf8))
}
guard inputs.count == 17 else { throw NSError(domain: "Expected 17 actual regular-season opponents.", code: 2) }
var report: [String: Tally] = [:]
for input in inputs {
    for mode in ["actual", "earlyOutlet", "quickScheme", "betterLine", "MyersWR1"] {
        var home = input.home, away = input.away
        var team = home.id == 8 ? home : away
        let qb = team.players.firstIndex { $0.id == 3_027_210 }!
        switch mode {
        case "earlyOutlet": team.players[qb].style.patience = 0.2
        case "quickScheme": team.plan.offense = .quick
        case "MyersWR1": team.move(2_809, to: 0)
        case "betterLine":
            for pos in [Position.c, .og, .ot] {
                let starters = team.players.indices.filter { team.players[$0].position == pos && team.players[$0].weeksOut == 0 }.prefix(pos == .c ? 1 : 2)
                for i in starters { team.players[i].skills.technique = min(99, team.players[i].skills.technique + 8) }
            }
        default: break
        }
        if team.id == home.id { home = team } else { away = team }
        for rep in 0..<times {
            var match = try FootballGame(home: home, away: away, seed: input.seed &+ UInt64(rep) &* 0x9e3779b97f4a7c15)
            let book = match.finish()
            for event in book.events {
                guard event.pass != nil || event.spike == true else { continue }
                let side = event.offenseID != 8 ? "opponents" : event.passerID == 3_027_210 ? "Bishop" : "Bayou backups"
                let draw = rep == 0 ? "original" : "additional"
                let key = "\(mode) / \(side) / \(draw)"
                if let pass = event.pass { try report[key, default: Tally()].add(event, pass) }
                else { report[key, default: Tally()].spikes += 1 }
            }
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(report))
