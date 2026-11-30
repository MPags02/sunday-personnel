import Foundation
#if canImport(PersonnelCore)
import PersonnelCore
#endif

var pairs = [String:Int](), named = [String: String]()
for seed in [76214, 76121, 76122, 75211, 75213, 78210, 78218, 78221] {
    var career = Career(seed: UInt64(seed))
    try career.acceptJob(career.openings[0])
    for fixture in career.schedule where fixture.week <= 18 {
        let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
        let athletes = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var game = try FootballGame(home: home, away: away, seed: UInt64(seed * 5141 + fixture.id))
        for event in game.finish().events where event.kind == .punt {
            let lead = athletes[event.offensiveUnit[2]]!, cover = athletes[event.offensiveUnit[3]]!
            let group = [lead.position.rawValue,cover.position.rawValue].sorted().joined(separator: " + ")
            pairs[group, default: 0] += 1
            if named[group] == nil { named[group] = "\(seed) · week \(fixture.week) · \(lead.name) + \(cover.name)" }
        }
    }
}
print("Count",pairs,"Examples",named)
