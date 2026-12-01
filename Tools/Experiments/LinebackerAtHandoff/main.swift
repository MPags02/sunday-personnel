import Foundation
import PersonnelCore

struct Carries: Codable {
    var plays = 0, losses = 0, namedLosses = 0, lostYards = 0
    var firstContactPosition = [String: Int]()
    var firstContactBehindLine = [String: Int]()
    var lossFinishers = [String: Int]()
    var linebackerContactDepth = [String: Int]()
    var creditedLinebackerDepth = [String: Int]()
    var creditedLinebackerLossByDepth = [String: Int]()

    mutating func observe(_ play: PlayEvent, people: [Int: Athlete]) {
        plays += 1
        if let contact = play.runRead?.firstContact, let defender = people[contact.defenderID] {
            let position = defender.position.rawValue
            firstContactPosition[position, default: 0] += 1
            if let depth = contact.yardsFromLine {
                if depth < 0 { firstContactBehindLine[position, default: 0] += 1 }
                if defender.position == .lb {
                    let key = String(depth)
                    linebackerContactDepth[key, default: 0] += 1
                    if [play.tackle?.playerID, play.tackle?.assistID].contains(contact.defenderID) {
                        creditedLinebackerDepth[key, default: 0] += 1
                        if play.yards < 0 { creditedLinebackerLossByDepth[key, default: 0] += 1 }
                    }
                }
            }
        }
        if play.yards < 0 {
            losses += 1
            lostYards -= play.yards
            if let finish = play.tackle, let defender = people[finish.playerID] {
                namedLosses += 1
                lossFinishers[defender.position.rawValue, default: 0] += 1
            }
        }
    }
}

struct Calendar: Codable {
    let seed: UInt64
    var groups = [String: Carries]()
    var games = 0, points = 0, rushingYards = 0
    var rbCarries = 0, rbYards = 0, rbTouchdowns = 0, rbTwenty = 0, rbForty = 0, rbFumbles = 0
    var ordinaryWraps = 0, ordinaryEscapes = 0, ordinaryContactless = 0
    var ordinaryStopsByPosition = [String: Int]()
    var rushingLeaders = [String: Int]()
}

let seeds = CommandLine.arguments.dropFirst().compactMap(UInt64.init)
precondition(!seeds.isEmpty, "Pass one or more unsigned calendar seeds.")
var calendars = [Calendar]()
for seed in seeds {
    var league = Career(seed: seed)
    try league.acceptJob(league.openings[0])
    var report = Calendar(seed: seed)
    var yardsByBack = [Int:Int]()
    var playerNames = [Int:String]()
    for fixture in league.schedule where fixture.week <= 18 {
        let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
        let people = Dictionary(uniqueKeysWithValues: (home.players + away.players).map { ($0.id, $0) })
        var sim = try FootballGame(home: home, away: away, seed: seed * 5141 + UInt64(fixture.id))
        let book = sim.finish()
        report.games += 1
        report.points += book.homePoints + book.awayPoints
        for play in book.events where play.kind == .run || play.kind == .fumble {
            if let id = play.carrierID, let runner = people[id], runner.position == .rb, play.runRead != nil {
                report.rbCarries += 1
                report.rbYards += play.yards
                report.rbFumbles += play.kind == .fumble ? 1 : 0
                report.rbTouchdowns += play.scoringTeam == play.offenseID && play.points >= 6 ? 1 : 0
                report.rbTwenty += play.yards >= 20 ? 1 : 0
                report.rbForty += play.yards >= 40 ? 1 : 0
                yardsByBack[id, default: 0] += play.yards
                playerNames[id] = runner.name
                if play.shortYardage == nil, play.readOption == nil {
                    if let hit = play.runRead?.firstContact {
                        if hit.escaped { report.ordinaryEscapes += 1 } else { report.ordinaryWraps += 1 }
                    } else { report.ordinaryContactless += 1 }
                    if let stop = play.tackle, let position = people[stop.playerID]?.position.rawValue {
                        report.ordinaryStopsByPosition[position, default: 0] += 1
                    }
                }
            }
            guard play.kind == .run else { continue }
            report.rushingYards += play.yards
            report.groups["all runs", default: Carries()].observe(play, people: people)
            guard let id = play.carrierID, people[id]?.position == .rb, let read = play.runRead else { continue }
            let kind = play.shortYardage != nil ? "short front" : play.readOption != nil ? "option give" : "ordinary"
            report.groups[kind, default: Carries()].observe(play, people: people)
            if play.toGo > 2 {
                report.groups["RB / more than two to go", default: Carries()].observe(play, people: people)
            }
            report.groups[kind + " / " + read.lane.label, default: Carries()].observe(play, people: people)
        }
    }
    for (id,yards) in yardsByBack.sorted(by: {
        $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value
    }).prefix(5) {
        report.rushingLeaders["\(playerNames[id]!) #\(id)"] = yards
    }
    calendars.append(report)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
print(String(decoding: try encoder.encode(calendars), as: UTF8.self))
