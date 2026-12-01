import Foundation
@testable import PersonnelCore

struct Arm: Codable {
    let label, offense, opponent, quarterback, tackle, rusher: String
    var games = 0, blocks = 0, pressuresAllowed = 0, sacksAllowed = 0
    var namedBlocks = 0, namedPressures = 0, namedSacks = 0
    var dropbacks = 0, teamPressures = 0, teamSacks = 0, releases = 0
    var releaseSeconds = 0.0
}

let args = CommandLine.arguments
let root = URL(fileURLWithPath: args[1], isDirectory: true)
func club(_ path: String) throws -> GameClub {
    try JSONDecoder().decode(GameClub.self, from: Data(contentsOf: root.appendingPathComponent(path)))
}
let matchedGames = Int(args[2])!
var result = [Arm]()
for clubFolder in ["2", "31"] {
    let base = try club("\(clubFolder)-3027260/opening-club.json")
    let alternate = try club("\(clubFolder)-3027129/opening-club.json")
    let fox = base.players.first { $0.id == 3027260 }!
    let dennis = alternate.players.first { $0.id == 3027129 }!
    let right = base.players.firstIndex { $0.id == fox.id }!
    precondition(base.depth(at: .ot)[1].id == fox.id && !base.players.contains { $0.id == dennis.id })
    var lower = dennis, higher = dennis
    lower.skills.power = 45
    higher.skills.power = 95
    let subjects = [("Fox",fox), ("Dennis",dennis), ("Dennis anchor 45",lower), ("Dennis anchor 95",higher)]
    for opponentPath in ["tight-defense.json", "wide-defense.json"] {
        let opponent = try club(opponentPath)
        let rusher = opponent.depth(at: .edge).first { $0.weeksOut == 0 }!
        for (label, tackle) in subjects {
            var roster = base
            roster.players[right] = tackle
            var arm = Arm(label: label, offense: base.name, opponent: opponent.name,
                          quarterback: base.depth(at: .qb)[0].name, tackle: tackle.name, rusher: rusher.name)
            for i in 0..<matchedGames {
                var game = try FootballGame(home: roster, away: opponent, seed: UInt64(10672400 + i))
                let record = game.finish()
                arm.games += 1
                let line = record.players[tackle.id]
                arm.blocks += line?.film?.passBlocks ?? 0
                arm.pressuresAllowed += line?.film?.pressuresAllowed ?? 0
                arm.sacksAllowed += line?.sacksAllowed ?? 0
                for event in record.events where event.offenseID == base.id {
                    guard let pass = event.pass else { continue }
                    arm.dropbacks += 1
                    if pass.pressured { arm.teamPressures += 1 }
                    if event.kind == .sack { arm.teamSacks += 1 }
                    if [.completion, .incompletion, .interception].contains(event.kind) {
                        arm.releases += 1
                        arm.releaseSeconds += pass.actionTime
                    }
                    let first = event.blockerID == tackle.id && event.rusherID == rusher.id
                    let other = pass.otherRush?.blockerID == tackle.id && pass.otherRush?.rusherID == rusher.id
                    guard first || other else { continue }
                    precondition(event.defensiveUnit.contains(rusher.id) && event.offensiveUnit.contains(tackle.id))
                    arm.namedBlocks += 1
                    let joined = pass.additionalPressures?.contains { $0.rusherID == rusher.id } == true
                    if (first && pass.pressured) || joined { arm.namedPressures += 1 }
                    if event.sackAllowedBy == tackle.id && first { arm.namedSacks += 1 }
                }
            }
            result.append(arm)
        }
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys, .prettyPrinted]
try encoder.encode(result).write(to: URL(fileURLWithPath: args[3]))
