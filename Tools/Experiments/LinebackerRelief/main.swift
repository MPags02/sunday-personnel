import Foundation

struct Counts: Encodable {
    var games = 0, teamGames = 0, plays = 0, frontAtTenPercent = 0
    var sharesByRank = Array(repeating: 0.0, count: 11)
    var linebackerSharesByRank = Array(repeating: 0.0, count: 5)
    var points = 0, sacks = 0, dropbacks = 0, runs = 0, runYards = 0

    mutating func record(_ game: GameRecord, positions: [Int: Position]) {
        games += 1
        points += game.awayPoints + game.homePoints
        var snaps: [Int: Int] = [:], defenders: [Int: [Int: Int]] = [:]
        for event in game.events {
            guard event.personnel != nil, event.spike != true else { continue }
            switch event.kind {
            case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble: break
            default: continue
            }
            let unit = event.defensiveUnit
            guard unit.count == 11, Set(unit).count == 11 else { fatalError("Invalid defensive unit on \(event.id)") }
            let side = event.offenseID == game.homeID ? game.awayID : game.homeID
            snaps[side, default: 0] += 1
            for id in unit { defenders[side, default: [:]][id, default: 0] += 1 }
            if event.pass != nil { dropbacks += 1 }
            if event.kind == .sack { sacks += 1 }
            if event.kind == .run { runs += 1; runYards += event.yards }
        }
        for (side, count) in snaps {
            let jobs = defenders[side, default: [:]]
            precondition(jobs.values.reduce(0, +) == 11 * count)
            let front = jobs.filter { [Position.dt, .edge, .lb].contains(positions[$0.key] ?? .qb) }.values.sorted(by: >)
            let linebackers = jobs.filter { positions[$0.key] == .lb }.values.sorted(by: >)
            frontAtTenPercent += front.filter { 10 * $0 >= count }.count
            for (i, snaps) in front.prefix(sharesByRank.count).enumerated() {
                sharesByRank[i] += Double(snaps) / Double(count)
            }
            for (i, snaps) in linebackers.prefix(linebackerSharesByRank.count).enumerated() {
                linebackerSharesByRank[i] += Double(snaps) / Double(count)
            }
            teamGames += 1
            plays += count
        }
    }
}

struct Measurement: Encodable { let seed: UInt64; let counts: Counts }
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    let clubs = Career(seed: seed).clubs
    let positions = Dictionary(uniqueKeysWithValues: clubs.flatMap(\.players).map { ($0.id, $0.position) })
    var counts = Counts()
    for index in 0..<272 {
        let home = index % clubs.count, away = (home + 1 + index / clubs.count) % clubs.count
        var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed &* 1000 &+ UInt64(index))
        counts.record(game.finish(), positions: positions)
    }
    print(String(decoding: try encoder.encode(Measurement(seed: seed, counts: counts)), as: UTF8.self))
}
