import Foundation
import PersonnelCore

// Use the production fixture generator with a different valid division finish each year.
var byClub = [Int: Set<Int>]()
var byWeek = [Int: Int]()
var annual = [Int: [Fixture]]()
let assorted = CommandLine.arguments.dropFirst(2).contains("--assorted")
var random = RandomSource(seed: 40_107)
for year in 2026..<(assorted ? 2154 : 2058) {
    var finish = (0..<32).map { index in
        let division = index / 4
        return division * 4 + (index % 4 + division + year) % 4
    }
    if assorted {
        for division in 0..<8 {
            let base = division * 4
            for slot in stride(from: 3, through: 1, by: -1) {
                finish.swapAt(base + slot, base + random.integer(0...slot))
            }
        }
    }
    let games = CalendarMaker.regularSeason(year: year, finish: finish)
    annual[year] = games
    precondition(games.count == 272)
    for team in 0..<32 {
        let gamesPlayed = games.filter { $0.includes(team) }
        let worked = Set(gamesPlayed.map(\.week))
        let byes = Set(1...18).subtracting(worked)
        precondition(gamesPlayed.count == 17 && worked.count == 17 && byes.count == 1)
        let week = byes.first!
        byClub[team, default: []].insert(week)
        byWeek[week, default: 0] += 1
    }
}
print("Team-seasons by bye week", byWeek.sorted { $0.key < $1.key })
for (club, weeks) in byClub.sorted(by: { $0.key < $1.key }) {
    print(club, weeks.sorted())
}
if CommandLine.arguments.count >= 2 {
    try JSONEncoder().encode(annual).write(to: URL(fileURLWithPath: CommandLine.arguments[1]))
}
