import Foundation
import PersonnelCore

struct Fixture: Decodable { let home, away: GameClub; let seed: UInt64 }
struct Totals: Encodable {
    var fumbles = 0, creditedForce = 0, stopsByForcer = 0, assistsByForcer = 0, unforcedWithTackle = 0
}
let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let cohort = CommandLine.arguments[3]
var totals = [String: Totals]()
var examples = [String]()
for week in 1...18 {
    let data = try Data(contentsOf: folder.appendingPathComponent("\(cohort)-\(week).plist"))
    for fixture in try PropertyListDecoder().decode([Fixture].self, from: data) {
        var simulator = try FootballGame(home: fixture.home, away: fixture.away, seed: fixture.seed)
        let game = simulator.finish()
        let roster = Dictionary(uniqueKeysWithValues: (fixture.home.players + fixture.away.players).map { ($0.id, $0.name) })
        for play in game.events {
            guard let loose = play.contactFumble else { continue }
            let k = play.kind.rawValue
            totals[k, default: Totals()].fumbles += 1
            // The original experimental schema requires this ID. Later sources
            // also support a loose ball with no credited forcing defender.
            let forcingID: Int? = loose.forcedBy
            if let id = forcingID {
                totals[k, default: Totals()].creditedForce += 1
                if play.tackle?.playerID == id { totals[k, default: Totals()].stopsByForcer += 1 }
                else if play.tackle?.assistID == id { totals[k, default: Totals()].assistsByForcer += 1 }
                else if examples.count < 3 {
                    examples.append("\(k) Q\(play.quarter) \(play.seconds)s, \(roster[id] ?? "?") forced \(roster[loose.carrierID] ?? "?") to fumble; recovered by \(roster[loose.recoveredBy] ?? "?")")
                }
            } else if play.tackle != nil { totals[k, default: Totals()].unforcedWithTackle += 1 }
        }
    }
}
let encoder = JSONEncoder(); encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(totals).write(to: output)
print(cohort, examples.joined(separator: " | "))
