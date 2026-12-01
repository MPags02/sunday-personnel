import Foundation
import PersonnelCore

struct Tip: Codable {
    let tipperID, blockerID, tipDepth: Int
    let interceptorID, catchDepth: Int?
}
struct Read: Decodable { let frontDeflection: Tip? }
struct Study: Encodable {
    let seed: UInt64
    var counts=[String:Int](), examples=[String:String](), firstPlays=[Int:[Int]]()
    mutating func add(_ key: String, _ n: Int = 1) { counts[key,default:0] += n }
}
let encoder = JSONEncoder(), decoder = JSONDecoder()
var all = [Study]()
for arg in CommandLine.arguments.dropFirst() {
    let seed=UInt64(arg)!
    var c=Career(seed:seed), report=Study(seed:seed)
    try c.acceptJob(c.openings[0])
    for f in c.schedule where f.week <= 18 {
        let home=c.weeklyPlan(for:f.home,against:f.away).team, away=c.weeklyPlan(for:f.away,against:f.home).team
        let players=Dictionary(uniqueKeysWithValues:(home.players+away.players).map { ($0.id,$0) })
        var game=try FootballGame(home:home,away:away,seed:seed * 5141 + UInt64(f.id))
        let book=game.finish()
        report.add("games"); report.add("points",book.homePoints+book.awayPoints)
        var breakups=[Int:Int](), interceptions=[Int:Int]()
        for (index,p) in book.events.enumerated() {
            guard let pass=p.pass else { continue }
            if p.kind == .sack { report.add("sacks"); continue }
            if pass.pressured { report.add("pressured dropbacks") }
            guard [.completion,.incompletion,.interception].contains(p.kind), p.spike != true else { continue }
            report.add("attempts")
            if p.kind == .completion { report.add("completed") }
            if let credit=pass.breakupByID, p.kind == .incompletion { breakups[credit,default:0] += 1 }
            if p.kind == .interception, let who=p.defenderID {
                interceptions[who,default:0] += 1
                report.add("interceptions"); report.add("all interceptions / "+players[who]!.position.rawValue)
            }
            guard p.kind != .completion, let contact=try decoder.decode(Read.self,from:encoder.encode(pass)).frontDeflection else { continue }
            let actor=players[contact.tipperID]!, blocker=players[contact.blockerID]!
            precondition(p.defensiveUnit.contains(actor.id) && p.offensiveUnit.contains(blocker.id))
            report.add("tips"); report.add("tipper position / "+actor.position.rawValue)
            report.add("tip depth / "+String(contact.tipDepth)); report.add("blocker / "+blocker.position.rawValue)
            report.add(pass.pressured ? "tip under pressure" : "tip without pressure")
            if let first = p.firstReadID, report.firstPlays[f.id] == nil {
                report.firstPlays[f.id]=[p.id,p.quarter,p.seconds,p.spot,p.down,p.toGo,p.passerID!,first,p.targetID!,actor.id]
            }
            var outcome="incomplete"
            if let catchID=contact.interceptorID, let depth=contact.catchDepth {
                let returnedBy=players[catchID]!
                precondition(p.kind == .interception && p.defenderID == catchID && p.defensiveUnit.contains(catchID))
                if catchID != actor.id { breakups[actor.id,default:0] += 1 }
                outcome=catchID == actor.id ? "same rusher caught" : "partner caught"
                let spot=min(100,max(0,p.spot + depth))
                if p.points > 0 {
                    precondition((p.returnYards ?? 0)==spot && p.scoringTeam != p.offenseID)
                } else if index+1 < book.events.count, book.events[index+1].quarter==p.quarter {
                    let next=book.events[index+1]
                    precondition(next.offenseID != p.offenseID && next.down==1)
                    precondition(next.spot == (spot==100 ? 20 : 100-spot + (p.returnYards ?? 0)))
                }
                report.add("catcher / "+returnedBy.position.rawValue)
                if depth != pass.targetAirYards { report.add("turnover at a different depth from the target") }
            } else {
                precondition(p.kind == .incompletion && pass.breakupByID==actor.id && p.returnerID==nil && p.returnYards==nil)
            }
            report.add(outcome)
            if report.examples[outcome] == nil {
                let name=contact.interceptorID.flatMap { players[$0]?.name } ?? "incomplete"
                report.examples[outcome]="Game \(f.id) play \(p.id), \(actor.name) vs \(blocker.name), QB \(players[p.passerID!]!.name), tip \(contact.tipDepth), target \(pass.targetAirYards!), catch \(String(describing:contact.catchDepth)) \(name)"
            }
        }
        for (id,line) in book.players {
            precondition((line.passBreakups ?? 0)==breakups[id,default:0])
            precondition((line.interceptionsMade ?? 0)==interceptions[id,default:0])
        }
    }
    all.append(report)
}
encoder.outputFormatting=[.prettyPrinted,.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(all))
