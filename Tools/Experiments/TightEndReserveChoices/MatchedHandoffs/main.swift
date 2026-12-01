import Foundation
@testable import PersonnelCore

struct Comparison: Codable {
    var opportunities = 0, identicalEvents = 0, changedYards = 0, changedCarrier = 0
    var namedAsBlocker = 0
}
struct FiledShoulderBlock: Decodable {
    struct Assignment: Decodable { let blockerID: Int }
    let perimeterBlock: Assignment?
}
struct DifferentHandoff: Codable {
    let home, away, tightEnd: String
    let seed: UInt64
    let lowerPower, higherPower: PlayEvent
}
struct Study: Codable {
    var games = 0, commonSnaps = 0, divergentGames = 0
    var groups = [String: Comparison]()
    var differentHandoffs = [DifferentHandoff]()
}
let iterations = Int(CommandLine.arguments[1])!
let clubs = Career(seed: 91_113).clubs
var result = Study()
for i in 0..<iterations {
    let home = clubs[i % 32], away = clubs[(i % 32 + 1 + i / 32 % 31) % 32]
    guard [home,away].allSatisfy({ $0.depth(at: .te).filter { $0.weeksOut == 0 }.count >= 2 }) else { continue }
    var homeLow = home, homeHigh = home, awayLow = away, awayHigh = away
    func varySecondEnd(_ low: inout GameClub, _ high: inout GameClub) -> Int {
        let player = low.depth(at: .te).filter { $0.weeksOut == 0 }[1]
        let index = low.players.firstIndex { $0.id == player.id }!
        low.players[index].skills.power = 50
        high.players[index].skills.power = 90
        return player.id
    }
    let homeID = varySecondEnd(&homeLow, &homeHigh)
    let awayID = varySecondEnd(&awayLow, &awayHigh)
    let seed = UInt64(5_900_017 + i * 79)
    var low = try FootballGame(home: homeLow, away: awayLow, seed: seed)
    var high = try FootballGame(home: homeHigh, away: awayHigh, seed: seed)
    result.games += 1
    while let first = low.advance(), let second = high.advance() {
        let player = first.offenseID == home.id ? homeID : awayID
        let samePersonnel = first.offensiveUnit == second.offensiveUnit && first.defensiveUnit == second.defensiveUnit
        let relevant = samePersonnel && first.personnel?.twoTightEnds == true && first.offensiveUnit.contains(player)
        if relevant {
            var groups = [String]()
            var perimeterBlocker: Int?
            if first.runRead != nil && second.runRead != nil && first.readOption?.kept != true && second.readOption?.kept != true {
                groups.append("Handoffs")
                if first != second && result.differentHandoffs.count < 12 {
                    let offense = first.offenseID == home.id ? home : away
                    let name = offense.players.first { $0.id == player }!.name
                    result.differentHandoffs.append(DifferentHandoff(home: home.name, away: away.name,
                        tightEnd: name, seed: seed, lowerPower: first, higherPower: second))
                }
                if first.handoffConcept == .wideZone { groups.append("Wide zone handoffs") }
                if first.spot >= 95 || first.toGo <= 2 { groups.append("Short yardage or inside five handoffs") }
                if let front = first.shortYardage, front.track == .outside {
                    groups.append("Marked outside short-yardage handoffs")
                    let filed = try JSONDecoder().decode(FiledShoulderBlock.self, from: JSONEncoder().encode(front))
                    perimeterBlocker = filed.perimeterBlock?.blockerID
                }
            } else if first.pass != nil && second.pass != nil {
                groups.append("Passes")
                if first.pass?.pickup?.playerID == player { groups.append("Named pass protection by this end") }
            }
            for key in groups {
                var count = result.groups[key] ?? Comparison()
                count.opportunities += 1
                if first == second { count.identicalEvents += 1 }
                if first.yards != second.yards { count.changedYards += 1 }
                if first.carrierID != second.carrierID { count.changedCarrier += 1 }
                if first.blockerID == player || first.shortYardage?.blockerID == player ||
                    first.pass?.pickup?.playerID == player || perimeterBlocker == player {
                    count.namedAsBlocker += 1
                }
                result.groups[key] = count
            }
        }
        // Do not count later snaps after either game has followed a different play.
        if first != second {
            result.divergentGames += 1
            break
        }
        result.commonSnaps += 1
    }
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
