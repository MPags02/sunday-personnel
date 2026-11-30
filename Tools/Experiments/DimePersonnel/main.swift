import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct PackageSample: Codable {
    var plays = 0, five = 0, six = 0, sixWithThirdSafety = 0, sixWithFourthCorner = 0
    var passes = 0, attempts = 0, catches = 0, sacks = 0, interceptions = 0
    var designedRuns = 0, runYards = 0, totalYards = 0

    mutating func add(_ play: PlayEvent, backs: [Position]) {
        plays += 1
        totalYards += play.yards
        if backs.count == 5 { five += 1 }
        if backs.count == 6 {
            six += 1
            if backs.filter({ $0 == .s }).count == 3 { sixWithThirdSafety += 1 }
            if backs.filter({ $0 == .cb }).count == 4 { sixWithFourthCorner += 1 }
        }
        if play.pass != nil { passes += 1 }
        if [.incompletion, .completion, .interception].contains(play.kind) { attempts += 1 }
        if play.kind == .completion { catches += 1 }
        if play.kind == .sack { sacks += 1 }
        if play.kind == .interception { interceptions += 1 }
        if play.kind == .run || (play.kind == .fumble && play.pass == nil) {
            designedRuns += 1
            runYards += play.yards
        }
    }
}

struct Assignment: Codable {
    let name: String, position: Position, club: Int
    var snaps = 0, firstRead = 0, targets = 0, catches = 0, blitzes = 0, runContacts = 0
}

struct Report: Codable {
    let seed: UInt64
    var games = 0, points = 0, reconciledDefensiveBackGameLines = 0, emergencySix = 0
    var situations: [String: PackageSample] = [:], packages: [String: PackageSample] = [:]
    var jobs: [Int: Assignment] = [:], teams: [Int: PackageSample] = [:]
}

let seed = UInt64(CommandLine.arguments[1])!
var career = Career(seed: seed)
try career.acceptJob(career.openings[0])
var report = Report(seed: seed)
for fixture in career.schedule where fixture.week <= 18 {
    let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
    let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
    var game = try FootballGame(home: home, away: away, seed: seed * 5_141 + UInt64(fixture.id))
    let book = game.finish()
    var ordinarySnaps: [Int: Int] = [:]
    report.games += 1
    report.points += book.homePoints + book.awayPoints
    for play in book.events {
        if let extra = play.scrimmageTry {
            for id in extra.offense + extra.defense { ordinarySnaps[id, default: 0] += 1 }
        }
        if [.kickoff, .punt, .fieldGoal, .missedKick].contains(play.kind) { continue }
        for id in play.offensiveUnit + play.defensiveUnit { ordinarySnaps[id, default: 0] += 1 }
        guard play.quarter <= 4, play.spike != true, let package = play.personnel,
              [.run, .completion, .incompletion, .interception, .sack, .scramble, .fumble].contains(play.kind) else { continue }
        precondition(play.defensiveUnit.count == 11 && Set(play.defensiveUnit).count == 11)
        let positions = play.defensiveUnit.map { roster[$0]!.position }
        let backs = positions.filter { $0 == .cb || $0 == .s }
        let side = play.offenseID == home.id ? away.id : home.id
        let eligible = play.offensiveUnit.suffix(4).compactMap { roster[$0]?.position }
        let offense = eligible.filter { $0 == .wr }.count >= 3 ? "threeWR" : "twoTEOrOther"
        let down = play.down <= 2 ? "early" : (play.toGo >= 7 ? "thirdFourthLong" : "thirdFourthShortOrMedium")
        report.situations[offense + "-" + down, default: PackageSample()].add(play, backs: backs)
        report.packages[String(backs.count), default: PackageSample()].add(play, backs: backs)
        report.teams[side, default: PackageSample()].add(play, backs: backs)
        let sixthInScheme = package.defenseSlots.filter { $0 == .cb || $0 == .s }.count == 6
        if backs.count == 6 && !sixthInScheme { report.emergencySix += 1 }
        if sixthInScheme {
            precondition(backs.count == 6 && [.cb, .s].contains(positions[5]))
            let id = play.defensiveUnit[5], player = roster[id]!
            var role = report.jobs[id] ?? Assignment(name: player.name, position: player.position, club: side)
            role.snaps += 1
            if play.coverID == id && play.pass != nil {
                role.firstRead += 1
                if let target = play.targetID, target == play.firstReadID {
                    role.targets += 1
                    if play.kind == .completion { role.catches += 1 }
                }
            }
            if play.pass?.blitz?.rusherID == id { role.blitzes += 1 }
            if play.firstRunContact?.defenderID == id { role.runContacts += 1 }
            report.jobs[id] = role
        }
    }
    for player in roster.values where player.position == .cb || player.position == .s {
        let line = book.players[player.id] ?? PlayerLine()
        precondition(ordinarySnaps[player.id, default: 0] == line.positionSnaps(at: player.position),
                     "Fixture \(fixture.id), \(player.name), gamebook and box disagree")
        report.reconciledDefensiveBackGameLines += 1
    }
}
precondition(report.games == 272 && report.teams.count == 32)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
