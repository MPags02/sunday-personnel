import Foundation

struct DeepSupportRead {
    let originalAir: Int
    let reachable: Bool
    let safetyAssigned: Bool
    let safetyInRangeEarly: Bool
    let safetyInRangeAtArrival: Bool
    let safetyInRangeByDistanceEstimate: Bool
    let markerInRangeEarly: Bool

    static var measuring = false
    static var sample: Self?

    var depthBand: String {
        if originalAir < 25 { return "20–24" }
        if originalAir < 30 { return "25–29" }
        return "30+"
    }
}

struct Counts: Encodable {
    var deepRouteReads = 0
    var apparentLegacyInterference = 0
    var becameUnderthrow = 0
    var reachableInSameWindow = 0
    var safetyAssigned = 0
    var safetyInRangeEarly = 0
    var safetyInRangeAtArrival = 0
    var safetyInRangeByDistanceEstimate = 0
    var markerInRangeEarly = 0
    var earlySafetyWithoutEarlyMarker = 0

    mutating func record(_ read: DeepSupportRead, adjusted: Bool, legacyFlag: Bool) {
        deepRouteReads += 1
        if legacyFlag { apparentLegacyInterference += 1 }
        if adjusted { becameUnderthrow += 1; return }
        guard read.reachable else { return }
        reachableInSameWindow += 1
        if read.safetyAssigned { safetyAssigned += 1 }
        if read.safetyInRangeEarly { safetyInRangeEarly += 1 }
        if read.safetyInRangeAtArrival { safetyInRangeAtArrival += 1 }
        if read.safetyInRangeByDistanceEstimate { safetyInRangeByDistanceEstimate += 1 }
        if read.markerInRangeEarly { markerInRangeEarly += 1 }
        if read.safetyInRangeEarly && !read.markerInRangeEarly { earlySafetyWithoutEarlyMarker += 1 }
    }
}

func outcomeDigest(_ record: GameRecord) -> UInt64 {
    var digest: UInt64 = 14_695_981_039_346_656_037
    for play in record.events {
        let field = [play.id, play.quarter, play.seconds, play.offenseID, play.down, play.toGo, play.spot,
                     play.yards, play.points, play.scoringTeam ?? -1, play.returnYards ?? -1,
                     play.injuredID ?? -1, play.recoveryWeeks ?? -1, play.scoringSeconds ?? -1,
                     play.timeoutTeam ?? -1, play.timeoutClock ?? -1, play.firstDown ? 1 : 0]
        let players = [play.passerID, play.targetID, play.carrierID, play.defenderID, play.returnerID]
            .map { String($0 ?? -1) }.joined(separator: ",")
        let outcome = field.map(String.init).joined(separator: ",")
        let pass = play.pass?.result.rawValue ?? ""
        let air = play.pass?.targetAirYards ?? -999
        let credit = play.pass?.breakupByID ?? -1
        let drop = play.pass?.drop == true ? 1 : 0
        let line = "\(outcome)|\(players)|\(play.kind.rawValue)|\(pass)|\(air)|\(credit)|\(drop)|\(play.detail)\n"
        for byte in line.utf8 { digest = (digest ^ UInt64(byte)) &* 1_099_511_628_211 }
    }
    return digest
}

let destination = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
var tape: [String] = []
var totals: [String: Counts] = [:]
var checked = 0
for calendar in [39_067, 64_513] as [UInt64] {
    let league = Career(seed: calendar)
    for fixture in league.schedule {
        let seed = calendar &* 1_000 &+ UInt64(fixture.id)
        let roof = StadiumRoof.of(club: fixture.home)
        var match = try FootballGame(home: league.clubs[fixture.home], away: league.clubs[fixture.away], seed: seed, roof: roof)
#if DPI_SUPPORT_TRACE
        var throwsBySnap: [Int: (offense: Int, matchup: PassMatchup, draw: UInt64)] = [:]
        match.observePass = { offense, snap, matchup, draw in throwsBySnap[snap] = (offense, matchup, draw) }
#endif
        let record = match.finish()
        let key = "\(calendar)\t\(fixture.id)\t\(fixture.home)\t\(fixture.away)\t\(seed)"
        tape.append("\(key)\t\(record.events.count)\t\(record.homePoints)\t\(record.awayPoints)\t\(outcomeDigest(record))")
#if DPI_SUPPORT_TRACE
        for play in record.events {
            guard let pass = play.pass, pass.target != nil, pass.target != .outlet, pass.screen == nil,
                  [.caught, .incomplete, .intercepted].contains(pass.result), let air = pass.targetAirYards,
                  air >= 20 || (pass.cameBackYards ?? 0) + air >= 20 else { continue }
            guard let original = throwsBySnap[play.id], original.offense == play.offenseID else {
                fatalError("No resolver draw for \(key), snap \(play.id)")
            }
            DeepSupportRead.sample = nil
            DeepSupportRead.measuring = true
            let replay = Passing.resolve(original.matchup, seed: original.draw)
            DeepSupportRead.measuring = false
            precondition(replay.target == pass.target && replay.result == pass.result &&
                         replay.targetAirYards == air && replay.cameBackYards == pass.cameBackYards,
                         "Resolver differs at \(key), snap \(play.id)")
            checked += 1
            guard let read = DeepSupportRead.sample else { continue }
            let adjusted = read.originalAir != air || (pass.cameBackYards ?? 0) > 0
            let flag = play.kind == .defensivePenalty && play.detail.hasPrefix("Pass interference")
            totals[read.depthBand, default: Counts()].record(read, adjusted: adjusted, legacyFlag: flag)
        }
#endif
    }
}
precondition(tape.count == 544)
try (tape.joined(separator: "\n") + "\n").write(to: destination.appendingPathComponent("tape.tsv"),
                                                 atomically: true, encoding: .utf8)
#if DPI_SUPPORT_TRACE
precondition(checked > 0 && totals.values.contains { $0.reachableInSameWindow > 0 })
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
print("Matched \(checked) resolved deep or adjusted throws to live draws.")
print(String(decoding: try encoder.encode(totals), as: UTF8.self))
#endif
