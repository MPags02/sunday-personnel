import Foundation
import PersonnelCore

struct Wire: Decodable {
    struct Chart: Decodable {
        let fieldedAt, returnFrom, pursuerID, returnTenths: Int?
        let finish: String
        let attemptedFromEndZone: Bool?
    }
    let interceptionRun: Chart?
}
struct Results: Encodable {
    let seed: UInt64
    var games = 0, points = 0, plays = 0
    var totals = [String:[String:Int]](), firstPick = [Int:[Int]](), named = [String:String]()
    mutating func add(_ key: String, _ item: String) { totals[key, default: [:]][item, default: 0] += 1 }
}
func bucket(_ gain: Int) -> String {
    if gain < 0 { return "loss" }
    if gain == 0 { return "zero" }
    if gain < 7 { return "1-6" }
    if gain < 14 { return "7-13" }
    if gain < 20 { return "14-19" }
    if gain < 40 { return "20-39" }
    if gain < 71 { return "40-70" }
    return "71+"
}
let encoder = JSONEncoder(), decoder = JSONDecoder()
var output = [Results]()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = Career(seed: seed), result = Results(seed: seed)
    try league.acceptJob(league.openings[0])
    for f in league.schedule where f.week <= 18 {
        let home = league.weeklyPlan(for: f.home, against: f.away).team, away = league.weeklyPlan(for: f.away, against: f.home).team
        let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id,$0) })
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(f.id))
        let book = game.finish()
        result.games += 1
        result.points += book.homePoints + book.awayPoints
        result.plays += book.events.count
        var gains=[Int:Int](), scores=[Int:Int](), attempts=[Int:Int]()
        for (index,p) in book.events.enumerated() where p.kind == .interception {
            let who = p.defenderID!, air = p.pass!.targetAirYards!, own = min(100, max(-9,100 - p.spot - air))
            let gain = p.returnYards ?? 0
            let defense = p.offenseID == home.id ? away.id : home.id
            let td = p.scoringTeam == defense && p.points >= 6
            if result.firstPick[f.id] == nil {
                result.firstPick[f.id] = [p.id,p.quarter,p.seconds,p.spot,p.down,p.toGo,p.offenseID,p.passerID!,p.targetID!,who,air]
            }
            let chart = try decoder.decode(Wire.self, from: encoder.encode(p)).interceptionRun
            let mark = chart?.returnFrom ?? own
            let outcome = chart?.finish ?? (td ? "touchdown" : own <= 0 ? "touchback" : "older return")
            let location = own == 100 ? "opponent goal" : own <= 0 ? "end zone" : "field"
            let category = td ? "score" : outcome == "touchback" || outcome == "momentum" ? outcome : bucket(gain)
            result.add(location,category)
            result.add(location + "/" + people[who]!.position.rawValue,category)
            let depth = air < 0 ? "negative" : air < 10 ? "0-9" : air < 20 ? "10-19" : "20+"
            result.add(location + "/air/" + depth,category)
            result.add(location + "/air/" + depth + "/" + people[who]!.position.rawValue,category)
            if let finish = chart?.pursuerID {
                precondition(p.tackle?.playerID == finish && p.offensiveUnit.contains(finish))
                result.add("tackler",people[finish]!.position.rawValue)
            }
            if let owner=p.returnerID {
                precondition(owner == who)
                gains[who,default:0] += gain
                attempts[who,default:0] += 1
                scores[who,default:0] += td ? 1 : 0
            }
            if td { precondition(mark + gain == 100) }
            else if index + 1 < book.events.count && book.events[index+1].quarter == p.quarter {
                let next=book.events[index+1]
                let awarded = outcome == "touchback" ? 20 : outcome == "momentum" ? own : mark + gain
                precondition(next.offenseID == defense && next.down == 1 && next.spot == awarded)
                result.add("checks","next possession")
            } else { result.add("checks","period or final") }
            let tag = location + "/" + outcome + "/" + category
            if result.named[tag] == nil {
                result.named[tag]="\(people[who]!.name) from \(own), credited \(gain), start \(mark), game \(f.id) play \(p.id), Q\(p.quarter) \(p.seconds)"
            }
        }
        for (who,count) in attempts {
            let line=book.players[who]!.returnBreakdown!.interceptions
            precondition(line.yards == gains[who] && line.attempts == count && line.touchdowns == scores[who,default:0])
            result.add("checks","player game lines")
        }
    }
    output.append(result)
}
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(output))
