import Foundation

struct Match: Decodable { let home,away:GameClub;let seed:UInt64;let fixture,week:Int }
struct Totals: Codable {
    var drops=0, pressured=0, sacks=0, charges=0, secondary=0, scrambles=0, attempts=0, yards=0, passTD=0
    var farFirst=0, farAdditional=0, oppositeEdgePair=0, eligible=0, noExtra=0, beforeQuarter=0, firstSwitched=0
    var actualTwoEnds=0, timedThrows=0
    var edgeGap=[Double](),farAt=[Double](),firstEdge=0;var snapToThrow=0.0, pressureTime=0.0, actionTime=0.0
    mutating func add(_ p:PassEvidence, eligible e:Bool, baseline:PassEvidence?, isFar:Bool,
                      extra:[RushPressure], near:Int?, far:Int?, first:Int?) {
        drops += 1
        if e { eligible += 1 }
        if p.pressured { pressured += 1; pressureTime += p.pressureTime; if isFar { farFirst += 1 } }
        if p.result == .sacked { sacks += 1 }
        if p.result == .scrambled { scrambles += 1 }
        if p.result == .caught { yards += p.yards }
        if [.caught,.incomplete,.intercepted,.thrownAway].contains(p.result) { attempts += 1 }
        if p.target != nil { timedThrows += 1; snapToThrow += p.actionTime }
        actionTime += p.actionTime
        secondary += extra.count
        if let far, extra.contains(where:{$0.rusherID==far}) { farAdditional += 1 }
        if let near,let far,p.pressured {
            let ids=Set(extra.map(\.rusherID)+[first].compactMap{$0})
            if ids.contains(near) && ids.contains(far) {
                oppositeEdgePair+=1
                if let times=p.edgeTiming { edgeGap.append(abs(times[0]-times[1])) }
            }
            if first == near || first == far {firstEdge+=1}
            if ids.contains(near) || ids.contains(far) {actualTwoEnds+=1}
        }
        if let b=baseline {
            if !b.pressured && p.pressured {noExtra+=1}
            if p.pressureTime+0.25 < b.pressureTime {beforeQuarter+=1}
        }
    }
}
struct Result:Codable {var total=Totals(), groups=[String:Totals](), fixed=[String:Totals](),points=0, rushYards=0, totalGames=0, examples=[String:String](),positions=[String:Double](), doubleDigit=0}
let path=URL(fileURLWithPath:CommandLine.arguments[1]),trial=CommandLine.arguments[2]
let matches=try FileManager.default.contentsOfDirectory(at:path,includingPropertiesForKeys:nil).filter{$0.lastPathComponent.contains("-match-")}.map{try JSONDecoder().decode(Match.self,from:Data(contentsOf:$0))}.sorted{$0.fixture<$1.fixture}
var result=Result(),sacks=[Int:Double]()
func first(_ m:PassMatchup,_ p:PassEvidence)->Int? {
    if p.blitz?.arrivedFirst == true{return m.blitz?.rusher.id}
    if p.rushLane == .interior{return m.rushPersonnel?.inside.id}
    return p.farEdgeWon==true ? m.oppositeTackle?.rusher.id : m.rushPersonnel?.edge.id
}
let calendar = CommandLine.arguments.count>3 ? Int(CommandLine.arguments[3])! : 0
for match in matches {
    EdgeFieldTrial.mode=trial=="fixed" ? "off":trial
    var game=try FootballGame(home:match.home,away:match.away,seed:match.seed ^ (UInt64(calendar) &* 0x379db8c6ab2f03b5))
    var calls=[Int:(PassMatchup,UInt64)]()
    game.observePass={_,i,m,s in calls[i]=(m,s)}
    let box=game.finish()
    result.totalGames+=1;result.points+=box.homePoints+box.awayPoints
    let players=Dictionary(uniqueKeysWithValues:(match.home.players+match.away.players).map{($0.id,$0)})
    var expected=[Int:Int](),charges=[Int:Int](),opps=[Int:Int](),working=[Int:Int]()
    for e in box.events {
        guard let p=e.pass,let (m,seed)=calls[e.id] else {continue}
        let near=m.rushPersonnel?.edge.id,far=m.oppositeTackle?.rusher.id,em=far != nil
        let f=first(m,p);precondition(f==e.rusherID)
        let ex=e.additionalPressureParticipants
        if let b=e.sackAllowedBy {charges[b,default:0]+=1;result.total.charges+=1}
        if p.pressured, let f{expected[f,default:0]+=1}
        for mk in ex {
            precondition(e.defensiveUnit.contains(mk.rusherID) && mk.rusherID != f && mk.arrival>=p.pressureTime && mk.arrival<=p.actionTime)
            expected[mk.rusherID,default:0]+=1
        }
        if let o=p.oppositeEdge, let far, let near,let t=m.oppositeTackle?.blocker.id {
            let pairs=[(e.rusherID,e.blockerID),(p.otherRush?.rusherID,p.otherRush?.blockerID),(o.rusherID,o.blockerID)]
            precondition(pairs.contains{$0.0==far && $0.1==t} && Set(pairs.compactMap{$0.0}).count==3)
            precondition(e.defensiveUnit.contains(near) && e.defensiveUnit.contains(far) && e.offensiveUnit.contains(t))
            for d in pairs.compactMap({$0.0}){opps[d,default:0]+=1}
        }
        result.total.add(p,eligible:em,baseline:nil,isFar:f==far && far != nil,extra:ex,near:near,far:far,first:f)
        let key=em ? (e.personnel?.twoTightEnds == true ? "five protect, 12":"five protect, 11") + (e.personnel?.nickel == true ? ", nickel":", base"):"screen/blitz/help"
        result.groups[key,default:Totals()].add(p,eligible:em,baseline:nil,isFar:f==far && far != nil,extra:ex,near:near,far:far,first:f)
        if em {
            let end=p.actionTime < 2.1 ? "<2.1s" : (p.actionTime < 2.6 ? "2.1–2.5s" : (p.actionTime < 3.1 ? "2.6–3.0s" : "3.1s+"))
            result.groups[end,default:Totals()].add(p,eligible:em,baseline:nil,isFar:f==far,extra:ex,near:near,far:far,first:f)
        }
        if trial=="fixed",em {
            for mode in ["off","1.6"] {
                EdgeFieldTrial.mode=mode
                let v=Passing.resolve(m,seed:seed),who=first(m,v),also=v.additionalPressures ?? []
                result.fixed[mode,default:Totals()].add(v,eligible:true,baseline:p,isFar:who==far,extra:also,near:near,far:far,first:who)
                if p.pressured && v.pressured && who != e.rusherID{result.fixed[mode,default:Totals()].firstSwitched+=1}
                if v.pressured && who==far && mode=="1.6",let far,let t=m.oppositeTackle?.blocker.id,let qb=e.passerID {
                    let k=e.personnel?.twoTightEnds == true ? "heavy":"three wide"
                    if result.examples[k]==nil {result.examples[k]="Week \(match.week), fixture \(match.fixture), Q\(e.quarter) \(e.seconds)s, \(e.down)&\(e.toGo). \(players[far]!.name) vs \(players[t]!.name) reached \(players[qb]!.name) at \(v.pressureTime)s. \(v.result.rawValue) at \(v.actionTime)s; control \(p.result.rawValue) at \(p.actionTime)s, first \(players[e.rusherID!]!.name)."}
                }
            }
            EdgeFieldTrial.mode="off"
        }
    }
    for (id,line) in box.players {
        precondition(line.pressures==expected[id,default:0] && (line.sacksAllowed ?? 0)==charges[id,default:0])
        precondition((line.film?.rushOpportunities ?? 0)>=opps[id,default:0])
        sacks[id,default:0]+=Double(line.defensiveSacks);result.positions[players[id]!.position.rawValue,default:0]+=Double(line.defensiveSacks)
        result.rushYards+=line.rushYards;result.total.passTD+=line.passTD
    }
}
result.doubleDigit=sacks.values.filter{$0>=10}.count
print(String(decoding:try JSONEncoder().encode(result),as:UTF8.self))
