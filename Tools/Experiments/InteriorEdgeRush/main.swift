import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct Front: Codable {
    var plays = 0, dropbacks = 0, sacks = 0, pressures = 0, designedRuns = 0, runYards = 0
    mutating func record(_ play: PlayEvent) {
        plays += 1
        if let pass = play.pass {
            dropbacks += 1
            if pass.pressured { pressures += 1 }
            if play.kind == .sack { sacks += 1 }
        } else if play.kind == .run || play.kind == .fumble {
            designedRuns += 1
            runYards += play.yards
        }
    }
}
struct EdgeJob: Codable {
    let name: String, club: String
    var insideSnaps = 0, chartedRushes = 0, firstPressures = 0, joinedPressures = 0
    var sackCredits = 0.0, runContacts = 0
}
struct Receipt: Codable {
    let week: Int, offense: String, defense: String, quarter: Int, down: Int, toGo: Int
    let interiorEnd: String, blocker: String?, rusherOutsideHim: String, result: String
    let sackCredit: Double, firstPressure: Bool
}
struct Report: Codable {
    let seed: UInt64
    var games = 0, points = 0, verifiedEdgeAndTackleLines = 0
    var league = Front(), dime = Front(), threeEdges = Front()
    var frontByClub: [String: Front] = [:], insideJobs: [Int: EdgeJob] = [:]
    var firstSack: Receipt?, firstPressureWithoutSack: Receipt?
}

let seed = UInt64(CommandLine.arguments[1])!
var career = Career(seed: seed)
try career.acceptJob(career.openings[0])
var report = Report(seed: seed)
for fixture in career.schedule where fixture.week <= 18 {
    let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
    let players = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
    var simulation = try FootballGame(home: home, away: away, seed: seed * 5_141 + UInt64(fixture.id))
    let game = simulation.finish()
    var positionSnaps: [Int: Int] = [:], individualSacks: [Int: Double] = [:]
    report.games += 1
    report.points += game.homePoints + game.awayPoints
    for play in game.events {
        if let extra = play.scrimmageTry {
            for id in extra.offense + extra.defense { positionSnaps[id, default: 0] += 1 }
        }
        if play.kind == .sack, let primary = play.defenderID {
            if let partner = play.pass?.sackFinish?.sharedID, partner != primary {
                individualSacks[primary, default: 0] += 0.5
                individualSacks[partner, default: 0] += 0.5
            } else { individualSacks[primary, default: 0] += 1 }
        }
        if [.punt,.kickoff,.fieldGoal,.missedKick].contains(play.kind) { continue }
        for id in play.offensiveUnit + play.defensiveUnit { positionSnaps[id, default: 0] += 1 }
        guard play.quarter <= 4, play.spike != true, let lineup = play.personnel,
              [.sack,.completion,.incompletion,.interception,.run,.scramble,.fumble].contains(play.kind) else { continue }
        report.league.record(play)
        guard lineup.dimeBack != nil else { continue }
        report.dime.record(play)
        let listed = play.defensiveUnit.map { players[$0]!.position }
        let ends = listed[0...3].filter { $0 == .edge }
        guard ends.count == 3 else { continue }
        let slots = (1...2).filter { listed[$0] == .edge }
        precondition(slots.count == 1 && listed[0] == .edge && listed[3] == .edge)
        precondition(listed.filter { $0 == .cb || $0 == .s }.count == 6 && Set(play.defensiveUnit).count == 11)
        let slot = slots[0], id = play.defensiveUnit[slot], end = players[id]!
        let attack = play.offenseID == home.id ? home : away
        let defense = play.offenseID == home.id ? away : home
        report.threeEdges.record(play)
        report.frontByClub[defense.name, default: Front()].record(play)
        var job = report.insideJobs[id] ?? EdgeJob(name: end.name, club: defense.name)
        job.insideSnaps += 1
        let primary = play.rusherID == id
        let other = play.pass?.otherRush?.rusherID == id
        let displaced = play.pass?.blitz?.displaced?.rusherID == id
        if primary || other || displaced { job.chartedRushes += 1 }
        let first = primary && play.pass?.pressured == true
        if first { job.firstPressures += 1 }
        if play.additionalPressureParticipants.contains(where: { $0.rusherID == id }) { job.joinedPressures += 1 }
        if play.firstRunContact?.defenderID == id { job.runContacts += 1 }
        var credit = 0.0
        if play.kind == .sack {
            let partner = play.pass?.sackFinish?.sharedID
            if play.defenderID == id { credit = partner == nil || partner == id ? 1 : 0.5 }
            else if partner == id { credit = 0.5 }
        }
        job.sackCredits += credit
        report.insideJobs[id] = job
        if (credit > 0 && report.firstSack == nil) || (first && play.kind != .sack && report.firstPressureWithoutSack == nil) {
            let blocker = primary ? play.blockerID : (other ? play.pass?.otherRush?.blockerID : play.pass?.blitz?.displaced?.blockerID)
            let receipt = Receipt(week: fixture.week, offense: attack.name, defense: defense.name, quarter: play.quarter,
                                  down: play.down, toGo: play.toGo, interiorEnd: end.name,
                                  blocker: blocker.flatMap { players[$0]?.name },
                                  rusherOutsideHim: players[play.defensiveUnit[slot == 1 ? 0 : 3]]!.name,
                                  result: play.kind.rawValue, sackCredit: credit, firstPressure: first)
            if credit > 0 { report.firstSack = receipt } else { report.firstPressureWithoutSack = receipt }
        }
    }
    for player in players.values where player.position == .edge || player.position == .dt {
        let line = game.players[player.id] ?? PlayerLine()
        precondition(positionSnaps[player.id, default: 0] == line.positionSnaps(at: player.position))
        precondition(individualSacks[player.id, default: 0] == line.defensiveSacks)
        report.verifiedEdgeAndTackleLines += 1
    }
}
precondition(report.games == 272)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(report).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
