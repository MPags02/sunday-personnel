import Foundation
import PersonnelCore

func band(_ yards: Int) -> String {
    if yards < 0 { return "negative" }
    if yards == 0 { return "0" }
    if yards <= 6 { return "1-6" }
    if yards <= 13 { return "7-13" }
    if yards <= 19 { return "14-19" }
    if yards <= 39 { return "20-39" }
    if yards <= 70 { return "40-70" }
    return "71+"
}

struct Pick: Codable {
    let fixture, play, defense, spot, yardage: Int
    let defender, position: String
    let touchdown: Bool
}
struct Calendar: Codable {
    let seed: UInt64
    var games = 0, totalPicks = 0, uncharted = 0, opponentGoal = 0
    var field = [String: Int](), nonScoring = [String: Int](), endZone = [String: Int](), fieldByPosition = [String:[String:Int]]()
    var fieldTD = 0, examples = [String: Pick]()
}
var output = [Calendar]()
for argument in CommandLine.arguments.dropFirst() {
    let seed = UInt64(argument)!
    var league = Career(seed: seed), result = Calendar(seed: seed)
    try league.acceptJob(league.openings[0])
    for fixture in league.schedule where fixture.week <= 18 {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let athletes = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        let book = game.finish()
        result.games += 1
        var credited = [Int:Int](), scored = [Int:Int]()
        for (index, p) in book.events.enumerated() where p.kind == .interception {
            result.totalPicks += 1
            guard let who = p.defenderID, let player = athletes[who], let air = p.pass?.targetAirYards else {
                result.uncharted += 1
                continue
            }
            let defense = p.offenseID == home.id ? away.id : home.id
            let own = max(0, min(100, 100 - p.spot - air)), gain = p.returnYards ?? 0
            let td = p.points >= 6 && p.scoringTeam == defense
            precondition(p.defensiveUnit.contains(who) && (p.returnerID == nil || p.returnerID == who))
            if !td && index+1 < book.events.count {
                let next = book.events[index+1]
                if next.quarter == p.quarter {
                    precondition(next.offenseID == defense && next.down == 1 &&
                                 next.spot == (own == 0 ? 20 : own + gain))
                }
            }
            credited[who, default: 0] += gain
            scored[who, default: 0] += td ? 1 : 0
            let key: String
            if own == 0 {
                let ending = p.returnerID == nil ? "touchback" : (td ? "return touchdown" : "ran out of end zone")
                result.endZone[ending, default: 0] += 1
                key = "end zone / " + ending
            } else if own == 100 {
                result.opponentGoal += 1
                key = "opponent goal"
            } else {
                result.field[band(gain), default: 0] += 1
                result.fieldByPosition[player.position.rawValue, default: [:]][band(gain), default: 0] += 1
                if td { result.fieldTD += 1 }
                else { result.nonScoring[band(gain), default: 0] += 1 }
                key = "field / " + band(gain) + (td ? " / TD" : "")
            }
            if result.examples[key] == nil {
                result.examples[key] = Pick(fixture: fixture.id, play: p.id, defense: defense, spot: own, yardage: gain,
                                            defender: player.name, position: player.position.rawValue, touchdown: td)
            }
        }
        for (id, yards) in credited {
            let line = book.players[id]?.returnBreakdown?.interceptions
            precondition((line?.yards ?? 0) == yards && (line?.touchdowns ?? 0) == scored[id])
        }
    }
    output.append(result)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(output))
