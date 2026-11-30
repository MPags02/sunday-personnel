// Matched incoming QB, protection, coverage, and seeded play. Requires the experimental two-inside source.
// Usage: observer <fixture-directory> [game-limit]. Each *-match-*.json contains seed, week, fixture, home and away.
import Foundation
@testable import PersonnelCore
struct Fixture: Decodable { let seed: UInt64, week: Int, fixture: Int, home, away: GameClub }
struct Controls: Codable {
 var total = 0, four = 0, five = 0, contacts = 0, fourContacts = 0, fiveContacts = 0
 var planned = 0, oldPressures = 0, unhelpedPressures = 0, aidedPressures = 0, earlierFar = 0, earlierNear = 0
 var helpChangedFirst = 0, oldSacks = 0, unhelpedSacks = 0, aidedSacks = 0
 var lates = 0, distinct = 0, sacksAllowed = 0, joinedRush = 0
 var arrival = [Double]()
 var examples = [String]()
}
let folder = URL(fileURLWithPath: CommandLine.arguments.count > 1 ? CommandLine.arguments[1] : ".")
let inputs = try FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys:nil).filter { $0.lastPathComponent.contains("-match-") && $0.pathExtension == "json" }.sorted{$0.lastPathComponent<$1.lastPathComponent}
var out=Controls()
let count = CommandLine.arguments.count > 2 ? Int(CommandLine.arguments[2]) ?? inputs.count : inputs.count
for url in inputs.prefix(count) {
 let f=try JSONDecoder().decode(Fixture.self,from:Data(contentsOf:url))
 var game=try FootballGame(home:f.home,away:f.away,seed:f.seed)
 game.observePass = { _,_,m,draw in
  guard let front=m.interiorFront else {return}
  let a=Passing.resolve(m,seed:draw)
  var no=m; no.interiorFront=InteriorPassFront(near:front.near,far:front.far,helper:nil,helpRusher:nil,helpArrival:0,nearWidth:front.nearWidth,farWidth:front.farWidth)
  let b=Passing.resolve(no,seed:draw); var old=m;old.interiorFront=nil;let o=Passing.resolve(old,seed:draw)
  out.total+=1;out.oldPressures+=o.pressured ? 1:0;out.unhelpedPressures+=b.pressured ? 1:0;out.aidedPressures+=a.pressured ? 1:0
  out.oldSacks+=o.result == .sacked ? 1:0;out.unhelpedSacks+=b.result == .sacked ? 1:0;out.aidedSacks+=a.result == .sacked ? 1:0
  if m.blitz == nil {out.four+=1} else {out.five+=1}
  if front.helpRusher != nil {out.planned+=1}
  if let h=a.interiorAssist {out.contacts+=1;out.arrival.append(h.arrival);if m.blitz==nil {out.fourContacts+=1}else{out.fiveContacts+=1}
   if h.arrival>a.decisionTime{out.lates+=1}
   if h.primaryID != h.helperID && h.helperID != h.rusherID {out.distinct+=1}
   if a.otherInterior?.rusherID != b.otherInterior?.rusherID {out.helpChangedFirst+=1
    if out.examples.count<8 {out.examples.append("Week \(f.week), fixture \(f.fixture), \(m.quarterback.name), \(front.helper?.name ?? "?") helped vs rusher \(h.rusherID) at \(h.arrival); near \(front.near.blocker.name) vs \(front.near.rusher.name), far \(front.far.blocker.name) vs \(front.far.rusher.name). Same seed \(draw) shifted inside winner. \(b.result)→\(a.result).")}
   }
  }
  if a.otherInterior?.rusherID == front.near.rusher.id {out.earlierFar+=1}else if a.otherInterior?.rusherID==front.far.rusher.id{out.earlierNear+=1}
 }
 let r=game.finish()
 for e in r.events where e.pass?.otherInterior != nil {
  if e.sackAllowedBy != nil {out.sacksAllowed+=1}
  if let old=e.pass?.otherInterior, e.additionalPressureParticipants.contains(where:{$0.rusherID==old.rusherID}) {out.joinedRush+=1}
 }
}
out.arrival.sort()
if !out.arrival.isEmpty { print("quartiles of physical assistance", out.arrival[out.arrival.count/4], out.arrival[out.arrival.count/2], out.arrival[3*out.arrival.count/4]) }
out.arrival=[]
print(String(decoding:try JSONEncoder().encode(out),as:UTF8.self))
