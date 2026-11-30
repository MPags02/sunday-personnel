import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct RoleSnaps: Codable {
    var defense = 0, defendingDropbacks = 0, coveringFirstRead = 0, firstReadTargets = 0, firstReadCatches = 0
    var defendingDesignedRuns = 0, individualFirstContacts = 0

    mutating func record(_ play: PlayEvent, defender: Int) {
        defense += 1
        if play.pass != nil {
            defendingDropbacks += 1
            if play.coverID == defender {
                coveringFirstRead += 1
                if let target = play.targetID, target == play.firstReadID {
                    firstReadTargets += 1
                    if play.kind == .completion { firstReadCatches += 1 }
                }
            }
        } else if play.kind == .run || play.kind == .fumble {
            defendingDesignedRuns += 1
            if play.firstRunContact?.defenderID == defender { individualFirstContacts += 1 }
        }
    }
}

struct Role: Codable {
    var id: Int, name: String, club: Int, position: String
    var games = 0, allPositionSnaps = 0, specialTeamsSnaps = 0
    var byOffense: [String: RoleSnaps] = [:]
}

let seed = UInt64(CommandLine.arguments[1])!
var career = Career(seed: seed)
try career.acceptJob(career.openings[0])
var roles: [Int: Role] = [:]
for fixture in career.schedule where fixture.week <= 18 {
    let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
    var simulation = try FootballGame(home: home, away: away, seed: seed * 5_141 + UInt64(fixture.id))
    let book = simulation.finish()
    for club in [home, away] {
        for position in [Position.cb, .lb] {
            let player = club.depth(at: position).filter { $0.weeksOut == 0 }[2]
            var row = roles[player.id] ?? Role(id: player.id, name: player.name, club: club.id, position: position.rawValue)
            let official = book.players[player.id] ?? PlayerLine()
            row.games += 1
            row.allPositionSnaps += official.positionSnaps(at: position)
            row.specialTeamsSnaps += official.specialSnaps ?? 0
            var countedPositionSnaps = 0
            for play in book.events {
                if let conversion = play.scrimmageTry,
                   conversion.defense.contains(player.id) || conversion.offense.contains(player.id) {
                    countedPositionSnaps += 1
                }
                if [.kickoff, .punt, .fieldGoal, .missedKick].contains(play.kind) { continue }
                if play.defensiveUnit.contains(player.id) || play.offensiveUnit.contains(player.id) {
                    countedPositionSnaps += 1
                }
                guard play.quarter <= 4, play.spike != true, play.offenseID != club.id,
                      play.defensiveUnit.contains(player.id), let personnel = play.personnel else { continue }
                switch play.kind {
                case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble:
                    row.byOffense[personnel.twoTightEnds ? "twoTE" : "threeWR", default: RoleSnaps()].record(play, defender: player.id)
                default: continue
                }
            }
            if countedPositionSnaps != official.positionSnaps(at: position) {
                let message = "Fixture \(fixture.id) \(player.name) chart \(countedPositionSnaps), box \(official.positionSnaps(at: position))\n"
                FileHandle.standardError.write(Data(message.utf8))
                exit(1)
            }
            roles[player.id] = row
        }
    }
}
precondition(roles.values.reduce(0) { $0 + $1.games } == 272 * 4)
let output = URL(fileURLWithPath: CommandLine.arguments[2])
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
try encoder.encode(roles.values.sorted { $0.id < $1.id }).write(to: output)
