import Foundation

struct Sample: Encodable {
    let seed: UInt64
    var games = 0
    var points = 0
    var sacks = 0
    var sackFumbles = 0
    var noRecovery = 0
    var recoveredByOriginalCarrier = 0
    var recoveries: [String: [String: Int]] = [:]

    mutating func record(_ game: GameRecord, positions: [Int: Position]) {
        games += 1
        points += game.homePoints + game.awayPoints

        let charts = game.events.compactMap(\.contactFumble)
        let filed = game.players.values.compactMap(\.contactFumbles)
        precondition(filed.map(\.fumbles).reduce(0, +) == charts.count)
        precondition(filed.map(\.lost).reduce(0, +) == charts.filter(\.lost).count)
        precondition(filed.map(\.forced).reduce(0, +) == charts.filter { $0.forcedBy != nil }.count)
        precondition(filed.map(\.ownRecoveries).reduce(0, +) == charts.filter { $0.recoveredBy != nil && !$0.lost }.count)
        precondition(filed.map(\.opponentRecoveries).reduce(0, +) == charts.filter { $0.recoveredBy != nil && $0.lost }.count)

        for play in game.events where play.kind == .sack {
            sacks += 1
            guard let fumble = play.contactFumble else { continue }
            sackFumbles += 1
            guard let player = fumble.recoveredBy else {
                noRecovery += 1
                continue
            }
            let onOffense = play.offensiveUnit.contains(player), onDefense = play.defensiveUnit.contains(player)
            precondition(onOffense != onDefense && onDefense == fumble.lost)
            guard let position = positions[player] else { preconditionFailure("Recovery without a roster position") }
            let job: String
            switch position {
            case .ot, .og, .c: job = "OL"
            case .edge, .dt: job = "DL"
            case .lb: job = "LB"
            case .cb, .s: job = "DB"
            case .qb: job = "QB"
            case .rb, .te, .wr: job = "skill"
            case .k, .p: job = "specialist"
            }
            if player == fumble.carrierID { recoveredByOriginalCarrier += 1 }
            recoveries[onOffense ? "offense" : "defense", default: [:]][job, default: 0] += 1
        }
    }
}

let arguments = CommandLine.arguments.dropFirst()
precondition(!arguments.isEmpty)
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
for argument in arguments {
    guard let seed = UInt64(argument) else { fatalError("Invalid seed \(argument)") }
    let career = Career(seed: seed)
    let positions = Dictionary(uniqueKeysWithValues: career.clubs.flatMap { club in
        club.players.map { ($0.id, $0.position) }
    })
    var report = Sample(seed: seed)
    for fixture in career.schedule where fixture.week <= 18 {
        var match = try FootballGame(home: career.clubs[fixture.home], away: career.clubs[fixture.away],
                                     seed: seed &* 1_000 &+ UInt64(fixture.id))
        report.record(match.finish(), positions: positions)
    }
    precondition(report.games == 272)
    precondition(report.recoveries.values.flatMap { $0.values }.reduce(0, +) + report.noRecovery == report.sackFumbles)
    print(String(decoding: try encoder.encode(report), as: UTF8.self))
}
