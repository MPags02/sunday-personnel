import Foundation
@testable import PersonnelCore

struct Snap: Encodable {
    let seed, week, id, club, down, distance, field, gain: Int
    let kind: String
    let first, touchdown, turnover: Bool
    let air, passer, runner, receiver, tackler: Int?
    let target, separation: String?
    let followingDistance: Int?
}

let args = CommandLine.arguments
let count = Int(args[1])!
let start = Int(args[2])!
var snaps = [Snap]()
for index in 0..<count {
    let seed = start + 157 * index
    var career = Career(seed: UInt64(seed))
    let user = career.openings[index % 3]
    try career.acceptJob(user)
    var games = 0
    while career.week <= 18 {
        let week = career.week
        let hasGame = career.schedule.contains { $0.week == week && $0.includes(user) }
        try career.advanceWeek()
        guard hasGame, let game = career.latestGame else { continue }
        games += 1
        for (i, play) in game.events.enumerated() where play.down == 2 {
            guard ![.kickoff,.fieldGoal,.missedKick,.punt,.offensivePenalty,.defensivePenalty].contains(play.kind) else { continue }
            let next = i+1 < game.events.count ? game.events[i+1] : nil
            let nextDistance: Int? = next.flatMap {
                guard $0.offenseID == play.offenseID, $0.down == 3,
                      (play.quarter != 2 || $0.quarter != 3),
                      ![.kickoff,.punt,.fieldGoal,.missedKick].contains($0.kind) else { return nil }
                return $0.toGo
            }
            let td = play.points >= 6 && play.scoringTeam == play.offenseID
            snaps.append(Snap(seed: seed, week: week, id: play.id, club: play.offenseID, down: play.down,
                              distance: play.toGo, field: play.spot, gain: play.yards, kind: play.kind.rawValue,
                              first: play.firstDown || td, touchdown: td, turnover: play.turnoverLostBy == play.offenseID,
                              air: play.pass?.targetAirYards, passer: play.passerID, runner: play.carrierID,
                              receiver: play.targetID, tackler: play.tackle?.playerID,
                              target: play.pass?.target?.rawValue, separation: play.pass?.catchLeverage?.rawValue,
                              followingDistance: nextDistance))
        }
    }
    precondition(games == 17)
}
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
try encoder.encode(snaps).write(to: URL(fileURLWithPath: args[3]))
