import Foundation

struct Sample: Encodable {
    let seed: UInt64
    var games = 0
    var kickoffs = 0
    var returns = 0
    var yards = 0
    var atLeast40Yards = 0
    var touchdowns = 0
    var unflaggedReturns = 0
    var unflaggedYards = 0
    var unflaggedAtLeast40Yards = 0
    var acceptedFouls: [String: Int] = [:]
    var tackleCounts: [String: Int] = [:]
    var assistCounts: [String: Int] = [:]
    var positionCounts: [String: Int] = [:]
    var backsPerReturn: [String: Int] = [:]
    var kickoffFinishes: [String: Int] = [:]

    mutating func record(_ play: PlayEvent, positions: [Int: Position], home: GameClub, away: GameClub) {
        guard let placement = play.kickoffPlacement else { return }
        precondition(play.onside == nil && play.safetyKick == nil)
        precondition(Set(play.defensiveUnit).count == 11 && play.defensiveUnit.count == 11)
        precondition(play.defensiveUnit.first == placement.kickerID)
        let kicking = play.offenseID == home.id ? away : home
        let kickingIDs = Set(kicking.players.map(\.id))
        precondition(play.defensiveUnit.allSatisfy(kickingIDs.contains))
        kickoffs += 1
        kickoffFinishes[placement.finish.rawValue, default: 0] += 1
        guard placement.finish == .returned, let gain = play.returnYards else { return }
        returns += 1
        yards += gain
        if gain >= 40 { atLeast40Yards += 1 }
        if let foul = play.kickReturnFoul {
            acceptedFouls[foul.kind.rawValue, default: 0] += 1
        } else {
            unflaggedReturns += 1
            unflaggedYards += gain
            if gain >= 40 { unflaggedAtLeast40Yards += 1 }
        }
        if play.points == 6 && play.scoringTeam == play.offenseID { touchdowns += 1 }
        let spots = play.defensiveUnit.compactMap { positions[$0] }
        precondition(spots.count == 11)
        for spot in spots { positionCounts[spot.rawValue, default: 0] += 1 }
        backsPerReturn[String(spots.filter { $0 == .rb }.count), default: 0] += 1
        // Credits appear only on engine versions that have the separate kickoff stop feature.
        if let credit = play.tackle {
            precondition(play.defensiveUnit.contains(credit.playerID))
            if let position = positions[credit.playerID] { tackleCounts[position.rawValue, default: 0] += 1 }
            if let assist = credit.assistID {
                precondition(assist != credit.playerID && play.defensiveUnit.contains(assist))
                if let position = positions[assist] { assistCounts[position.rawValue, default: 0] += 1 }
            }
        }
    }
}

let arguments = CommandLine.arguments.dropFirst()
precondition(!arguments.isEmpty, "Provide one or more league seeds.")
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for argument in arguments {
    guard let seed = UInt64(argument) else { fatalError("Invalid seed \(argument)") }
    let league = Career(seed: seed)
    let fixtures = league.schedule.filter { $0.week <= 18 }.prefix(160)
    let positions = Dictionary(uniqueKeysWithValues: league.clubs.flatMap { club in
        club.players.map { ($0.id, $0.position) }
    })
    var report = Sample(seed: seed)
    for fixture in fixtures {
        let home = league.clubs[fixture.home], away = league.clubs[fixture.away]
        var match = try FootballGame(home: home, away: away, seed: seed &* 1_000 &+ UInt64(fixture.id))
        let game = match.finish()
        report.games += 1
        for play in game.events { report.record(play, positions: positions, home: home, away: away) }
    }
    precondition(report.games == 160 && report.returns > 0)
    precondition(report.positionCounts.values.reduce(0, +) == report.returns * 11)
    precondition(report.unflaggedReturns + report.acceptedFouls.values.reduce(0, +) == report.returns)
    print(String(decoding: try encoder.encode(report), as: UTF8.self))
}
