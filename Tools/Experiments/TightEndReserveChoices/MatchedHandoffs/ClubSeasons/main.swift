import Foundation
@testable import PersonnelCore

struct Job: Codable { let club: String, seed: UInt64, interview: Int }
struct RecordedBlock: Decodable { let blockerID, defenderID: Int }
struct RecordedFront: Decodable { let perimeterBlock: RecordedBlock? }
struct Season: Codable {
    let job: Job
    var games = 0, carries = 0, yards = 0, firstDowns = 0, touchdowns = 0
    var otherCarries = 0, otherYards = 0, pointsFor = 0, pointsAgainst = 0
    var namedBlocks = [String:Int]()
}
let jobs = try JSONDecoder().decode([Job].self, from: Data(contentsOf: URL(fileURLWithPath: CommandLine.arguments[1])))
var seasons = [Season]()
for job in jobs {
    var career = Career(seed: job.seed)
    let home = career.openings[job.interview - 1]
    try career.acceptJob(home)
    precondition(career.clubs[home].name == job.club)
    var result = Season(job: job)
    while career.week <= 18 {
        let scheduled = career.schedule.contains { $0.week == career.week && $0.includes(home) }
        try career.advanceWeek()
        guard scheduled, let game = career.latestGame else { continue }
        let names = Dictionary(uniqueKeysWithValues: career.clubs.flatMap { $0.players }.map { ($0.id,$0.name) })
        result.games += 1
        result.pointsFor += game.homeID == home ? game.homePoints : game.awayPoints
        result.pointsAgainst += game.homeID == home ? game.awayPoints : game.homePoints
        for play in game.events where play.offenseID == home && play.quarter <= 4 && play.runRead != nil && play.readOption?.kept != true {
            guard play.personnel?.twoTightEnds == true, let front = play.shortYardage, front.track == .outside, play.readOption == nil else {
                result.otherCarries += 1
                result.otherYards += play.yards
                continue
            }
            result.carries += 1
            result.yards += play.yards
            if play.yards >= play.toGo { result.firstDowns += 1 }
            if play.scoringTeam == home && play.points == 6 { result.touchdowns += 1 }
            let saved = try JSONDecoder().decode(RecordedFront.self, from: JSONEncoder().encode(front))
            if let block = saved.perimeterBlock {
                precondition(play.offensiveUnit.contains(block.blockerID) && play.defensiveUnit.contains(block.defenderID))
                precondition(block.blockerID != front.blockerID && block.defenderID != front.defenderID)
                let name = names[block.blockerID] ?? String(block.blockerID)
                result.namedBlocks[name,default:0] += 1
            }
        }
    }
    precondition(result.games == 17)
    seasons.append(result)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(seasons).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
