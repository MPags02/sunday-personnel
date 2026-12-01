// swiftc -O -I MODULES ObserveReturnWork.swift PersonnelCore.lib -o observe.exe
// observe.exe CAREER_DIRECTORY CAREER_ID [CALENDARS] [KICK_ID] [PUNT_ID]
// Compile with -DRETURN_DEPTH against the candidate to enable the two optional assignments.
import Foundation
@testable import PersonnelCore

struct Sample: Encodable {
    var returns = 0, yards = 0, touchdowns = 0, muffs = 0
    var positiveWork = 0, returned20 = 0, positiveWork20 = 0
    var nextEligible = 0, onNextUnit = 0, gameExits = 0
}

struct SnapWitness: Encodable {
    let week, play, yards: Int
    let seed: UInt64
    let player, opponent, job: String
    let before, after: Double
}

struct Audit: Encodable {
    var games = 0
    var samples = [String: Sample]()
    var fairCatches = [Int: Int]()
    var witnesses = [SnapWitness]()
    var initialSkills = [String: [String: Double]]()
}

func wear(_ game: FootballGame) -> [Int: Double] {
    // A read-only observer on the existing game state. Failing here means the storage changed.
    (Mirror(reflecting: game).children.first { $0.label == "wear" }!.value as! [Int: Double])
}

let args = CommandLine.arguments
let disk = CareerDisk(directory: URL(fileURLWithPath: args[1], isDirectory: true))
let career = try disk.load(UUID(uuidString: args[2])!)
let own = career.userClub!
let all = Dictionary(uniqueKeysWithValues: career.clubs.flatMap(\.players).map { ($0.id, $0) })
let calendar = career.schedule.filter { $0.week <= 18 && $0.includes(own) }
let repetitions = args.count > 3 ? Int(args[3])! : 8
var audit = Audit()
for id in [1510, 1610, 1612, 1643, 3027158] {
    guard let p = all[id] else { continue }
    audit.initialSkills[p.name] = ["speed": p.skills.speed, "hands": p.skills.hands,
                                  "power": p.skills.power, "awareness": p.skills.awareness, "stamina": p.skills.stamina]
}
for game in calendar {
    for rep in 0..<repetitions {
        let opponent = own == game.home ? game.away : game.home
        var team = career.weeklyPlan(for: own, against: opponent).team
        let rival = career.weeklyPlan(for: opponent, against: own).team
        #if RETURN_DEPTH
        team.kickReturnerID = args.count > 4 ? Int(args[4]) : nil
        team.puntReturnerID = args.count > 5 ? Int(args[5]) : nil
        #endif
        let seed = UInt64(111_428_000 + 100 * game.id + rep)
        var simulation = try FootballGame(home: game.home == own ? team : rival,
                                          away: game.away == own ? team : rival, seed: seed)
        var pending = [(id: Int, key: String)]()
        audit.games += 1
        while !simulation.record.final {
            let initial = wear(simulation)
            guard let play = simulation.advance() else { break }
            if play.personnel != nil {
                if play.offenseID == own {
                    for (id, key) in pending {
                        audit.samples[key]!.nextEligible += 1
                        if play.offensiveUnit.contains(id) { audit.samples[key]!.onNextUnit += 1 }
                    }
                }
                pending.removeAll()
            }
            let kick = play.kind == .kickoff && play.offenseID == own
            let punt = play.kind == .punt && play.puntChart?.receivingClub == own
            guard kick || punt else { continue }
            if let fair = play.puntFairCatch { audit.fairCatches[fair.receiverID, default: 0] += 1 }
            guard let id = play.returnerID, let yards = play.returnYards, let athlete = all[id] else { continue }
            let previous = initial[id, default: 0], after = wear(simulation)[id, default: 0]
            let job = kick ? "KR" : "PR"
            let key = "\(id) \(athlete.name) \(job)"
            var tally = audit.samples[key, default: Sample()]
            tally.returns += 1
            tally.yards += yards
            if play.puntChart?.muff != nil { tally.muffs += 1 }
            if play.points >= 6 && play.puntChart?.muff?.lost != true { tally.touchdowns += 1 }
            if play.injuredID == id { tally.gameExits += 1 }
            if after > previous { tally.positiveWork += 1 }
            if yards >= 20 {
                tally.returned20 += 1
                if after > previous { tally.positiveWork20 += 1 }
            }
            if yards >= 60 && audit.witnesses.count < 15 {
                audit.witnesses.append(SnapWitness(week: game.week, play: play.id, yards: yards, seed: seed,
                                                   player: athlete.name, opponent: rival.name, job: job, before: previous, after: after))
            }
            audit.samples[key] = tally
            if athlete.position != .cb && athlete.position != .s && play.points == 0 && play.injuredID != id {
                pending.append((id, key))
            }
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(audit))
