import Foundation
@testable import PersonnelCore

struct Fixture: Decodable { let seed: UInt64, week, fixture: Int, home, away: GameClub }
struct Outcome: Codable {
    var snaps=0, pressures=0, sacks=0, guards=0, centers=0, tackles=0, left=0, right=0
    var pressureLeft=0, pressureRight=0, farFirst=0, yards=0
}
struct Experiment: Codable {
    var actual=Outcome(), exchanged=Outcome(), explanations=[String]()
    var nearestRank=[String:Int]()
}
func duel(_ blocker: Athlete, _ rusher: Athlete) -> ProtectionDuel {
    let defender = rusher.skills
    return ProtectionDuel(lane: .edge, blocker:blocker, rusher:rusher,
        protection:blocker.skills.edgeProtection(width:rusher.style.vertical, speedAdvantage:defender.speed - defender.power),
        rush:defender.technique * 0.53 + defender.speed * 0.47)
}
func record(_ p:PassEvidence, _ m:PassMatchup, leftID:Int, state:inout Outcome) -> (Athlete,Athlete)? {
    state.snaps += 1
    if p.result == .caught { state.yards += p.yards }
    if p.result == .sacked { state.sacks += 1 }
    guard p.pressured else {return nil}
    state.pressures += 1
    let first:ProtectionDuel
    let edges=m.edgeFront!, inside=m.interiorFront!
    if p.rushLane == .edge {
        first = p.otherEdge!.rusherID == edges.near.rusher.id ? edges.far:edges.near
        if first.blocker.id == leftID {state.pressureLeft += 1} else {state.pressureRight += 1}
        if first.rusher.id == edges.far.rusher.id {state.farFirst += 1}
    } else { first = p.otherInterior!.rusherID == inside.near.rusher.id ? inside.far:inside.near }
    if p.sackTiming == .beforeFirstRelease {
        if p.rushLane == .edge {
            state.tackles += 1
            if first.blocker.id == leftID {state.left += 1} else {state.right += 1}
        } else if first.blocker.position == .c { state.centers += 1 } else {state.guards += 1}
        return (first.blocker,first.rusher)
    }
    return nil
}
let folder=URL(fileURLWithPath:CommandLine.arguments[1])
let inputs=try FileManager.default.contentsOfDirectory(at:folder,includingPropertiesForKeys:nil)
    .filter{$0.lastPathComponent.contains("-match-") && $0.pathExtension=="json"}.sorted{$0.lastPathComponent<$1.lastPathComponent}
var output=Experiment()
for url in inputs {
    let f=try JSONDecoder().decode(Fixture.self,from:Data(contentsOf:url))
    var game=try FootballGame(home:f.home,away:f.away,seed:f.seed)
    var calls=[Int:(PassMatchup,UInt64)]()
    game.observePass={ _,id,m,seed in calls[id]=(m,seed) }
    let book=game.finish()
    for e in book.events where e.quarter <= 4 {
        guard let p=e.pass, e.spike != true, let (m,seed)=calls[e.id], let edges=m.edgeFront,
              m.interiorFront != nil, m.blitz == nil, m.holdsOutlet == false, let rush=m.rushPersonnel else {continue}
        let left=e.offensiveUnit[2], right=e.offensiveUnit[6]
        let lt=edges.near.blocker.id==left ? edges.near:edges.far
        let rt=edges.near.blocker.id==right ? edges.near:edges.far
        if lt.blocker.grade>rt.blocker.grade {output.nearestRank["stronger LT",default:0]+=1}
        if lt.rush<rt.rush {output.nearestRank["stronger end faces RT",default:0]+=1}
        if lt.blocker.grade>rt.blocker.grade && lt.rush<rt.rush {output.nearestRank["both",default:0]+=1}
        let actual = record(p,m,leftID:left,state:&output.actual)
        precondition(actual?.0.id==e.sackAllowedBy)
        let switched=EdgePassFront(near:duel(edges.near.blocker,edges.far.rusher),
                                   far:duel(edges.far.blocker,edges.near.rusher))
        var swap=m
        swap.edgeFront=switched
        swap.protection=switched.near.protection - (edges.near.protection - m.protection)
        swap.rush=switched.near.rush
        swap.edgeWidth=switched.near.rusher.style.vertical
        swap.rushPersonnel=(switched.near.rusher,rush.inside)
        let alternative=Passing.resolve(swap,seed:seed)
        let changed=record(alternative,swap,leftID:left,state:&output.exchanged)
        if output.explanations.count<6,let old=actual,let new=changed, old.0.id != new.0.id,
           old.1.id==new.1.id {
            output.explanations.append("Fixture \(f.fixture), week \(f.week), play \(e.id), \(m.quarterback.name), \(old.1.name) was charged to \(old.0.name) then \(new.0.name) after the ends exchanged sides, seed \(seed).")
        }
    }
}
let encoder=JSONEncoder();encoder.outputFormatting=[.sortedKeys]
print(String(decoding:try encoder.encode(output),as:UTF8.self))
