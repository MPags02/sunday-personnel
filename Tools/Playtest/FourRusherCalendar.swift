import Foundation
@testable import PersonnelCore

struct Fixture: Decodable { let seed: UInt64, week, fixture: Int, home, away: GameClub }
struct Measures: Codable {
    var games = 0, points = 0, dropbacks = 0, sacks = 0, pressures = 0
    var attempts = 0, yards = 0, rushes = 0, rushing = 0, time = 0.0
    var bothTackles = 0, screened = 0, tackleFanned = 0, badAssignments = 0
    var calledSets = [String:Int](), first = [String:Int](), individualPressures = [String:Int]()
    var sacksCharged = [String:Int](), tacklesCharged = [String:Int](), passBlocks = [String:Int]()
    var sackHalves = [Int:Int](), sackHalvesByPosition = [String:Int]()
    var comparison = [String:Int](), bothGraded = [String:Int](), bothEligible = [String:Int]()
    var named = [String](), late = [Double]()
    var firstEightSide = [Int:[String:Int]](), namedMatchups = [String:Int]()
}
let folder = URL(fileURLWithPath:CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : "../../simulation-realism/gray-league-matchups")
let inputs = try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
    .filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }
    .sorted { $0.lastPathComponent < $1.lastPathComponent }
let limit = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2])! : inputs.count
var output = Measures()
for url in inputs.prefix(limit) {
    let f = try JSONDecoder().decode(Fixture.self,from:Data(contentsOf:url))
    let roster = Dictionary(uniqueKeysWithValues:(f.home.players + f.away.players).map { ($0.id,$0) })
    var game = try FootballGame(home:f.home,away:f.away,seed:f.seed)
    var calls = [Int:(PassMatchup,UInt64)]()
    game.observePass = { _, id, matchup, seed in calls[id] = (matchup,seed) }
    let record = game.finish()
    output.games += 1
    for event in record.events where event.quarter <= 4 {
        output.points += event.points(for:f.home.id) + event.points(for:f.away.id)
        if [.run,.scramble].contains(event.kind) { output.rushes += 1; output.rushing += event.yards }
        guard let pass=event.pass, event.spike != true, let (m,seed)=calls[event.id] else { continue }
        output.dropbacks += 1
        if event.kind == .sack {
            output.sacks += 1
            if let finish = pass.sackFinish {
                let halves = finish.sharedID == nil ? 2:1
                output.sackHalves[finish.firstID,default:0] += halves
                if let pos = roster[finish.firstID]?.position { output.sackHalvesByPosition[pos.rawValue,default:0] += halves }
                if let other=finish.sharedID {
                    output.sackHalves[other,default:0] += 1
                    if let pos=roster[other]?.position { output.sackHalvesByPosition[pos.rawValue,default:0] += 1 }
                }
            }
        }
        if [.completion,.incompletion,.interception].contains(event.kind) {
            output.attempts += 1; output.time += pass.actionTime
            if event.kind == .completion { output.yards += event.yards }
        }
        if let charged=event.sackAllowedBy, let player=roster[charged] {
            output.sacksCharged[player.position.rawValue,default:0] += 1
            if player.position == .ot { output.tacklesCharged[event.offensiveUnit[2] == charged ? "LT":"RT",default:0] += 1 }
        }
        var rushers = Set<Int>()
        if pass.pressured, let lead=event.rusherID {
            output.pressures += 1; rushers.insert(lead)
            output.first[roster[lead]!.position.rawValue,default:0] += 1
        }
        for added in event.additionalPressureParticipants { rushers.insert(added.rusherID) }
        for id in rushers { output.individualPressures[roster[id]!.position.rawValue,default:0] += 1 }
        guard let edges=m.edgeFront, let edge=pass.otherEdge else {
            if pass.screen != nil {output.screened += 1} else {output.tackleFanned += 1}
            continue
        }
        output.bothTackles += 1
        let ids = Set([edges.near.rusher.id,edges.far.rusher.id])
        let blockers = Set([edges.near.blocker.id, edges.far.blocker.id])
        if ids != Set([event.defensiveUnit[0],event.defensiveUnit[3]]) ||
           blockers != Set([event.offensiveUnit[2],event.offensiveUnit[6]]) ||
           !ids.contains(edge.rusherID) || !blockers.contains(edge.blockerID) { output.badAssignments += 1 }
        let four = m.blitz == nil
        for duel in [edges.near,edges.far] {
            let side = event.offensiveUnit[2] == duel.blocker.id ? "LT":"RT"
            output.namedMatchups[side,default:0] += 1
            if f.week <= 8 {output.firstEightSide[duel.rusher.id,default:[:]][side,default:0] += 1}
        }
        let held = m.holdsOutlet == true
        let situation = four ? (held ? "four + helper":"four + five OL") : (held ? "five + helper":"five + five OL")
        output.calledSets[situation,default:0] += 1
        var old = m; old.edgeFront = nil
        let repeatPlay = Passing.resolve(old,seed:seed)
        for (label,p) in [("two edges",pass),("one edge",repeatPlay)] {
            if p.pressured { output.comparison[label+" pressures",default:0] += 1 }
            if p.result == .sacked { output.comparison[label+" sacks",default:0] += 1 }
            if p.result == .caught { output.comparison[label+" yards",default:0] += p.yards }
        }
        if four && !held {
            let time = pass.actionTime
            let band = time < 2.1 ? "<2.1":time < 2.6 ? "2.1-2.5":time < 3.1 ? "2.6-3.0":"3.1+"
            output.bothEligible[band,default:0] += 1
            if rushers.isSuperset(of:ids) {
                output.bothGraded[band,default:0] += 1
                if ids.contains(event.rusherID ?? -1), let second=event.additionalPressureParticipants.first(where:{ids.contains($0.rusherID)}) {
                    output.late.append(second.arrival-pass.pressureTime)
                }
            }
        }
        if pass.pressured && event.rusherID == edges.far.rusher.id {
            output.comparison["far edge first",default:0] += 1
            if event.sackAllowedBy == edges.far.blocker.id && output.named.count < 6 {
                output.named.append("Week \(f.week), fixture \(f.fixture), Q\(event.quarter) \(event.seconds)s, \(m.quarterback.name), \(edges.far.rusher.name) vs \(edges.far.blocker.name), pressure \(pass.pressureTime), previously \(repeatPlay.result.rawValue), seed \(seed)")
            }
        }
        if event.additionalPressureParticipants.contains(where:{$0.rusherID == edges.far.rusher.id}) { output.comparison["far edge joined",default:0] += 1 }
    }
    for (id,line) in record.players {
        if let sets=line.film?.sackProtection?.sets, let pos=roster[id]?.position { output.passBlocks[pos.rawValue,default:0] += sets }
    }
}
output.late.sort()
if !output.late.isEmpty {output.late = [output.late[output.late.count/2]]}
let encoder = JSONEncoder(); encoder.outputFormatting = [.sortedKeys]
print(String(decoding: try encoder.encode(output),as:UTF8.self))
