import Foundation
@testable import PersonnelCore

struct Fixture: Decodable {
    let id, home, away: Int
}

struct Trial: Decodable {
    let clubs: [GameClub]
    let schedule: [Fixture]
}

struct Sample: Encodable {
    var games = 0
    var points = 0
    var entries = 0
    var entryTouchdowns = 0
    var passYards = 0
    var attempts = 0
    var sacks = 0
    var rushes = 0
    var rushYards = 0
    var earlyDowns = 0
    var earlyYards = 0
    var thirds = 0
    var thirdConversions = 0

    mutating func record(_ book: GameRecord, offense: GameClub) {
        games += 1
        points += book.homeID == offense.id ? book.homePoints : book.awayPoints
        for player in offense.players {
            guard let line = book.players[player.id] else { continue }
            attempts += line.attempts
            passYards += line.passYards
            sacks += line.sacksTaken
            rushes += line.rushes
            rushYards += line.rushYards
        }
        var entered = false
        for play in book.events {
            if play.kind == .kickoff || play.offenseID != offense.id {
                entered = false
                continue
            }
            switch play.kind {
            case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble, .kneel: break
            default: continue
            }
            if !entered && play.spot >= 80 {
                entries += 1
                entered = true
            }
            if entered && play.points >= 6 && play.turnoverLostBy == nil {
                entryTouchdowns += 1
            }
            if play.down <= 2 {
                earlyDowns += 1
                earlyYards += play.yards
            } else if play.down == 3 {
                thirds += 1
                if play.yards >= play.toGo && play.turnoverLostBy == nil { thirdConversions += 1 }
            }
        }
    }
}

let args = CommandLine.arguments
guard args.count == 3 else { fatalError("Supply the opening roster fixture JSON and an output JSON path.") }
let trial = try JSONDecoder().decode(Trial.self, from: Data(contentsOf: URL(fileURLWithPath: args[1])))
let club = trial.clubs[23]
let donor = trial.clubs[0]
let groups: [(String, [Position])] = [
    ("original", []), ("offensive-line", [.ot, .og, .c]), ("tackles", [.ot]), ("guards-center", [.og, .c]),
    ("wide-receivers", [.wr]), ("tight-ends", [.te]), ("backs", [.rb]), ("quarterbacks", [.qb]),
    ("all-skill", [.wr, .te, .rb, .qb]), ("full-offense", [.ot, .og, .c, .wr, .te, .rb, .qb]),
    ("defense-and-specialists", [.edge, .dt, .lb, .cb, .s, .k, .p]), ("staff", []),
]
var results: [String: Sample] = [:]
for (name, positions) in groups {
    var offense = club
    offense.players.removeAll { positions.contains($0.position) }
    offense.players += donor.players.filter { positions.contains($0.position) }
    if name == "staff" { offense.plan = donor.plan }
    var sample = Sample()
    for fixture in trial.schedule {
        for repetition in 0..<8 {
            let home = fixture.home == club.id ? offense : trial.clubs[fixture.home]
            let away = fixture.away == club.id ? offense : trial.clubs[fixture.away]
            let seed = UInt64(96_317 + 65_537 * fixture.id + repetition * 1_009)
            var game = try FootballGame(home: home, away: away, seed: seed)
            sample.record(game.finish(), offense: offense)
        }
    }
    results[name] = sample
}
try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: args[2]))
