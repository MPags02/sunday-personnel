import Foundation

struct PersonnelCounts: Encodable {
    var snaps = 0
    var heavy = 0
    var nickel = 0
    var dime = 0
    var heavyNickel = 0
    var wideNickel = 0
    var bigNickel = 0
    var bigAgainstHeavy = 0
    var bigAgainstWide = 0
    var passPlays = 0
    var sacks = 0
    var rushes = 0
    var rushingYards = 0
    var points = 0
    var games = 0
    var teamGames = 0
    var thirdCornerShares = 0.0
    var thirdSafetyShares = 0.0
    var twoBoundaryCornerShares = 0.0
    var twoHighSafetyShares = 0.0

    mutating func record(_ game: GameRecord, positions: [Int: Position]) {
        games += 1
        points += game.homePoints + game.awayPoints
        var teams: [Int: [Int: Int]] = [game.homeID: [:], game.awayID: [:]]
        var teamSnaps: [Int: Int] = [:]
        for event in game.events {
            switch event.kind {
            case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel: break
            default: continue
            }
            guard let formation = event.personnel else { continue }
            let defense = event.offenseID == game.homeID ? game.awayID : game.homeID
            precondition(event.defensiveUnit.count == 11 && Set(event.defensiveUnit).count == 11)
            precondition(event.defensiveUnit.allSatisfy { positions[$0] != nil })
            teamSnaps[defense, default: 0] += 1
            for id in event.defensiveUnit { teams[defense, default: [:]][id, default: 0] += 1 }
            snaps += 1
            if formation.twoTightEnds { heavy += 1 }
            if formation.dimeBack != nil { dime += 1 }
            if formation.nickel, formation.dimeBack == nil {
                nickel += 1
                if formation.twoTightEnds { heavyNickel += 1 } else { wideNickel += 1 }
            }
            #if BIG_NICKEL
            if formation.nickelSafety == true {
                precondition(formation.nickel && formation.dimeBack == nil)
                precondition(formation.defenseSlots[6] == .s && positions[event.defensiveUnit[6]] == .s)
                precondition((7...8).allSatisfy { positions[event.defensiveUnit[$0]] == .cb })
                precondition((9...10).allSatisfy { positions[event.defensiveUnit[$0]] == .s })
                precondition(formation.emergencyPlayers?.contains(event.defensiveUnit[6]) != true)
                bigNickel += 1
                if formation.twoTightEnds { bigAgainstHeavy += 1 } else { bigAgainstWide += 1 }
            }
            #endif
            if [.completion, .incompletion, .interception, .sack, .scramble].contains(event.kind) { passPlays += 1 }
            if event.kind == .sack { sacks += 1 }
            if event.kind == .run { rushes += 1; rushingYards += event.yards }
        }
        for team in [game.homeID, game.awayID] {
            let played = teamSnaps[team, default: 0], counts = teams[team, default: [:]]
            precondition(played > 0 && counts.values.reduce(0, +) == played * 11, "Every team snap has 11 defenders")
            func count(_ position: Position, rank: Int) -> Double {
                let ranked = counts.filter { positions[$0.key] == position }.values.sorted(by: >)
                guard ranked.indices.contains(rank - 1) else { return 0 }
                return Double(ranked[rank - 1]) / Double(played)
            }
            thirdCornerShares += count(.cb, rank: 3)
            thirdSafetyShares += count(.s, rank: 3)
            twoBoundaryCornerShares += count(.cb, rank: 1) + count(.cb, rank: 2)
            twoHighSafetyShares += count(.s, rank: 1) + count(.s, rank: 2)
            teamGames += 1
        }
    }
}

struct StudyResult: Encodable {
    let seed: UInt64
    let counts: PersonnelCounts
}

let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for seed in CommandLine.arguments.dropFirst().compactMap(UInt64.init) {
    let clubs = Career(seed: seed).clubs
    let positions = Dictionary(uniqueKeysWithValues: clubs.flatMap(\.players).map { ($0.id, $0.position) })
    var counts = PersonnelCounts()
    for fixture in 0..<272 {
        let home = fixture % clubs.count
        let away = (home + 1 + fixture / clubs.count) % clubs.count
        var game = try FootballGame(home: clubs[home], away: clubs[away], seed: seed &* 1000 &+ UInt64(fixture))
        counts.record(game.finish(), positions: positions)
    }
    precondition(counts.games == 272 && counts.teamGames == 544)
    print(String(decoding: try encoder.encode(StudyResult(seed: seed, counts: counts)), as: UTF8.self))
}
