import Foundation
#if canImport(PersonnelCore)
import PersonnelCore
#endif

var exposed = 0, chances = 0, deployed = 0, zero = 0, every = 0
for seed in [76214, 76121, 76122, 75211, 75213, 78210, 78218, 78221] {
    var career = Career(seed: UInt64(seed))
    try career.acceptJob(career.openings[0])
    for fixture in career.schedule where fixture.week <= 18 {
        let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
        var game = try FootballGame(home: home, away: away, seed: UInt64(seed * 5141 + fixture.id))
        let book = game.finish()
        for club in [home, away] {
            var defense = 0, snaps = [Int: Int](), kicks = 0, rushes = [Int: Int]()
            for event in book.events {
                var unit: [Int]?
                if event.offenseID != club.id {
                    if event.kind == .fieldGoal || event.kind == .missedKick { unit = event.defensiveUnit }
                    if event.defensiveUnit.count == 11, event.spike != true,
                       [.run,.scramble,.fumble,.sack,.interception,.completion,.incompletion].contains(event.kind) {
                        defense += 1
                        for id in event.defensiveUnit { snaps[id, default: 0] += 1 }
                    }
                }
                if let pat = event.extraPointPersonnel, event.scoringTeam != club.id { unit = pat.rushing }
                if let unit { kicks += 1; for id in unit { rushes[id, default: 0] += 1 } }
            }
            guard kicks > 0 else { continue }
            for player in club.depth(at: .cb) where Double(snaps[player.id, default: 0]) >= 0.8 * Double(defense) {
                let actual = rushes[player.id, default: 0]
                exposed += 1; chances += kicks; deployed += actual
                if actual == 0 { zero += 1 }
                if actual == kicks { every += 1 }
            }
        }
    }
}
print("Heavy-CB player-games",exposed,"possible rushes",chances,"took",deployed,"zero",zero,"all",every)
