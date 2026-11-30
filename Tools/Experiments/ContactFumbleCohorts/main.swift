import Foundation
import PersonnelCore

struct Fixture: Decodable {
    let home, away: GameClub
    let seed: UInt64
}

struct Counts: Codable {
    var plays = 0
    var namedContact = 0
    var fumbles = 0
    var own = 0
    var opponent = 0
    var forcerRecoveries = 0
    var fumblerRecoveries = 0, forwardRecoveryRestricted = 0, chartedPockets = 0
    var travel = [Int: Int](), losses = [Int: Int](), recovererPositions = [String: Int]()
}

let dir = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
var totals = [String: Counts]()
var games = 0
for week in 1...18 {
    let name = CommandLine.arguments[3] + "-\(week).plist"
    let fixtures = try PropertyListDecoder().decode([Fixture].self, from: Data(contentsOf: dir.appendingPathComponent(name)))
    for fixture in fixtures {
        let roster = Dictionary(uniqueKeysWithValues: (fixture.home.players + fixture.away.players).map { ($0.id, $0.position.rawValue) })
        var game = try FootballGame(home: fixture.home, away: fixture.away, seed: fixture.seed)
        let book = game.finish()
        games += 1
        var forces = [Int: Int](), recoveries = [Int: Int](), fumbles = [Int: Int]()
        var retained = [Int: Int](), lost = [Int: Int]()
        for (offset, play) in book.events.enumerated() {
            guard [.run, .fumble, .completion, .scramble, .sack].contains(play.kind) else { continue }
            let group = (play.kind == .fumble ? PlayKind.run : play.kind).rawValue
            totals[group, default: Counts()].plays += 1
            if play.tackle != nil || play.contactFumble != nil { totals[group, default: Counts()].namedContact += 1 }
            if play.kind == .fumble {
                totals[group, default: Counts()].fumbles += 1
                totals[group, default: Counts()].opponent += 1
            }
            guard let loose = play.contactFumble else { continue }
            totals[group, default: Counts()].fumbles += 1
            if loose.carrierID == loose.recoveredBy { totals[group, default: Counts()].fumblerRecoveries += 1 }
            if let pocket = loose.pocket {
                precondition(play.kind == .sack && play.yards == min(0, pocket.deadSpot - play.spot))
                precondition(play.offensiveUnit.contains(loose.carrierID) && play.defensiveUnit.contains(loose.forcedBy))
                precondition((loose.lost ? play.defensiveUnit : play.offensiveUnit).contains(loose.recoveredBy))
                if offset + 1 < book.events.count {
                    let next = book.events[offset + 1]
                    if play.quarter == next.quarter && next.kind != .kickoff {
                        let changed = loose.lost || (play.down == 4 && !play.firstDown)
                        precondition((next.offenseID != play.offenseID) == changed)
                        precondition(next.spot == (changed ? 100 - pocket.deadSpot : pocket.deadSpot))
                    }
                }
                totals[group, default: Counts()].chartedPockets += 1
                totals[group, default: Counts()].travel[pocket.recoverySpot - pocket.fumbleSpot, default: 0] += 1
                totals[group, default: Counts()].losses[-play.yards, default: 0] += 1
                totals[group, default: Counts()].recovererPositions[roster[loose.recoveredBy] ?? "unknown", default: 0] += 1
                if pocket.deadSpot != pocket.recoverySpot {
                    precondition(!loose.lost && loose.carrierID != loose.recoveredBy && pocket.deadSpot == pocket.fumbleSpot)
                    totals[group, default: Counts()].forwardRecoveryRestricted += 1
                }
            }
            fumbles[loose.carrierID, default: 0] += 1
            forces[loose.forcedBy, default: 0] += 1
            if loose.lost {
                totals[group, default: Counts()].opponent += 1
                recoveries[loose.recoveredBy, default: 0] += 1
                lost[loose.carrierID, default: 0] += 1
                if loose.forcedBy == loose.recoveredBy { totals[group, default: Counts()].forcerRecoveries += 1 }
            } else {
                totals[group, default: Counts()].own += 1
                retained[loose.recoveredBy, default: 0] += 1
            }
        }
        for (id, line) in book.players {
            precondition(line.contactFumbles?.fumbles ?? 0 == fumbles[id, default: 0])
            precondition(line.contactFumbles?.forced ?? 0 == forces[id, default: 0])
            precondition(line.contactFumbles?.opponentRecoveries ?? 0 == recoveries[id, default: 0])
            precondition(line.contactFumbles?.lost ?? 0 == lost[id, default: 0])
            precondition(line.contactFumbles?.ownRecoveries ?? 0 == retained[id, default: 0])
        }
    }
}
precondition(games == 272)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(totals).write(to: destination)
print("Reconciled charted fumbles, forces, both recovery teams and their next field positions in \(games) regular-season gamebooks.")
