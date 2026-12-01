import Foundation
import PersonnelCore

struct Witness: Codable {
    let universe: UInt64
    let fixture, home, away, period, play, spot, yards, scoredAt, restartPeriod, restartSeconds: Int
    let safetyTeam, concedingTeam, nextReceiver: Int
    let bookScore, safety, restart: String
    let freeKick: Bool
}

var found = [Int:Witness]()
var games = 0
for text in CommandLine.arguments.dropFirst() {
    let universe = UInt64(text)!
    let career = Career(seed: universe)
    for date in career.schedule {
        let seed = universe &* 0x9e3779b97f4a7c15 &+ UInt64(date.id)
        var game = try FootballGame(home: career.clubs[date.home], away: career.clubs[date.away], seed: seed)
        let book = game.finish()
        games += 1
        for i in book.events.indices.dropLast() {
            let play = book.events[i], next = book.events[i+1]
            guard [2, 3].contains(play.quarter), found[play.quarter] == nil, play.kind == .sack,
                  play.points == 2, play.scoringSeconds == 0, let scorer = play.scoringTeam else { continue }
            precondition(next.kind == .kickoff && next.quarter == play.quarter + 1 && next.seconds == 900)
            precondition(play.quarter == 2 ? next.safetyKick == nil : next.safetyKick?.kickingClub == play.offenseID)
            let witness = Witness(universe: universe, fixture: date.id, home: date.home, away: date.away,
                period: play.quarter, play: play.id, spot: play.spot, yards: play.yards, scoredAt: 0,
                restartPeriod: next.quarter, restartSeconds: next.seconds, safetyTeam: scorer,
                concedingTeam: play.offenseID, nextReceiver: next.offenseID, bookScore: "\(book.awayPoints)–\(book.homePoints)",
                safety: play.detail, restart: next.detail, freeKick: next.safetyKick != nil)
            found[play.quarter] = witness
        }
        if found.count == 2 { break }
    }
    if found.count == 2 { break }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
let data = try encoder.encode(found)
FileHandle.standardOutput.write(data)
FileHandle.standardError.write(Data("\(games) complete fixtures, \(found.count) intervals witnessed\n".utf8))
