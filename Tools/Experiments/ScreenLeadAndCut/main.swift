import Foundation
@testable import PersonnelCore
struct Filed: Decodable {let home,away:GameClub;let seed:UInt64}
struct Hit {let player:Athlete;let yards:Int;let at:Double;let job:String;let helped:Bool;let changed:Bool}
func earlier(_ matchup:PassMatchup, event:PlayEvent, evidence:PassEvidence, draw:UInt64, roster:[Int:Athlete], frontEnabled: Bool)->Hit? {
    guard let call=matchup.screen,let alignment=call.alignment,let lanes=matchup.catchSupport,let air=evidence.targetAirYards,
          let marker=matchup.duties?.short,let slot=event.defensiveUnit.firstIndex(of:marker.id),evidence.result == .caught else{return nil}
    let receiver=matchup.receiver;let baseline=Double(evidence.yards-air)
    guard baseline>1 && event.kind == .completion, event.points==0,event.ranOutOfBounds != true,event.tackle?.assistID==nil,event.tackle != nil else {return nil}
    let geometry=ThrowGeometry.pocket(airYards:air,alignment:matchup.primaryAlignment ?? .attached,releaseTime:evidence.actionTime,seed:draw)
    let side=alignment.left ? -1.0:1.0, width=geometry.lateralDistance * side
    let flight=geometry.length/max(17,24.3+(matchup.quarterback.skills.power-65)*0.035)
    var rand=RandomSource(seed:draw ^ 0xb15e809d35e12f83)
    // Release landmarks use the actual slot and pass side. In press the marker can follow the motion; in zone he holds depth.
    let markerSide:Double=([4,7,9].contains(slot) ? -1.0:1.0)
    let split=slot>=9 ? 7.0:slot>=7 ? 14.5:slot==6 ? 2.3:5.3
    var markerWidth=markerSide*(split+(rand.unit()-0.5)*5)
    let startingY=(slot>=9 ? 9.0:slot>=7 ? 5.7:3.9)+(rand.unit()-0.5)*5
    let seen=max(0,min(1.4,evidence.actionTime - 1.15 + (marker.skills.awareness-65)*0.013))
    let moving=(matchup.shell == .press ? 2.5:1.5)*seen
    let toward=width>markerWidth ? 1.0:-1.0
    markerWidth+=toward*moving*seen*0.5
    var bodies=lanes.pursuers.map{($0,"hook")}
    bodies.append((ReceptionPursuer(defender:marker,width:markerWidth,depth:startingY-0.6*seen,lateralSpeed:toward*moving,depthSpeed:-seen),"mark"))
    guard let block=evidence.screenBlock else{return nil}
    let backfield=call.kind != .perimeter
    if !block.sealed {
        let force=call.force
        let forceGap=(backfield ? 6.0:2.2)+rand.unit()*(backfield ? 8.0:5.5)
        // At the catch a force player has to clear the actual escort before closing.
        let forceWidth=width+side*(rand.unit()*5-2)
        bodies.append((ReceptionPursuer(defender:force,width:forceWidth,depth:Double(air)+forceGap,
                           lateralSpeed:0,depthSpeed:-1.3),"force"))
    }
    let supportSide=alignment.pursuitWide ? -side:side
    let highWidth=supportSide*(4.5+rand.unit()*8)
    let highDepth=7.0+rand.unit()*9.0
    bodies.append((ReceptionPursuer(defender:call.pursuit,width:highWidth,depth:highDepth,
                         lateralSpeed:width>highWidth ? 1.0:-1.0,depthSpeed:-1.5,fromHigh:true),"safety"))
    var centerTransferred=false
    if frontEnabled,let escort=event.offensiveUnit.firstIndex(of:call.blocker.id),let opposing=[2:3,3:2,5:1,6:0][escort],
       let freed=roster[event.defensiveUnit[opposing]],freed.id != matchup.rushPersonnel?.edge.id,freed.id != matchup.rushPersonnel?.inside.id {
        let honorInside=(evidence.otherRush?.blockerID==event.offensiveUnit[4]) || event.blockerID==event.offensiveUnit[4]
        let center=roster[event.offensiveUnit[4]]!
        let handoff=0.75+(center.skills.awareness-freed.skills.awareness)*0.009
        // The center cannot replace a guard while occupied by the other live interior duel.
        let takenOver = !honorInside && rand.unit()<min(0.9,max(0.12,handoff))
        centerTransferred=takenOver
        if !takenOver {
        let left=escort<=3,s=left ? -1.0:1.0
        let initial=s*((escort==2 || escort==6) ? 5.6:2.0)
        // The defender may read the pull and retrace, or run toward the apparent open pocket.
        let chance=max(0.15,min(0.85,0.53+(freed.skills.awareness-call.blocker.skills.technique)*0.012))
        let read=rand.unit()<chance, beat=max(0,min(1.2,evidence.actionTime-(1.0+rand.unit()*0.55)))
        let toward=width>initial ? 1.0:-1.0
        let chasing=read ? beat:0
        let width=initial+toward*1.8*chasing*chasing
        let depth=read ? -0.9:-0.9-2.0*beat*beat
        bodies.append((ReceptionPursuer(defender:freed,width:width,depth:depth,lateralSpeed:toward*3.6*chasing,depthSpeed:read ? 0.5:-3*beat),"released front"))
    }
        }
    let baseStart=(call.kind == .tightEnd ? 1.9:1.4)
    let startSpeed=baseStart+(rand.unit()-0.5)*1.7
    let a=2.9+(receiver.skills.speed-65)*0.024
    let lateral=(call.kind == .perimeter ? 1.8:3)+(rand.unit()-0.5)*2.0
    // A second player must actually be free and reach an opponent in the runner's path.
    // The center is ineligible when he took over the released lineman's rush responsibility.
    let reserved=Set([event.blockerID,evidence.otherRush?.blockerID,matchup.blitz?.blocker?.id,call.blocker.id,receiver.id,matchup.outlet.id,matchup.secondRoute?.receiver.id].compactMap{$0})
    var screenBlock:(blocker:Athlete,opponent:Athlete,until:Double)?
    var firstArrival=Double.infinity
    for escortSlot in [4,7,8,9,10] where escortSlot != 4 || !centerTransferred {
        guard let escort=roster[event.offensiveUnit[escortSlot]],!reserved.contains(escort.id) else{continue}
        let split:Double = escortSlot==4 ? 0:escort.position == .te ? 5.2:escortSlot<9 ? 17.0:9.0
        let escortX=(escortSlot==7 || escortSlot==9 ? -1.0:1.0)*split
        let escortY=escortSlot==4 ? -0.5:0
        let start=escortSlot==4 ? 0.70:0.18
        let moving=max(0,evidence.actionTime+flight - start)
        let speed=4.0+(escort.skills.speed-65)*0.025
        for (path,job) in bodies where job != "force" {
            let meetY=path.depth+path.depthSpeed*min(0.4,flight)
            let meetX=path.width+path.lateralSpeed*min(0.4,flight)
            guard meetY>=Double(air)-1.0,meetY<Double(air)+11.0,abs(meetX-width)<8 else{continue}
            let gap=hypot(escortX-meetX,escortY-meetY)
            let arrival=max(0.18, 0.45+gap/speed)
            guard arrival<moving+0.65, arrival<firstArrival else{continue}
            firstArrival=arrival
            let edge=(escort.skills.technique+escort.skills.power-path.defender.skills.technique-path.defender.skills.power)/2
            let duration=max(0.2,min(1.8,0.8+edge*0.02+(rand.unit()-0.5)*1.1))
            screenBlock=(escort,path.defender,arrival-moving+duration)
        }
    }
    if let screenBlock,screenBlock.until<=0 { firstArrival = .infinity }
    // The assigned marker's coverage can leave him on the wrong hip of the receiver.
    // The receiver moves away from a clear close opponent, with a genuine choice to cut inside.
    let unoccupied=bodies.filter{ $0.0.defender.id != screenBlock?.opponent.id || (screenBlock?.until ?? 0)<0.30 }
    let nearest=unoccupied.min{ left,right in
        left.0.distanceAtArrival(width:width,depth:Double(air),flight:left.1=="force" ? 0:flight) <
            right.0.distanceAtArrival(width:width,depth:Double(air),flight:right.1=="force" ? 0:flight)
    }
    let dangerous=nearest.map{$0.0.distanceAtArrival(width:width,depth:Double(air),flight:$0.1=="force" ? 0:flight)<6} ?? false
    let underneath=nearest.map{($0.0.width-width)*side>0.5} ?? false
    let cutInside=dangerous && underneath && rand.unit()<max(0.3,min(0.9,0.70+(receiver.skills.awareness-65)*0.009))
    let across=cutInside ? -side:side
    // The filed stop includes the primary's travel through contact. Reserving the held portion prevents reassigning his tackle just before the whistle.
    let originalGrip=min(35.0,Double(matchup.yardsToGoal-air))
    var tried=Set<Int>(),t=0.0
    while t<3.75 {
        let gain=startSpeed*t+0.5*a*t*t
        if gain>=originalGrip {break}
        let y=Double(air)+gain,x=width+across*lateral*(1-exp(-t))
        for (path,job) in bodies where !tried.contains(path.defender.id) {
            let contactDelay=path.defender.id==screenBlock?.opponent.id ? max(0,screenBlock?.until ?? 0):0
            let approach = job=="force" ? t:flight+t
            guard t>=contactDelay else {continue}
            let distance=path.distanceAtArrival(width:x,depth:y,flight:max(0,approach-contactDelay))
            guard distance<=1.0 else{continue}
            tried.insert(path.defender.id)
            let skill=(path.defender.skills.technique+path.defender.skills.power-receiver.skills.technique-receiver.skills.power)/2
            let grip=max(0.35,min(0.95,0.80 + skill*0.009))
            guard rand.unit()<grip else{continue}
            let inertia=(startSpeed+a*t)*(0.34+rand.unit()*0.25)
            let end=Int((gain+max(0.15,inertia-skill*0.018)).rounded())
            return Hit(player:path.defender,yards:air+end,at:t,job:job,helped:(screenBlock?.until ?? 0)>0,changed:cutInside)
        }
        t+=0.1
    }
    return nil
}
let dir=URL(fileURLWithPath:CommandLine.arguments[1]);var tally=[String:Int](),yardChange=0,shown=0
var rows=[[String]]()
let seeds=try FileManager.default.contentsOfDirectory(atPath:dir.path).compactMap{ filename->String? in
    guard filename.hasSuffix("-1.plist") else{return nil}
    return String(filename.dropLast("-1.plist".count))
}.sorted()
for calendar in seeds {
for week in 1...18 {
    for (fx,f) in try PropertyListDecoder().decode([Filed].self,from:Data(contentsOf:dir.appendingPathComponent("\(calendar)-\(week).plist"))).enumerated(){
        let roster=Dictionary(uniqueKeysWithValues:(f.home.players+f.away.players).map{($0.id,$0)})
        var game=try FootballGame(home:f.home,away:f.away,seed:f.seed)
        var observed=[Int:(PassMatchup,UInt64)]()
        game.observePass={_,id,m,draw in if m.screen != nil{observed[id]=(m,draw)}}
        let b=game.finish()
        for e in b.events where e.kind == .completion && e.pass?.screen != nil {
            guard let (m,seed)=observed[e.id],let pass=e.pass else{continue}
            if e.ranOutOfBounds != true && e.points==0 && e.tackle != nil && (pass.targetAirYards ?? 0)<0 {tally["named negative",default:0]+=1}
            let change=earlier(m,event:e,evidence:pass,draw:seed,roster:roster,frontEnabled:true)
            if e.ranOutOfBounds != true,e.points==0,let air=pass.targetAirYards,air<0 {
                rows.append([String(calendar),String(f.seed),String(e.id),m.receiver.position.rawValue,pass.screen!.rawValue,String(air),String(e.yards),String(change?.yards ?? e.yards),e.tackle.flatMap{roster[$0.playerID]?.position.rawValue} ?? "",change?.player.position.rawValue ?? e.tackle.flatMap{roster[$0.playerID]?.position.rawValue} ?? "",change?.job ?? "",String(change?.helped ?? false),String(change?.changed ?? false)])
            }
            guard let x=change else{continue}
            if (pass.targetAirYards ?? 0)<0 {tally["new first negative",default:0]+=1}
            if x.helped {tally["other escort physically engaged",default:0]+=1};if x.changed{tally["cut inside",default:0]+=1}
            if e.tackle?.playerID != x.player.id {tally["changed identity",default:0]+=1}
            tally[x.player.position.rawValue+" "+x.job,default:0]+=1
            tally[m.screen!.kind.rawValue,default:0]+=1; yardChange+=e.yards-x.yards
            if e.yards<x.yards{tally["longer",default:0]+=1};if e.yards>x.yards{tally["shorter",default:0]+=1}; if shown<5 {print("week",week,fx,e.id,m.receiver.name,x.job,x.player.name,e.yards,x.yards,"time",x.at);shown+=1}
        }
    }
}
}
print(tally.sorted{$0.key<$1.key},yardChange)
try (["seed,game,play,position,screen,air,oldGain,newGain,oldFirst,newFirst,job,escort,cut"]+rows.map{$0.joined(separator:",")}).joined(separator:"\n").write(toFile:CommandLine.arguments[2],atomically:true,encoding:.utf8)
