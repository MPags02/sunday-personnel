import Foundation

struct CatchCounts: Encodable {
    var catches = 0
    var yac = 0
    var yacCounts: [String: Int] = [:]

    mutating func record(_ yards: Int) {
        catches += 1
        yac += yards
        yacCounts[String(yards), default: 0] += 1
    }
}

func depthBand(_ air: Int) -> String {
    switch air {
    case ..<0: return "behind line"
    case 0..<10: return "0–9"
    case 10..<20: return "10–19"
    case 20..<30: return "20–29"
    default: return "30+"
    }
}

struct CatchReport: Encodable {
    let seed: UInt64
    let games: Int
    let categories: [String: CatchCounts]
}

let games = 272
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    let clubs = Career(seed: seed).clubs
    var counts: [String: CatchCounts] = [:]
    for fixture in 0..<games {
        let home = fixture % clubs.count
        let away = (home + 1 + fixture / clubs.count) % clubs.count
        var football = try FootballGame(home: clubs[home], away: clubs[away], seed: seed * 1_000 + UInt64(fixture))
        for play in football.finish().events where play.kind == .completion {
            guard let air = play.pass?.targetAirYards else { continue }
            let band = depthBand(air), yards = play.yards - air
            counts[band + " completions", default: CatchCounts()].record(yards)
            if 100 - play.spot - air >= 10 {
                counts[band + " completions with room", default: CatchCounts()].record(yards)
            }
            guard play.points == 0, play.contactFumble == nil else { continue }
            counts[band + " all", default: CatchCounts()].record(yards)
            guard let tackle = play.tackle else { continue }
            precondition(play.defensiveUnit.contains(tackle.playerID) && play.tackleEligible)
            counts[band + " tackled", default: CatchCounts()].record(yards)
            counts[band + (play.ranOutOfBounds == true ? " tackled out" : " tackled in"), default: CatchCounts()].record(yards)
            if 100 - play.spot - air >= 10 {
                counts[band + " tackled with room", default: CatchCounts()].record(yards)
            }
        }
    }
    print(String(decoding: try encoder.encode(CatchReport(seed: seed, games: games, categories: counts)), as: UTF8.self))
}
