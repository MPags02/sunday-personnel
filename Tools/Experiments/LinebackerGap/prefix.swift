import Foundation
import PersonnelCore

// Preserve field order and numeric event evidence for the first changed snap after identical histories.
let seed = UInt64(CommandLine.arguments[1])!
var league = Career(seed: seed)
try league.acceptJob(league.openings[0])
let enc = JSONEncoder()
print("fixture\tplay\tphysical\toffense\tweek\trunner\tgain\tkind\tfront\tfirst\tdepth\tescaped\ttrack\tclimber\tlinebacker\tsealed\tcontact\tfinish")
for f in league.schedule where f.week <= 18 {
    let home = league.weeklyPlan(for: f.home, against: f.away).team
    let away = league.weeklyPlan(for: f.away, against: f.home).team
    let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
    func name(_ id: Int?) -> String { id.flatMap { people[$0]?.name } ?? "" }
    var sim = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(f.id))
    let book = sim.finish()
    var rows = ""
    for p in book.events {
        var play = try JSONSerialization.jsonObject(with: enc.encode(p)) as! [String:Any]
        var read = play["runRead"] as? [String:Any]
        let climb = read?.removeValue(forKey: "climbingBlock") as? [String:Any]
        play["runRead"] = read
        let stable = try JSONSerialization.data(withJSONObject: play, options: [.sortedKeys])
        let hash = stable.reduce(UInt64(14_695_981_039_346_656_037)) { ($0 ^ UInt64($1)) &* 1_099_511_628_211 }
        let hit = p.runRead?.firstContact
        let impact = read?["firstContact"] as? [String:Any]
        let front = impact?["block"] as? [String:Any]
        let physical = [String(f.id), String(p.id), String(hash), String(p.offenseID), String(f.week),
                        name(p.carrierID), String(p.yards), p.kind.rawValue]
        let before = [front?["beatenAtExchange"].map { String(describing: $0) } ?? "", name(hit?.defenderID),
                      hit?.yardsFromLine.map(String.init) ?? "", hit.map { String($0.escaped) } ?? "",
                      read?["fitTrack"] as? String ?? ""]
        let after = [name(climb?["blockerID"] as? Int), name(climb?["linebackerID"] as? Int),
                     (climb?["blockerSealed"] as? Bool).map { String($0) } ?? "",
                     (climb?["contactTenths"] as? Int).map(String.init) ?? "", name(p.tackle?.playerID)]
        rows += (physical + before + after).joined(separator: "\t") + "\n"
    }
    print(rows, terminator: "")
}
