import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct Usage: Codable {
    var snaps = 0, nickel = 0, light = 0, lightNickel = 0, heavy = 0, heavyNickel = 0
    var attempts = 0, completions = 0, passYards = 0, carries = 0, rushYards = 0
    var sacks = 0, picks = 0, pointsAllowed = 0, extra = 0, dropbacks = 0
    var emergencySnaps = 0, overtimeExcluded = 0
    mutating func add(_ event: PlayEvent) {
        guard let set = event.personnel, event.spike != true else { return }
        switch event.kind {
        case .run, .completion, .incompletion, .interception, .sack, .scramble, .fumble: break
        default: return
        }
        if event.quarter > 4 { overtimeExcluded += 1; return }
        if !(set.emergencyPlayers ?? []).isEmpty { emergencySnaps += 1 }
        snaps += 1
        nickel += set.nickel ? 1 : 0
        if set.twoTightEnds { heavy += 1; heavyNickel += set.nickel ? 1 : 0 }
        else { light += 1; lightNickel += set.nickel ? 1 : 0 }
        if event.pass != nil { dropbacks += 1; extra += event.pass?.blitz != nil ? 1 : 0 }
        if [.completion,.incompletion,.interception].contains(event.kind) { attempts += 1 }
        if event.kind == .completion { completions += 1; passYards += event.yards }
        if event.kind == .sack { sacks += 1 }
        if event.kind == .interception { picks += 1 }
        if [.run,.scramble].contains(event.kind) { carries += 1; rushYards += event.yards }
    }
}

struct Row: Codable {
    let seed, club: Int
    let coach, scheme: String
    let teaching: Int
    let base: Double
    let recorded: Usage
}

let seed = Int(CommandLine.arguments[1])!
var career = Career(seed: UInt64(seed))
try career.acceptJob(career.openings[0])
var work = Array(repeating: Usage(), count: career.clubs.count)
// Same offseason rosters, scheduled opponents and private replay seed in both arms.
// Keeping each fixture on its opening depth chart isolates coach deployment from later trades and injuries.
for fixture in career.schedule where fixture.week <= 18 {
    let home = career.weeklyPlan(for: fixture.home, against: fixture.away).team
    let away = career.weeklyPlan(for: fixture.away, against: fixture.home).team
    var model = try FootballGame(home: home, away: away, seed: UInt64(seed) * 5_141 + UInt64(fixture.id))
    let game = model.finish()
    work[home.id].pointsAllowed += game.awayPoints
    work[away.id].pointsAllowed += game.homePoints
    for play in game.events {
        let defense = play.offenseID == home.id ? away.id : home.id
        work[defense].add(play)
    }
}
let rows = career.clubs.map { team in
    let coach = career.staffMember(.defense, club: team.id)!
    return Row(seed: seed, club: team.id, coach: coach.name, scheme: team.plan.defense.rawValue,
               teaching: coach.teaching, base: team.plan.baseNickelRate, recorded: work[team.id])
}
try JSONEncoder().encode(rows).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
