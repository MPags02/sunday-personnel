import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct Result: Codable {
    var games = 0, wins = 0, pointsAllowed = 0, attempts = 0, completions = 0, passYards = 0
    var dropbacks = 0, separated = 0, nickel = 0, snaps = 0, sacks = 0, interceptions = 0
    mutating func add(_ game: GameRecord, defender: Int) {
        games += 1
        let scored = game.homeID == defender ? game.homePoints : game.awayPoints
        let allowed = game.homeID == defender ? game.awayPoints : game.homePoints
        wins += scored > allowed ? 1 : 0
        pointsAllowed += allowed
        for event in game.events where event.offenseID != defender {
            guard let set = event.personnel, event.spike != true else { continue }
            guard [.run, .scramble, .completion, .incompletion, .interception, .sack, .fumble].contains(event.kind) else { continue }
            snaps += 1
            nickel += set.nickel ? 1 : 0
            if let pass = event.pass {
                dropbacks += 1
                separated += pass.separated ? 1 : 0
            }
            if [.completion, .incompletion, .interception].contains(event.kind) { attempts += 1 }
            if event.kind == .completion {
                completions += 1
                passYards += event.yards
            }
            if event.kind == .sack { sacks += 1 }
            if event.kind == .interception { interceptions += 1 }
        }
    }
}

let path = URL(fileURLWithPath: CommandLine.arguments[1])
let disk = CareerDisk(directory: path)
var game = try disk.load(disk.ids()[0])
let north = game.userClub!
let mercer = game.staffOffice!.candidates.first { $0.name == "Damon Mercer" }!
try game.hire(mercer.id, for: .defense)
let index = game.staffOffice!.staffs[north].firstIndex { $0.id == mercer.id }!
let samples = Int(CommandLine.arguments[2])!
var results = [String:Result]()
for skill in [46, 66, 91, 93] {
    var teaching = game
    teaching.staffOffice!.staffs[north][index].teaching = skill
    for week in 1...12 {
        if let fixture = game.schedule.first(where: { $0.week == week && $0.includes(north) }) {
            let home = teaching.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = teaching.weeklyPlan(for: fixture.away, against: fixture.home).team
            for replicate in 1...samples {
                var fixtureGame = try FootballGame(home: home, away: away, seed: UInt64(89_000 + 3_000 * week + replicate))
                let book = fixtureGame.finish()
                results["\(skill)_\(week)", default: Result()].add(book, defender: north)
            }
        }
        teaching.updateAvailability([:])
    }
}
try JSONEncoder().encode(results).write(to: URL(fileURLWithPath: CommandLine.arguments[3]))
