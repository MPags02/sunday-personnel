import Foundation

struct FiledCatchAudit: Decodable {
    struct Finding: Decodable {
        struct Trace: Decodable { let marker: Int }
        let career, seed: UInt64
        let fixture, home, away, snap, receiver, depth: Int
        let trace: Trace
    }

    let missedCredits: [Finding]
}

struct GameSummary: Encodable {
    let career: UInt64
    let fixture, homePoints, awayPoints, snaps: Int
    let gameTape: String
    let incompletions, creditedIncompletions, breakups, receiverDrops: Int
}

let mode = CommandLine.arguments[1]
precondition(mode == "baseline" || mode == "candidate")
let source = URL(fileURLWithPath: CommandLine.arguments[2])
let filed = try JSONDecoder().decode(FiledCatchAudit.self, from: Data(contentsOf: source))
let careers = CommandLine.arguments.dropFirst(3).map { UInt64($0)! }
let expected = Dictionary(grouping: filed.missedCredits.filter { careers.contains($0.career) }, by: \.seed)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
encoder.nonConformingFloatEncodingStrategy = .convertToString(positiveInfinity: "Infinity", negativeInfinity: "-Infinity", nan: "NaN")
var checked = 0

for career in careers {
    let league = Career(seed: career)
    for fixture in league.schedule {
        let seed = career &* 1_000 &+ UInt64(fixture.id)
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away],
                                     seed: seed, roof: StadiumRoof.of(club: fixture.home))
        let game = match.finish()
        let findings = Dictionary(uniqueKeysWithValues: expected[seed, default: []].map { ($0.snap, $0) })
        var digest: UInt64 = 14_695_981_039_346_656_037
        var incompletions = 0
        var credits = 0
        var drops = 0
        var breakups: [Int: Int] = [:]
        for play in game.events {
            if play.kind == .interception, let tip = play.pass?.lineDeflection, tip.batterID != play.defenderID {
                breakups[tip.batterID, default: 0] += 1
            }
            if play.kind == .incompletion {
                if play.passerID != nil { incompletions += 1 }
                if play.pass?.drop == true { drops += 1 }
                if let defender = play.pass?.breakupByID {
                    breakups[defender, default: 0] += 1
                    credits += 1
                }
            }

            var comparable = play
            if let finding = findings[play.id] {
                let marker = finding.trace.marker
                let context = "\(mode), seed \(seed), snap \(play.id)"
                guard let pass = play.pass else { fatalError("Missing pass for \(context)") }
                precondition(finding.career == career && finding.fixture == fixture.id && finding.home == fixture.home &&
                             finding.away == fixture.away && play.targetID == finding.receiver && play.targetDefender == marker &&
                             play.kind == .incompletion && pass.result == .incomplete && pass.catchable == true &&
                             pass.targetAirYards == finding.depth && play.defensiveUnit.contains(marker), "Wrong snap for \(context)")
                let before = game.through(play.id).players
                let after = game.through(play.id + 1).players
                let newBreakups = (after[marker]?.passBreakups ?? 0) - (before[marker]?.passBreakups ?? 0)
                let newDrops = (after[finding.receiver]?.film?.drops ?? 0) - (before[finding.receiver]?.film?.drops ?? 0)
                let defense = play.offenseID == game.homeID ? game.awayID : game.homeID
                let credit = BoxStat.passesDefended.contribution(play, for: defense)
                if mode == "candidate" {
                    let film = play.film(name: String.init)
                    precondition(pass.drop != true && pass.breakupByID == marker && pass.catchPointDefenderID == marker &&
                                 pass.breakupContact == .receiver && newBreakups == 1 && newDrops == 0 && credit == 1 &&
                                 film.credits.contains { $0.label == "Breakup" && $0.value == String(marker) } &&
                                 play.detail.contains(" broke up the pass to "), "Incorrect credit or film for \(context)")
                } else {
                    precondition(pass.drop == true && pass.breakupByID == nil && pass.breakupContact == nil &&
                                 pass.catchPointDefenderID == nil && newBreakups == 0 && newDrops == 1 && credit == nil,
                                 "Incorrect baseline drop for \(context)")
                }
                comparable.pass?.drop = nil
                comparable.pass?.breakupByID = nil
                comparable.pass?.breakupContact = nil
                comparable.pass?.catchPointDefenderID = nil
                comparable.detail = ""
                checked += 1
            }
            for byte in try encoder.encode(comparable) { digest = (digest ^ UInt64(byte)) &* 1_099_511_628_211 }
            digest = (digest ^ 10) &* 1_099_511_628_211
        }
        let players = game.players
        let officialIncompletions = players.values.reduce(0) { $0 + $1.attempts - $1.completions - $1.interceptions }
        precondition(players.compactMapValues(\.passBreakups) == breakups && incompletions == officialIncompletions &&
                     players.values.reduce(0, { $0 + ($1.film?.drops ?? 0) }) == drops, "Stat reconciliation failed for \(seed)")
        let row = GameSummary(career: career, fixture: fixture.id, homePoints: game.homePoints,
                              awayPoints: game.awayPoints, snaps: game.events.count, gameTape: String(digest, radix: 16),
                              incompletions: incompletions, creditedIncompletions: credits,
                              breakups: breakups.values.reduce(0, +), receiverDrops: drops)
        print(String(decoding: try encoder.encode(row), as: UTF8.self))
    }
}
precondition(checked == expected.values.reduce(0, { $0 + $1.count }), "A filed catch decision is absent from the tape")
