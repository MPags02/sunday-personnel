import Foundation
@testable import PersonnelCore

struct StaffDecision: Decodable {
    let crew: GameClub
    let opponents: [GameClub]
    let current, available: StaffMember
}

struct PuntResults: Encodable {
    var punts = 0
    var receivingDrives = 0
    var totalStart = 0
    var insideTwenty = 0
    var receivingTouchdowns = 0
    var kickingTouchdowns = 0
    var kickingTeamRetained = 0
    var outOfBounds = 0
    var touchbacks = 0
}

struct Comparison: Encodable {
    let yardLine: Int
    let coach: String
    let results: PuntResults
}

func compare(_ decision: StaffDecision, coach: StaffMember, from yard: Int) throws -> PuntResults {
    var club = decision.crew
    club.plan.directionalPunts = coach.directionalPunts
    var result = PuntResults()
    for (week, opponent) in decision.opponents.enumerated() {
        for draw in 1...60 {
            let seed = UInt64(576200 + week * 501 + draw)
            var game = try FootballGame(home: club, away: opponent, seed: seed, fourthQuarterSeconds: 720,
                                        homeDriveAt: yard, homeTimeouts: 3, homeDown: 4, yardsToGo: 12)
            guard let punt = game.advance(), punt.kind == .punt else { continue }
            result.punts += 1
            if punt.puntChart?.placement?.outOfBounds == true { result.outOfBounds += 1 }
            if punt.yards + yard >= 100 { result.touchbacks += 1 }
            if punt.points >= 6 {
                if punt.scoringTeam == opponent.id { result.receivingTouchdowns += 1 }
                else { result.kickingTouchdowns += 1 }
            } else if let next = game.advance(), next.offenseID == opponent.id, next.kind != .kickoff {
                precondition((1...99).contains(next.spot))
                result.receivingDrives += 1
                result.totalStart += next.spot
                if next.spot <= 20 { result.insideTwenty += 1 }
            } else {
                result.kickingTeamRetained += 1
            }
        }
    }
    return result
}

let input = URL(fileURLWithPath: CommandLine.arguments[1])
let decision = try PropertyListDecoder().decode(StaffDecision.self, from: Data(contentsOf: input))
var report = [Comparison]()
for yard in [12, 25, 40, 48, 56] {
    for coach in [decision.current, decision.available] {
        report.append(Comparison(yardLine: yard, coach: coach.name, results: try compare(decision, coach: coach, from: yard)))
    }
}
let output = URL(fileURLWithPath: CommandLine.arguments[2])
try JSONEncoder().encode(report).write(to: output, options: .atomic)
