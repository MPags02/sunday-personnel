import Foundation
@testable import PersonnelCore

struct Jobs: Codable {
    var dropbacks = 0, targets = 0, firstReads = 0, protection = 0
}
struct ClubSeason: Codable {
    let club: String, seed: UInt64, coordinator: String
    let interview: Int
    var games = 0, snaps = 0, usable = 0, receivingPairs = 0, lowTargetPairs = 0
    var teamDropbacks = 0, pressures = 0, sacks = 0, pointsFor = 0, pointsAgainst = 0
    var twoEndProtection = 0, backProtected = 0, endProtected = 0
    var afterContactTargets = 0, releasingPrimaryTargets = 0
    var players = [String: Jobs]()
}
func offers() -> [(seed: UInt64, interview: Int)] {
    if CommandLine.arguments[1] != "balanced" {
        return CommandLine.arguments[1].split(separator:",").map { (UInt64($0)!,0) }
    }
    var chosen = [(UInt64,Int)](), counts = [Attack:Int]()
    for seed in UInt64(91100)...UInt64(91399) {
        let career = Career(seed: seed)
        for (index, id) in career.openings.enumerated() {
            let attack = career.clubs[id].plan.offense
            if counts[attack,default:0] < 3 {
                counts[attack,default:0] += 1
                chosen.append((seed,index))
                break
            }
        }
        if chosen.count == 12 { break }
    }
    precondition(counts.count == 4 && chosen.count == 12)
    return chosen
}
var output = [ClubSeason]()
for (seed, index) in offers() {
    var career = Career(seed:seed)
    try career.acceptJob(career.openings[index])
    let id = career.userClub!, club = career.clubs[id]
    var report = ClubSeason(club:club.name,seed:seed,coordinator:club.plan.offense.rawValue,interview:index+1)
    var history = [Int:[Int:Jobs]]()
    while career.week <= 18 {
        let week = career.week
        let fixture = career.schedule.first { $0.week == week && $0.includes(id) }
        try career.advanceWeek()
        guard fixture != nil, let game = career.latestGame else { continue }
        let who = Dictionary(uniqueKeysWithValues:career.clubs[id].players.map { ($0.id,$0) })
        let tightEnds = Set(who.values.filter { $0.position == .te }.map(\.id))
        var totals = [Int:Jobs](), previous = [Int:Jobs]()
        for (past,data) in history where (1...8).contains(week - past) {
            for (player,job) in data {
                previous[player,default:Jobs()].dropbacks += job.dropbacks
                previous[player,default:Jobs()].targets += job.targets
            }
        }
        report.games += 1
        report.pointsFor += game.homeID == id ? game.homePoints : game.awayPoints
        report.pointsAgainst += game.homeID == id ? game.awayPoints : game.homePoints
        for snap in game.events where snap.offenseID == id && snap.quarter <= 4 && snap.spike != true {
            guard snap.offensiveUnit.count == 11, snap.defensiveUnit.count == 11, snap.personnel != nil,
                  [.run,.completion,.incompletion,.scramble,.interception,.fumble,.sack].contains(snap.kind) else { continue }
            let ends = snap.offensiveUnit.filter(tightEnds.contains)
            if let pass = snap.pass {
                report.teamDropbacks += 1
                if pass.pressured { report.pressures += 1 }
                if snap.kind == .sack { report.sacks += 1 }
                if ends.count == 2, let pickup = pass.pickup {
                    report.twoEndProtection += 1
                    if who[pickup.playerID]?.position == .rb { report.backProtected += 1 }
                    if ends.contains(pickup.playerID) { report.endProtected += 1 }
                    precondition(pickup.playerID != snap.firstReadID && pickup.playerID != pass.secondRead?.receiverID)
                    if pickup.madeContact && snap.targetID == pickup.playerID { report.afterContactTargets += 1 }
                    if let target = snap.targetID, target == snap.firstReadID && ends.contains(target) {
                        report.releasingPrimaryTargets += 1
                    }
                }
                for player in ends {
                    totals[player,default:Jobs()].dropbacks += 1
                    if snap.targetID == player { totals[player]!.targets += 1 }
                    if snap.firstReadID == player { totals[player]!.firstReads += 1 }
                    if snap.pass?.pickup?.playerID == player { totals[player]!.protection += 1 }
                }
            }
            guard ends.count == 2, snap.personnel?.twoTightEnds == true else { continue }
            let positions = snap.offensiveUnit.compactMap { who[$0]?.position }
            guard positions.filter({$0 == .wr}).count == 2, positions.filter({$0 == .rb}).count == 1 else { continue }
            report.snaps += 1
            let film = ends.compactMap { previous[$0] }
            guard film.count == 2, film.allSatisfy({$0.dropbacks >= 40}) else { continue }
            report.usable += 1
            let secondary = film.map { Double($0.targets) / Double($0.dropbacks) }.min()!
            if secondary >= 0.15 { report.receivingPairs += 1 }
            if secondary <= 0.08 { report.lowTargetPairs += 1 }
        }
        history[week] = totals
        for (id,job) in totals {
            let key = who[id]!.name+" #"+String(id)
            report.players[key,default:Jobs()].dropbacks += job.dropbacks
            report.players[key]!.targets += job.targets
            report.players[key]!.firstReads += job.firstReads
            report.players[key]!.protection += job.protection
        }
    }
    precondition(report.games == 17)
    output.append(report)
}
let encoder=JSONEncoder()
encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
try encoder.encode(output).write(to:URL(fileURLWithPath:CommandLine.arguments[2]))
