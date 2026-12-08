import Foundation

func outcomeDigest(_ record: GameRecord) -> UInt64 {
    var digest: UInt64 = 14_695_981_039_346_656_037
    for play in record.events {
        let field = [play.id, play.quarter, play.seconds, play.offenseID, play.down, play.toGo, play.spot,
                     play.yards, play.points, play.scoringTeam ?? -1, play.returnYards ?? -1,
                     play.injuredID ?? -1, play.recoveryWeeks ?? -1, play.scoringSeconds ?? -1,
                     play.timeoutTeam ?? -1, play.timeoutClock ?? -1, play.firstDown ? 1 : 0]
        let players = [play.passerID, play.targetID, play.carrierID, play.defenderID, play.returnerID]
            .map { String($0 ?? -1) }.joined(separator: ",")
        let outcome = field.map(String.init).joined(separator: ",")
        let pass = play.pass?.result.rawValue ?? ""
        let air = play.pass?.targetAirYards ?? -999
        let line = "\(outcome)|\(players)|\(play.kind.rawValue)|\(pass)|\(air)|\(play.detail)\n"
        for byte in line.utf8 { digest = (digest ^ UInt64(byte)) &* 1_099_511_628_211 }
    }
    return digest
}

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
var tape = [String]()
var credits = [String]()
var droppedCatches = [String]()
var invalidCredits = [String]()
var incompletions = 0, throwaways = 0, drops = 0, interceptions = 0
var tippedInterceptions = 0
var domeGames = 0
var positions = [Position: Int]()
var depthBands = [String: Int]()
print("Counting incomplete passes and tipped interceptions from the gamebook.")
let seeds = CommandLine.arguments.count > 2
    ? CommandLine.arguments.dropFirst(2).compactMap(UInt64.init)
    : [39_067, 64_513]
precondition(!seeds.isEmpty)
for careerSeed in seeds {
    let league = Career(seed: careerSeed)
    let roster = Dictionary(uniqueKeysWithValues: league.clubs.flatMap(\.players).map { ($0.id, $0.position) })
    for fixture in league.schedule {
        let seed = careerSeed &* 1_000 &+ UInt64(fixture.id)
        let roof = StadiumRoof.of(club: fixture.home)
        if roof == .dome { domeGames += 1 }
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: seed, roof: roof)
        let record = match.finish()
        let fixtureKey = "\(careerSeed)\t\(fixture.id)\t\(fixture.home)\t\(fixture.away)\t\(seed)"
        let digest = outcomeDigest(record)
        tape.append("\(fixtureKey)\t\(record.events.count)\t\(record.homePoints)\t\(record.awayPoints)\t\(digest)")
        var eventCredits = [Int: Int]()
        for play in record.events {
            if play.kind == .interception, let interceptor = play.defenderID {
                interceptions += 1
                if let tip = play.pass?.lineDeflection, tip.batterID != interceptor {
                    tippedInterceptions += 1
                    eventCredits[tip.batterID, default: 0] += 1
                }
            }
            if play.kind == .incompletion {
                incompletions += 1
                if play.pass?.result == .thrownAway { throwaways += 1 }
                if play.pass?.drop == true {
                    drops += 1
                    droppedCatches.append("\(fixtureKey)\t\(play.id)")
                }
            }
            if let pass = play.pass, let defender = pass.breakupByID,
               play.kind != .incompletion || (pass.catchPointDefenderID != nil && pass.catchPointDefenderID != defender) {
                invalidCredits.append("\(fixtureKey)\t\(play.id)\t\(defender)\t\(pass.catchPointDefenderID ?? -1)")
            }
            guard play.kind == .incompletion, let pass = play.pass, let player = pass.breakupByID else { continue }
            let key = "career \(careerSeed), fixture \(fixture.id), snap \(play.id)"
            precondition(pass.result == .incomplete && pass.drop != true, "Bad breakup outcome at \(key)")
            precondition(play.defensiveUnit.contains(player) && pass.breakupContact != nil, "Bad breakup defender at \(key)")
            let film = play.film(name: { String($0) })
            precondition(film.credits.contains { $0.label == "Breakup" && $0.value == String(player) }, "No film credit at \(key)")
            let defense = play.offenseID == record.homeID ? record.awayID : record.homeID
            precondition(BoxStat.passesDefended.contribution(play, for: defense) == 1, "No pass defended at \(key)")
            guard let position = roster[player] else { fatalError("Unknown defender \(player) at \(key)") }
            let air = pass.targetAirYards ?? 0
            let band = air < 10 ? "short" : (air < 20 ? "intermediate" : "deep")
            positions[position, default: 0] += 1
            depthBands[band, default: 0] += 1
            eventCredits[player, default: 0] += 1
            var pursuit = ""
#if MISSED_THROW_CHART
            if let contact = pass.missedThrowBreakup {
                pursuit = contact.rawValue
                precondition(pass.catchPointDefenderID == player, "Added credit must name its defender at the ball in \(key)")
                precondition(film.chart.contains { $0.label == "Breakup read" && $0.value == pursuit },
                             "No recorded breakup read at \(key)")
            }
#endif
            credits.append("\(fixtureKey)\t\(play.id)\t\(player)\t\(position.rawValue)\t\(air)\t\(pass.breakupContact!.rawValue)\t\(pursuit)")
        }
        let recordedCredits = record.players.compactMapValues(\.passBreakups)
        precondition(recordedCredits == eventCredits, "Gamebook tally differs in career \(careerSeed), fixture \(fixture.id)")
    }
}
try (tape.joined(separator: "\n") + "\n").write(to: destination.appendingPathComponent("tape.tsv"), atomically: true, encoding: .utf8)
try (credits.joined(separator: "\n") + "\n").write(to: destination.appendingPathComponent("credits.tsv"), atomically: true, encoding: .utf8)
try (droppedCatches.joined(separator: "\n") + "\n").write(
    to: destination.appendingPathComponent("drops.tsv"), atomically: true, encoding: .utf8)
let invalid = invalidCredits.isEmpty ? "" : invalidCredits.joined(separator: "\n") + "\n"
try invalid.write(to: destination.appendingPathComponent("invalid-credits.tsv"), atomically: true, encoding: .utf8)
precondition(domeGames > 0 && domeGames < tape.count)
print("Dome games \(domeGames), open-air games \(tape.count - domeGames)")
let teamGames = Double(tape.count * 2)
print("Games \(tape.count), team-games \(tape.count * 2), incompletions \(incompletions), throwaways \(throwaways), drops \(drops), interceptions \(interceptions)")
print(String(format: "Breakups %d, %.3f per team-game, %.2f%% of incompletions; defended passes %.3f per team-game",
             credits.count, Double(credits.count) / teamGames, 100 * Double(credits.count) / Double(incompletions),
             Double(credits.count + interceptions + tippedInterceptions) / teamGames))
print("Positions " + Position.allCases.compactMap { position in positions[position].map { "\(position.rawValue) \($0)" } }.joined(separator: ", "))
print("Depth " + ["short", "intermediate", "deep"].map { "\($0) \(depthBands[$0, default: 0])" }.joined(separator: ", "))
print("Tipped interceptions with a separate breakup credit: \(tippedInterceptions)")
