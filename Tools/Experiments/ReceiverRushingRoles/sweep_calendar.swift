import Foundation
import PersonnelCore

struct Rushing: Codable {
    var count = 0, yards = 0, touchdowns = 0, losses = 0, twenty = 0, forty = 0, fumbles = 0
    var distance = [Int]()
    mutating func add(_ play: PlayEvent) {
        count += 1
        yards += play.yards
        touchdowns += play.scoringTeam == play.offenseID && play.points >= 6 ? 1 : 0
        losses += play.yards < 0 ? 1 : 0
        twenty += play.yards >= 20 ? 1 : 0
        forty += play.yards >= 40 ? 1 : 0
        fumbles += play.kind == .fumble ? 1 : 0
        distance.append(play.yards)
    }
}

struct Calendar: Codable {
    var games = 0, points = 0, rbCarries = 0, qbCarries = 0, wrCarries = 0
    var fakes = 0, follows = 0, pairs = [String: Rushing](), samples = [String: String]()
    var teams = [String: Int](), players = [String: Int]()
}

var result = [String: Calendar]()
for argument in CommandLine.arguments.dropFirst() {
    let seed = UInt64(argument)!
    var league = Career(seed: seed), report = Calendar()
    try league.acceptJob(league.openings[0])
    for fixture in league.schedule where fixture.week <= 18 {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let roster = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        let box = game.finish()
        report.games += 1
        report.points += box.homePoints + box.awayPoints
        var carries = [Int:Int](), yards = [Int:Int]()
        for (index,p) in box.events.enumerated() {
            guard let motion = p.receiverMotion, let runner = roster[motion.receiverID] else { continue }
            precondition(p.offensiveUnit.contains(motion.receiverID) && runner.position == .wr)
            precondition(p.defensiveUnit.contains(motion.edgeID))
            if !motion.handoff {
                precondition(p.carrierID != runner.id)
                report.fakes += 1
                report.follows += motion.edgeFollowed ? 1 : 0
                continue
            }
            precondition(p.carrierID == runner.id && p.targetID == nil && p.passerID == nil)
            precondition(p.kind == .run || p.kind == .fumble)
            precondition(p.offensiveUnit.contains(motion.blockerID!) && motion.blockerID != runner.id)
            precondition(p.defensiveUnit.contains(motion.forceID!))
            if p.kind == .fumble {
                precondition(p.defenderID == motion.finisherID && p.tackle == nil)
                if index + 1 < box.events.count {
                    let next = box.events[index + 1]
                    if next.quarter == p.quarter && next.kind != .kickoff {
                        precondition(next.offenseID != p.offenseID)
                        precondition(next.spot == (p.spot + p.yards >= 100 ? 20 : max(1,100-p.spot-p.yards)))
                        report.samples["fumble restart"] = "Fixture \(fixture.id), play \(p.id), \(p.spot) + \(p.yards), "
                            + "new offense \(next.offenseID) at its \(next.spot)"
                    }
                }
            }
            let team = p.offenseID == home.id ? home : away
            report.teams[team.name, default:0] += 1
            report.players["\(runner.name) #\(runner.id)", default:0] += 1
            carries[runner.id, default:0] += 1
            yards[runner.id, default:0] += p.yards
            for group in ["all", team.plan.offense.rawValue, motion.sealed == true ? "sealed" : "force outside",
                          motion.edgeFollowed ? "edge widened" : "edge stayed", p.spot >= 80 ? "red zone" : "open field"] {
                report.pairs[group,default:Rushing()].add(p)
            }
            if let hit = motion.firstContact, let defender = roster[hit.defenderID] {
                report.pairs["first " + defender.position.rawValue, default:Rushing()].add(p)
                if let depth = hit.yardsFromLine {
                    let band = depth < 0 ? "behind" : depth < 3 ? "0–2" : depth < 8 ? "3–7" : "8+"
                    report.pairs["first contact " + band,default:Rushing()].add(p)
                }
            }
            let category = p.kind == .fumble ? "fumble" : p.points >= 6 ? "score" : p.yards >= 20 ? "long" : p.yards < 0 ? "loss" : "gain"
            if report.samples[category] == nil {
                let film = p.film(name: { roster[$0]?.name ?? String($0) })
                report.samples[category] = "Fixture \(fixture.id), week \(fixture.week), play \(p.id), \(team.name) — "
                    + ([film.result] + (film.credits + film.chart).map(\.line)).joined(separator: " | ")
            }
        }
        for (id,line) in box.players where line.rushes > 0 {
            switch roster[id]!.position {
            case .qb: report.qbCarries += line.rushes
            case .rb: report.rbCarries += line.rushes
            case .wr:
                report.wrCarries += line.rushes
                precondition(carries[id] == line.rushes && yards[id] == line.rushYards)
                precondition(line.rushUsage?.receiverSweeps?.carries == line.rushes
                             && line.rushUsage?.receiverSweeps?.yards == line.rushYards
                             && line.rushUsage?.receiverSweeps?.touchdowns == line.rushTD)
            default: break
            }
        }
    }
    result[argument] = report
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(result), as: UTF8.self))
