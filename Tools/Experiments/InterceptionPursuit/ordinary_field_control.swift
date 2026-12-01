import Foundation
import PersonnelCore

struct ChartPresence: Decodable {
    struct Mark: Decodable { let finish: String }
    let interceptionRun: Mark?
}

struct Game: Encodable {
    var eligible = [Int:String]()
    var firstChart: Int?
    var finalHash = ""
}

let encoder = JSONEncoder(), decoder = JSONDecoder()
encoder.outputFormatting = [.sortedKeys]
var games = [String:Game]()
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = Career(seed: seed)
    try league.acceptJob(league.openings[0])
    for f in league.schedule.filter({ $0.week <= 4 }) {
        let home = league.weeklyPlan(for: f.home, against: f.away).team
        let away = league.weeklyPlan(for: f.away, against: f.home).team
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(f.id))
        var check = Game(), digest: UInt64 = 14695981039346656037
        for p in game.finish().events {
            let data = try encoder.encode(p)
            if p.kind == .interception, 100 - p.spot - (p.pass?.targetAirYards ?? 0) <= 4 {
                check.eligible[p.id] = String(digest, radix: 16)
                let observed = try decoder.decode(ChartPresence.self, from: data)
                if check.firstChart == nil && observed.interceptionRun != nil {
                    check.firstChart = p.id
                }
            }
            for byte in data { digest = (digest ^ UInt64(byte)) &* 1099511628211 }
        }
        check.finalHash = String(digest, radix: 16)
        games["\(seed)-\(f.id)"] = check
    }
}
FileHandle.standardOutput.write(try encoder.encode(games))
