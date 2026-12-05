import Foundation

struct Counts: Encodable {
    var snaps = 0, dropbacks = 0, sacks = 0, runs = 0, runYards = 0, points = 0, games = 0
    var empty = 0, leadAssignments = 0, jumboAssignments = 0, passTargets = 0, thirdBackSnaps = 0, sixthLineSnaps = 0
    var looks: [String: Int] = [:], nickel: [String: Int] = [:]
    var participation: [Int: [Int: Int]] = [:]
    var snapTotals: [Int: Int] = [:]

    mutating func record(_ game: GameRecord, positions: [Int: Position]) {
        games += 1
        points += game.homePoints + game.awayPoints
        for event in game.events {
            switch event.kind {
            case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble: break
            default: continue
            }
            guard event.spike != true, let personnel = event.personnel else { continue }
            let ids = event.offensiveUnit
            guard ids.count == 11, Set(ids).count == 11, ids.allSatisfy({ positions[$0] != nil }) else {
                fatalError("Snap \(event.id) \(event.kind) had invalid offensive players \(ids)")
            }
            let club = event.offenseID
            snapTotals[club, default: 0] += 1
            for id in ids { participation[club, default: [:]][id, default: 0] += 1 }
            let label: String
            #if EXPANDED
            label = event.offensivePersonnel!
            if event.emptyBackfield {
                empty += 1
                guard event.pass != nil, event.extraBlocker != true, event.runCheck == nil, event.sneak == nil else {
                    fatalError("Empty snap \(event.id) \(event.kind) broke its call with \(event.detail)")
                }
            }
            if label == "jumbo" {
                guard positions[ids[10]] == .ot, event.targetID != ids[10], event.firstReadID != ids[10],
                      event.pass?.secondRead?.receiverID != ids[10] else {
                    fatalError("Jumbo tackle had an invalid job on snap \(event.id) \(event.kind) with \(event.detail)")
                }
                if event.runBlocks?.contains(where: { $0.blockerID == ids[10] }) == true { jumboAssignments += 1 }
            }
            if label == "21" || label == "22" {
                guard positions[ids[1]] == .rb, positions[ids[10]] == .rb else {
                    fatalError("Two-back snap \(event.id) \(event.kind) used invalid backs \(ids[1]) and \(ids[10])")
                }
                if event.runBlocks?.contains(where: { $0.blockerID == ids[10] && $0.kind == .climb }) == true { leadAssignments += 1 }
            }
            #else
            label = personnel.twoTightEnds ? "12" : "11"
            #endif
            looks[label, default: 0] += 1
            if personnel.nickel { nickel[label, default: 0] += 1 }
            snaps += 1
            if event.pass != nil { dropbacks += 1 }
            if event.kind == .sack { sacks += 1 }
            if event.targetID != nil { passTargets += 1 }
            if event.kind == .run { runs += 1; runYards += event.yards }
        }
    }

    mutating func finish(positions: [Int: Position]) {
        precondition(snapTotals.values.reduce(0, +) == snaps)
        for (team, counts) in participation {
            precondition(counts.values.reduce(0, +) == snapTotals[team, default: 0] * 11)
            let backs = counts.filter { positions[$0.key] == .rb }.values.sorted(by: >)
            let line = counts.filter { id, _ in
                guard let position = positions[id] else { return false }
                return position == .ot || position == .og || position == .c
            }.values.sorted(by: >)
            if backs.count >= 3 { thirdBackSnaps += backs[2] }
            if line.count >= 6 { sixthLineSnaps += line[5] }
        }
        participation = [:]
        snapTotals = [:]
    }
}

struct Result: Encodable { let seed: UInt64; let counts: Counts }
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
    counts.finish(positions: positions)
    print(String(decoding: try encoder.encode(Result(seed: seed, counts: counts)), as: UTF8.self))
}
