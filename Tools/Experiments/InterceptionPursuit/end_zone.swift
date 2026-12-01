import Foundation
import PersonnelCore

struct Result: Encodable {
    let seed: UInt64
    var counts = [String: [String:Int]]()
    var receipts = [String: String]()
    mutating func add(_ group: String, _ value: String) { counts[group, default: [:]][value, default: 0] += 1 }
}
var seasons = [Result]()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = Career(seed: seed), result = Result(seed: seed)
    try league.acceptJob(league.openings[0])
    for f in league.schedule where f.week <= 18 {
        let home = league.weeklyPlan(for: f.home, against: f.away).team
        let away = league.weeklyPlan(for: f.away, against: f.home).team
        let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id,$0) })
        let gameSeed = seed * 5141 + UInt64(f.id)
        var game = try FootballGame(home: home, away: away, seed: gameSeed)
        while !game.record.final {
            let lead = game.record.homePoints - game.record.awayPoints
            guard let p = game.advance(), p.kind == .interception else { continue }
            let spot = min(100, max(-9,100 - p.spot - p.pass!.targetAirYards!))
            guard spot <= 4 || spot == 100 else { continue }
            let player = roster[p.defenderID!]!, offense = p.offensiveUnit.map { roster[$0]! }
            var ticket = RandomSource(seed: gameSeed ^ UInt64(p.id) &* 0x274d83aa5f01036b)
            let start = ticket.next(), chase = ticket.next()
            let situation = InterceptionSituation(quarter:p.quarter,seconds:p.seconds,
                defensiveLead:p.offenseID == home.id ? -lead : lead, opponentsTimeouts: 2)
            let y = InterceptionPursuit.run(player, offense: offense, event:p, own:spot, catchSeed:start, chaseSeed:chase, situation:situation)
            let mark = y.chart.returnFrom ?? spot
            let why = y.chart.finish.rawValue
            let band = spot == 100 ? "opponent goal" : spot > 0 ? "inside the four" : spot == 0 ? "goal line" : spot >= -4 ? "1–4 deep" : "5+ deep"
            result.add(band, why)
            if spot <= 0 {
                result.add("end zone",why)
                result.add("decision", y.chart.attemptedFromEndZone == true ? "tried return" : "took touchback")
            }
            if why == "touchback" || why == "momentum" { precondition(y.yards == 0) }
            else if why == "touchdown" { precondition(mark + y.yards == 100) }
            else { precondition((1...99).contains(mark + y.yards)) }
            let key = band + " / " + why
            if result.receipts[key] == nil {
                result.receipts[key] = "\(player.name) fielded \(spot), start \(mark), yards \(y.yards), \(why), game \(f.id) play \(p.id)"
            }
        }
    }
    seasons.append(result)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(seasons))
