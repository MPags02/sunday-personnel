import Foundation

struct Totals: Encodable {
    var catches = 0
    var tackles = 0
    var exits = 0
    var creditedExits = 0
    var assistedExits = 0
    var yac = 0
}

let gamesPerSeed = 272
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    let clubs = Career(seed: seed).clubs
    var depths: [String: Totals] = [:]
    for i in 0..<gamesPerSeed {
        let home = i % clubs.count
        let away = (home + 1 + i / clubs.count) % clubs.count
        var match = try FootballGame(home: clubs[home], away: clubs[away], seed: seed * 1000 + UInt64(i))
        for play in match.finish().events where play.kind == .completion && play.points == 0 && play.contactFumble == nil {
            guard let air = play.pass?.targetAirYards else { continue }
            let key: String
            switch air {
            case ..<0: key = "negative"
            case 0..<10: key = "0–9"
            case 10..<20: key = "10–19"
            case 20..<30: key = "20–29"
            default: key = "30+"
            }
            depths[key, default: Totals()].catches += 1
            depths[key, default: Totals()].yac += play.yards - air
            if let tackle = play.tackle {
                precondition(play.defensiveUnit.contains(tackle.playerID))
                depths[key, default: Totals()].tackles += 1
                if play.ranOutOfBounds == true {
                    depths[key, default: Totals()].creditedExits += 1
                    if tackle.assistID != nil { depths[key, default: Totals()].assistedExits += 1 }
                }
            }
            if play.ranOutOfBounds == true { depths[key, default: Totals()].exits += 1 }
        }
    }
    print(String(decoding: try encoder.encode(depths), as: UTF8.self))
}
