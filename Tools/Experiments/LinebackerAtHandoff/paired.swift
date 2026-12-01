import Foundation
import PersonnelCore

// Write each finalized play in order so the first different result in a fixture
// always has two identical game histories behind it.
print("fixture\tweek\tid\tq\tseconds\toffense\tdown\ttoGo\tspot\tkind\tyards\tpoints\tscorer\trunner\tfirst\tposition\tcontact\tescaped\tordinary\tstop\tassist\tfumble\tside\tread")
let seed = UInt64(CommandLine.arguments[1])!
var league = Career(seed: seed)
try league.acceptJob(league.openings[0])
for fixture in league.schedule where fixture.week <= 18 {
    let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
    let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
    var sim = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
    let book = sim.finish()
    func name(_ id: Int?) -> String {
        guard let id, let player = people[id] else { return "" }
        return "\(player.name) #\(id)"
    }
    var lines = ""
    for p in book.events {
        let hit = p.runRead?.firstContact
        let person = hit.flatMap { people[$0.defenderID] }
        let ordinary = p.shortYardage == nil && p.readOption == nil && p.runRead != nil
        let state = [fixture.id,fixture.week,p.id,p.quarter,p.seconds,p.offenseID,p.down,p.toGo,p.spot]
        let outcome = [p.kind.rawValue,String(p.yards),String(p.points),p.scoringTeam.map(String.init) ?? "",
                       name(p.carrierID),name(hit?.defenderID),person?.position.rawValue ?? "",
                       hit?.yardsFromLine.map(String.init) ?? "",hit.map { String($0.escaped) } ?? "",
                       String(ordinary),name(p.tackle?.playerID),name(p.tackle?.assistID),String(p.kind == .fumble),
                       p.offenseID == home.id ? home.name : away.name,p.runRead?.decision ?? ""]
        lines += (state.map(String.init) + outcome).joined(separator: "\t") + "\n"
    }
    print(lines,terminator: "")
}
