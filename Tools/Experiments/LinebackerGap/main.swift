import Foundation
import PersonnelCore

// Read optional film through Codable so this same observer can run against the original library.
struct Evidence: Decodable {
    struct Climb: Decodable { let blockerID, linebackerID: Int; let blockerSealed: Bool }
    let climbingBlock: Climb?
    let fitTrack: String?
}
struct GameStudy: Codable {
    let seed: UInt64
    var games = 0, points = 0
    var counts = [String:Int](), lossCredited = [String:Int]()
    var examples = [String:String]()
    mutating func add(_ key: String, _ value: Int = 1) { counts[key, default: 0] += value }
}
let args = CommandLine.arguments.dropFirst().compactMap(UInt64.init)
precondition(!args.isEmpty)
let encoder = JSONEncoder(), decoder = JSONDecoder()
var reports = [GameStudy]()
for seed in args {
    var league = Career(seed: seed)
    try league.acceptJob(league.openings[0])
    var study = GameStudy(seed: seed), byBack = [Int:Int]()
    for fixture in league.schedule where fixture.week <= 18 {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        func name(_ id: Int) -> String { people[id]?.name ?? String(id) }
        var game = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        let book = game.finish()
        study.games += 1
        study.points += book.homePoints + book.awayPoints
        var losses = [Int:Int]()
        for p in book.events {
            if [.run,.scramble].contains(p.kind), p.yards < 0, let id = p.tackle?.playerID {
                losses[id, default: 0] += 1
            }
            guard [.run,.fumble].contains(p.kind), let id = p.carrierID, people[id]?.position == .rb,
                  let read = p.runRead else { continue }
            study.add("back carries"); study.add("back yards", p.yards); byBack[id, default: 0] += p.yards
            if p.yards >= 20 { study.add("20+") }
            if p.yards >= 40 { study.add("40+") }
            if p.scoringTeam == p.offenseID, p.points >= 6 { study.add("back touchdowns") }
            if p.kind == .fumble { study.add("back fumbles") }
            guard p.readOption == nil, p.shortYardage == nil, p.kind == .run else { continue }
            if let stop = p.tackle?.playerID, p.yards < 0, let pos = people[stop]?.position {
                study.lossCredited[pos.rawValue, default: 0] += 1
            }
            if read.firstContact?.escaped == true { study.add("escaped ordinary first contact") }
            guard read.lane == .penetration else { continue }
            study.add("early ordinary carries")
            if let hit = read.firstContact, let pos = people[hit.defenderID]?.position {
                study.add("early first contact " + pos.rawValue)
            } else { study.add("early unassigned") }
            if let stop = p.tackle?.playerID, p.yards < 0, let pos = people[stop]?.position {
                study.add("early loss " + pos.rawValue)
            }
            let evidence = try decoder.decode(Evidence.self, from: encoder.encode(read))
            if let c = evidence.climbingBlock {
                precondition(p.offensiveUnit.contains(c.blockerID) && p.defensiveUnit.contains(c.linebackerID))
                let result = c.blockerSealed ? "sealed" : "cleared"
                study.add(result)
                if !c.blockerSealed {
                    precondition(read.firstContact?.defenderID == c.linebackerID)
                    study.add("cleared " + (evidence.fitTrack ?? "?"))
                    if p.tackle?.playerID == c.linebackerID, p.yards < 0 { study.add("cleared and credited loss") }
                    if read.firstContact?.escaped == true { study.add("cleared and missed") }
                }
                let outcome = c.blockerSealed ? "sealed" : read.firstContact?.escaped == true ? "broken" : p.yards < 0 ? "loss" : "recovered"
                let key = outcome + " " + (evidence.fitTrack ?? "front")
                if study.examples[key] == nil {
                    let spot = read.firstContact?.yardsFromLine.map(String.init) ?? "unknown"
                    let box = book.players[c.linebackerID]?.lossTackles?.rushes ?? 0
                    study.examples[key] = "fixture \(fixture.id) play \(p.id), \(name(id)) vs \(name(c.linebackerID)), climb \(name(c.blockerID)), first \(spot), gain \(p.yards), primary \(p.tackle.map { name($0.playerID) } ?? "none"), game rush TFL \(box)"
                }
            }
        }
        for (id, line) in book.players { precondition((line.lossTackles?.rushes ?? 0) == losses[id, default: 0]) }
    }
    study.add("top back rushing yards", byBack.values.max() ?? 0)
    reports.append(study)
}
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(reports))
