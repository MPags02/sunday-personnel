import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct Work: Codable {
    var games = 0, specialSnaps = 0, defensiveSnaps = 0, puntStops = 0, zeroSpecialGames = 0
    var punts = 0, kickoffs = 0, nickel = 0, defense = 0
    mutating func add(_ book: GameRecord, id: Int, club: Int) {
        games += 1
        let line = book.players[id] ?? PlayerLine()
        let teams = line.specialSnaps ?? 0
        specialSnaps += teams
        zeroSpecialGames += teams == 0 ? 1 : 0
        puntStops += line.puntStops ?? 0
        for e in book.events {
            if e.offenseID != club, let group = e.personnel, e.spike != true,
               [.run,.scramble,.fumble,.sack,.interception,.completion,.incompletion].contains(e.kind) {
                defense += 1
                nickel += group.nickel ? 1 : 0
                if e.defensiveUnit.contains(id) { defensiveSnaps += 1 }
            }
            if e.offensiveUnit.contains(id) || e.defensiveUnit.contains(id) {
                if e.kind == .punt { punts += 1 }
                if e.kind == .kickoff { kickoffs += 1 }
            }
        }
    }
}

var career = Career(seed: 76_214)
let club = career.openings[0]
try career.acceptJob(club)
let coach = career.staffOffice!.candidates.first { $0.name == "Rory Okoro" }!
try career.hire(coach.id, for: .defense)
let corner = career.clubs[club].depth(at: .cb)[2]
let rounds = Int(CommandLine.arguments[1])!
var result = [String:Work]()
for pair in [(0.619, "below"), (0.621, "above")] {
    for fixture in career.schedule where fixture.week <= 18 && fixture.includes(club) {
        var home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
        var away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
        if home.id == club { home.plan.nickelRate = pair.0 }
        else { away.plan.nickelRate = pair.0 }
        for run in 1...rounds {
            var game = try FootballGame(home: home, away: away, seed: UInt64(41_000 + 1_000 * fixture.week + run))
            result[pair.1, default: Work()].add(game.finish(), id: corner.id, club: club)
        }
    }
}
try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
