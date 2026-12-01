import Foundation
@testable import PersonnelCore

struct Substitution: Encodable {
    let position, starter, reserve: String
    let starterGrade, reserveGrade: Int
}

// Promote the first available reserve at each position using the ordinary depth-chart API.
// The second healthy tackle and guard are the incumbents in this particular reshuffle.
func substitute(on club: inout GameClub) -> [Substitution] {
    var changes: [Substitution] = []
    for position in [Position.ot, .og] {
        let order = club.depth(at: position)
        let healthy = order.filter { $0.weeksOut == 0 }
        guard healthy.count >= 3 else { continue }
        let starter = healthy[1], reserve = healthy[2]
        guard starter.grade > reserve.grade, let index = order.firstIndex(where: { $0.id == starter.id }) else { continue }
        club.move(reserve.id, to: index)
        changes.append(Substitution(position: position.rawValue, starter: starter.name, reserve: reserve.name,
                                    starterGrade: starter.grade, reserveGrade: reserve.grade))
    }
    return changes
}

struct Performance: Encodable {
    var games = 0, points = 0, allowed = 0, attempts = 0, completions = 0, passYards = 0
    var touchdowns = 0, interceptions = 0, sacks = 0, dropbacks = 0, pressures = 0, firstLookDeep = 0
    var twentyYardAttempts = 0, twentyYardCatches = 0, twentyYardGains = 0, lostOnSacks = 0
    mutating func observe(_ game: GameRecord, qb: Athlete, home: Bool) {
        games += 1
        points += home ? game.homePoints : game.awayPoints
        allowed += home ? game.awayPoints : game.homePoints
        let stats = game.players[qb.id] ?? PlayerLine()
        attempts += stats.attempts
        completions += stats.completions
        passYards += stats.passYards
        touchdowns += stats.passTD
        interceptions += stats.interceptions
        sacks += stats.sacksTaken
        for play in game.events where play.passerID == qb.id {
            guard let pass = play.pass,
                  [.completion,.incompletion,.interception,.sack,.scramble,.fumble].contains(play.kind) else { continue }
            dropbacks += 1
            if pass.pressured { pressures += 1 }
            if pass.lookedDeep { firstLookDeep += 1 }
            if play.kind == .sack { lostOnSacks -= play.yards }
            if [.completion,.incompletion,.interception].contains(play.kind), (pass.targetAirYards ?? -1) >= 20 {
                twentyYardAttempts += 1
                if play.kind == .completion { twentyYardCatches += 1 }
            }
            if play.kind == .completion && play.yards >= 20 { twentyYardGains += 1 }
        }
    }
}

struct Result: Encodable {
    let seed: UInt64
    let week, fixture, club, opponent: Int
    let clubName, scheme, qbName: String
    let qbGrade: Int
    let naturalTendency: Double
    let armPower: [String: Double]?
    let replacements: [Substitution]
    let alternatives: [String: Performance]
}

let seed = UInt64(CommandLine.arguments[1])!
let repetitions = Int(CommandLine.arguments[2])!
let output = URL(fileURLWithPath: CommandLine.arguments[3])
var league = try Career.firstAppointment(seed: seed)
try league.acceptJob(league.openings[0])
let comparePower = CommandLine.arguments.dropFirst(4).first == "arm"
let openingPowers = league.clubs.compactMap { $0.depth(at: .qb).first?.skills.power }.sorted()
func percentile(_ p: Double) -> Double {
    openingPowers[Int((p * Double(openingPowers.count - 1)).rounded())]
}
let powers: [(suffix: String, value: Double?)] = comparePower
    ? [("_lowerPower", percentile(0.2)), ("_higherPower", percentile(0.8))]
    : [("", nil)]
let studyClubs = [Attack.quick, .spread].flatMap { scheme -> [Int] in
    let teams = league.clubs.filter { $0.plan.offense == scheme }.sorted { a,b in
        let first = a.depth(at: .qb).first?.grade ?? 0, second = b.depth(at: .qb).first?.grade ?? 0
        return first == second ? a.id < b.id : first < second
    }
    return [teams.first?.id, teams.last?.id].compactMap { $0 }
}
let clubs = Set(studyClubs)
var outputRows: [Result] = []
while league.week <= 18 {
    let week = league.week
    for fixture in league.schedule where fixture.week == week {
        for who in [fixture.home,fixture.away] where clubs.contains(who) {
            let original = league.clubs[who]
            guard let qb = original.depth(at: .qb).first(where: { $0.weeksOut == 0 }),
                  let index = original.players.firstIndex(where: { $0.id == qb.id }) else { continue }
            var depleted = original
            let changes = substitute(on: &depleted)
            guard changes.count == 2 else { continue }
            let home = who == fixture.home
            let opponent = home ? fixture.away : fixture.home
            var arms: [String: Performance] = [:]
            for bench in [false,true] {
                for vertical in [0.20,0.80] {
                  for power in powers {
                    let name = (bench ? "reserves" : "starters") + (vertical < 0.5 ? "_short" : "_vertical") + power.suffix
                    var copy = league
                    copy.clubs[who] = bench ? depleted : original
                    precondition(copy.clubs[who].players[index].id == qb.id)
                    copy.clubs[who].players[index].style.vertical = vertical
                    if let value = power.value { copy.clubs[who].players[index].skills.power = value }
                    let homePlan = copy.weeklyPlan(for: fixture.home, against: fixture.away).team
                    let awayPlan = copy.weeklyPlan(for: fixture.away, against: fixture.home).team
                    var arm = Performance()
                    for draw in 0..<repetitions {
                        let kickoff = seed * 1_000_003 + UInt64(fixture.id * 1024 + draw)
                        var game = try FootballGame(home: homePlan, away: awayPlan, seed: kickoff)
                        arm.observe(game.finish(), qb: qb, home: home)
                    }
                    arms[name] = arm
                  }
                }
            }
            outputRows.append(Result(seed: seed, week: week, fixture: fixture.id, club: who, opponent: opponent,
                                     clubName: original.name, scheme: original.plan.offense.rawValue,
                                     qbName: qb.name, qbGrade: qb.grade, naturalTendency: qb.style.vertical,
                                     armPower: comparePower ? ["lower": percentile(0.2), "higher": percentile(0.8)] : nil,
                                     replacements: changes, alternatives: arms))
        }
    }
    // Only the original league advances. Counterfactual injuries and scores never alter later weekly inputs.
    try league.advanceWeek()
}
let json = JSONEncoder()
json.outputFormatting = [.prettyPrinted,.sortedKeys]
try json.encode(outputRows).write(to: output)
