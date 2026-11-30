import Foundation
#if canImport(PersonnelCore)
import PersonnelCore
#endif

struct Duty: Codable {
    var games = 0, noTeams = 0, plays = 0, defense = 0, special = 0, puntStops = 0
    var puntCover = 0, puntReturn = 0, kickCover = 0, kickReturn = 0, placekicks = 0
    var gunning = 0, jamming = 0, setup = 0, returning = 0, puntReturnYards = 0, kickReturnYards = 0
}

struct Comparison: Codable {
    var players: [String: Duty] = [:], opportunities: [String: Int] = [:]
    var injuryExamples: [String] = []
    var sample: [[Int]] = []

    mutating func add(_ game: GameRecord, club: GameClub) {
        var corners = Dictionary(uniqueKeysWithValues: club.players.filter { $0.position == .cb }.map { ($0.id, $0) })
        let ids = Set(corners.keys)
        var actual: [Int: Int] = [:], defense = 0, teams = 0
        var absent = Set(club.players.filter { $0.weeksOut > 0 }.map(\.id))
        for e in game.events {
            let own = e.offenseID == club.id
            let myUnit = own ? e.offensiveUnit : e.defensiveUnit
            precondition(absent.isDisjoint(with: myUnit))
            switch e.kind {
            case .kickoff, .punt, .fieldGoal, .missedKick:
                precondition(e.offensiveUnit.count == 11 && Set(e.offensiveUnit).count == 11)
                precondition(e.defensiveUnit.count == 11 && Set(e.defensiveUnit).count == 11)
                teams += 1
                for id in e.offensiveUnit + e.defensiveUnit { actual[id, default: 0] += 1 }
                let name: String
                switch e.kind {
                case .kickoff: name = own ? "kickReturn" : "kickCover"
                case .punt: name = own ? "puntCover" : "puntReturn"
                default: name = "placekicks"
                }
                opportunities[name, default: 0] += 1
                for (slot, id) in myUnit.enumerated() {
                    guard let corner = corners[id] else { continue }
                    var work = players[corner.name, default: Duty()]
                    switch name {
                    case "kickReturn":
                        work.kickReturn += 1
                        if e.returnerID == id { work.returning += 1; work.kickReturnYards += e.returnYards ?? 0 }
                        if slot == 10 && e.onside == nil { work.setup += 1 }
                    case "kickCover": work.kickCover += 1
                    case "puntCover":
                        work.puntCover += 1
                        if (2...3).contains(slot) { work.gunning += 1 }
                    case "puntReturn":
                        work.puntReturn += 1
                        if (1...2).contains(slot) { work.jamming += 1 }
                        if e.returnerID == id { work.returning += 1; work.puntReturnYards += e.returnYards ?? 0 }
                    default: work.placekicks += 1
                    }
                    players[corner.name] = work
                }
            default:
                if !own, e.defensiveUnit.count == 11, e.spike != true,
                   [.run,.scramble,.fumble,.sack,.interception,.completion,.incompletion].contains(e.kind) {
                    defense += 1
                    for id in myUnit { if let cb = corners[id] { players[cb.name, default: Duty()].defense += 1 } }
                }
            }
            if let kicked = e.extraPointPersonnel {
                teams += 1
                opportunities["placekicks", default: 0] += 1
                for id in kicked.kicking + kicked.rushing {
                    actual[id, default: 0] += 1
                    if let cb = corners[id] { players[cb.name, default: Duty()].placekicks += 1 }
                }
            }
            if let id = e.injuredID {
                absent.insert(id)
                if let cb = corners[id], injuryExamples.count < 8 {
                    injuryExamples.append("\(cb.name), Q\(e.quarter), play \(e.id) of \(game.events.count)")
                }
            }
        }
        precondition(game.players.allSatisfy { $0.value.specialSnaps ?? 0 == actual[$0.key, default: 0] })
        precondition(actual.values.reduce(0,+) == 22 * teams)
        for id in ids {
            let c = corners.removeValue(forKey: id)!
            let line = game.players[id] ?? PlayerLine()
            let special = line.specialSnaps ?? 0, field = line.snaps - special
            players[c.name, default: Duty()].games += 1
            players[c.name, default: Duty()].noTeams += special == 0 ? 1 : 0
            players[c.name, default: Duty()].special += special
            players[c.name, default: Duty()].plays += field
            players[c.name, default: Duty()].puntStops += line.puntStops ?? 0
            if line.snaps > 0 { sample.append([defense, field, teams, special]) }
        }
    }
}

let mode = CommandLine.arguments[1], number = Int(CommandLine.arguments[2])!
let url = URL(fileURLWithPath: CommandLine.arguments[3])
var c = Career(seed: mode == "pair" ? 76_214 : UInt64(number))
let club = c.openings[0]
try c.acceptJob(club)
if mode == "pair" || number == 76_214 {
    let coach = c.staffOffice!.candidates.first { $0.name == "Rory Okoro" }!
    try c.hire(coach.id, for: .defense)
}
var arms = [String: Comparison]()
if mode == "pair" {
    for (rate, tag) in [(0.619,"619"),(0.621,"621")] {
        for f in c.schedule where f.week <= 18 && f.includes(club) {
            var home = c.weeklyPlan(for: f.home, against: f.away).team
            var away = c.weeklyPlan(for: f.away, against: f.home).team
            if home.id == club { home.plan.nickelRate = rate } else { away.plan.nickelRate = rate }
            for repetition in 1...number {
                var g = try FootballGame(home: home, away: away, seed: UInt64(41_000 + 1_000 * f.week + repetition))
                arms[tag, default: Comparison()].add(g.finish(), club: home.id == club ? home : away)
            }
        }
    }
} else {
    while c.week <= 18 {
        let week = c.week
        let myTeam = c.clubs[club]
        try c.advanceWeek()
        if c.schedule.contains(where: { $0.week == week && $0.includes(club) }) {
            arms["user", default: Comparison()].add(c.latestGame!, club: myTeam)
        }
    }
    for team in c.clubs {
        for (rank, corner) in team.depth(at: .cb).enumerated() {
            guard let line = c.teamStatistics?[team.id]?[corner.id] else { continue }
            let special = line.specialSnaps ?? 0
            let key = "CB\(rank + 1)"
            arms["league", default: Comparison()].players[key, default: Duty()].games += 1
            arms["league", default: Comparison()].players[key, default: Duty()].special += special
            arms["league", default: Comparison()].players[key, default: Duty()].plays += line.snaps - special
            arms["league", default: Comparison()].players[key, default: Duty()].puntStops += line.puntStops ?? 0
        }
    }
    let store = CareerDisk(directory: url.deletingPathExtension())
    try store.save(c)
    let reopened = try store.load(c.id)
    for a in c.clubs[club].depth(at: .cb) {
        let official = reopened.teamStatistics?[club]?[a.id]?.specialSnaps ?? 0
        precondition(official == arms["user"]?.players[a.name]?.special ?? 0)
    }
}
try JSONEncoder().encode(arms).write(to: url)
