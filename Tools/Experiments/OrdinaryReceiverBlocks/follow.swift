import Foundation
import PersonnelCore

let seed: UInt64 = 168817
var career = Career(seed: seed)
try career.acceptJob(career.openings[0])
for (fixtureID, playID) in [(90, 4), (167, 17)] {
    let fixture = career.schedule.first { $0.id == fixtureID }!
    let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
    let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
    let wide = home.depth(at: .wr)[fixture.id % 2]
    for power in [50.0, 90.0] {
        var changed = home
        changed.players[changed.players.firstIndex { $0.id == wide.id }!].skills.power = power
        var game = try FootballGame(home: changed, away: away, seed: seed * 5141 + UInt64(fixture.id))
        while let p = game.advance() {
            guard p.id == playID else { continue }
            let film = p.film(name: { people[$0]?.name ?? "Uncharted" })
            print("\(fixtureID) / \(playID) / \(wide.name) power \(Int(power)) / \(film.result)")
            for fact in film.chart { print(fact.line) }
            break
        }
    }
}
