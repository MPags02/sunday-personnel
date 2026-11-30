import Foundation
@testable import PersonnelCore

// The same observer compiles against the shipped module, which predates SafetyKick.
struct Restart: Decodable { let kickingClub, kickerID: Int; let distance: Int?; let shortOfZone: Bool? }
struct Observation: Decodable { let safetyKick: Restart? }
struct Summary: Encodable {
    let schedule, fixture, play, quarter, scoringSeconds, offense, scoringClub: Int
    let score, next, outcome: String
    let nextQuarter, start, returnYards, afterSpot, afterClub: Int?
    let specialist, specialistPosition, returner: String?
}

let seasons = Int(CommandLine.arguments[1])!
var results: [Summary] = []
var total = 0
for calendar in 0..<seasons {
    let universe = UInt64(31628 + calendar * 113)
    let league = Career(seed: universe)
    let names = Dictionary(uniqueKeysWithValues: league.clubs.flatMap(\.players).map { ($0.id,$0.name) })
    let positions = Dictionary(uniqueKeysWithValues: league.clubs.flatMap(\.players).map { ($0.id,$0.position.rawValue) })
    for f in league.schedule {
        let seed = universe &* 0x9e3779b97f4a7c15 &+ UInt64(f.id)
        var game = try FootballGame(home: league.clubs[f.home], away: league.clubs[f.away], seed: seed)
        let book = game.finish()
        total += 1
        for (i,s) in book.events.enumerated() where s.points == 2 && s.scoringTeam != s.offenseID && s.kind != .fieldGoal {
            let kick = book.events.indices.contains(i+1) ? book.events[i+1] : nil
            let next = book.events.indices.contains(i+2) ? book.events[i+2] : nil
            let chart = try kick.flatMap { try JSONDecoder().decode(Observation.self, from: JSONEncoder().encode($0)).safetyKick }
            let name = chart.flatMap { names[$0.kickerID] }
            let outcome: String
            if let kick, chart != nil {
                if kick.onside != nil { outcome = "Onside" }
                else if chart?.shortOfZone == true { outcome = "Short" }
                else if kick.returnerID == nil { outcome = "Touchback" }
                else { outcome = kick.points >= 6 ? "Return touchdown" : "Return" }
                precondition(kick.kind == .kickoff && chart?.kickingClub == s.offenseID)
                if kick.onside == nil && kick.points == 0, let next, next.quarter == kick.quarter {
                    let at = kick.returnerID == nil ? (chart?.shortOfZone == true ? max(50,kick.spot) : 35) : kick.spot + kick.yards
                    precondition(next.spot == at && next.offenseID == s.scoringTeam)
                }
            } else {
                outcome = kick == nil ? "Final" : kick?.kind == .kickoff ? "Period kickoff" : "Scrimmage"
            }
            results.append(Summary(schedule: calendar, fixture: f.id, play: s.id, quarter: s.quarter,
                scoringSeconds: s.scoringSeconds ?? s.seconds, offense: s.offenseID, scoringClub: s.scoringTeam ?? -1,
                score: s.detail, next: kick?.detail ?? "Final", outcome: outcome, nextQuarter: kick?.quarter,
                start: kick?.spot, returnYards: kick?.returnYards, afterSpot: next?.spot, afterClub: next?.offenseID,
                specialist: name, specialistPosition: chart.flatMap { positions[$0.kickerID] },
                returner: kick?.returnerID.flatMap { names[$0] }))
        }
    }
}
struct Study: Encodable { let games: Int; let scores: [Summary] }
FileHandle.standardOutput.write(try JSONEncoder().encode(Study(games: total, scores:results)))
