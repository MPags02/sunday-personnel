import Foundation
@testable import PersonnelCore

struct Duty: Codable {
    let id: Int, name: String, position: Position
    var scrimmage = 0, specialTeams = 0, inside = 0, outside = 0
    var firstPressures = 0, additionalPressures = 0, firstRunContacts = 0
    var sacksInside = 0.0, allSacks = 0.0
}
struct Film: Encodable {
    let week: Int, opponent: String, down: Int, toGo: Int, result: String
    let player: String, outside: String, guardAcross: String, blockerOnChart: String?
    let chart: [FilmFact]
}
struct Season: Encodable {
    let club: String, year: Int, startingWeek: Int
    var games = 0, dime = 0, withThirdEdge = 0, checkedFrontBoxes = 0
    var frontJobs: [Int: Duty] = [:]
    var selectedFilm: [String: Film] = [:]
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let store = CareerDisk(directory: folder)
let files = try store.ids()
var career: Career
if let id = files.first {
    career = try store.load(id)
} else {
    career = Career(seed: UInt64(CommandLine.arguments[3])!)
    try career.acceptJob(career.openings[0])
    try store.save(career)
}
let user = career.userClub!
let startingStats = career.teamStatistics?[user] ?? [:]
var record = Season(club: career.clubs[user].name, year: career.year, startingWeek: career.week)
while career.week <= 18 {
    let week = career.week
    let fixture = career.schedule.first { $0.week == week && $0.includes(user) }
    try career.advanceWeek()
    if [5,10,15,18].contains(week) {
        try store.save(career)
        career = try store.load(career.id)
    }
    guard let fixture else { continue }
    let game = career.latestGame!
    let rival = career.clubs[fixture.home == user ? fixture.away : fixture.home]
    let players = Dictionary(uniqueKeysWithValues: (career.clubs[user].players + rival.players).map { ($0.id,$0) })
    let front = career.clubs[user].players.filter { $0.position == .edge || $0.position == .dt }
    var snaps = [Int:Int](), special = [Int:Int](), sacks = [Int:Double]()
    for player in front where record.frontJobs[player.id] == nil {
        record.frontJobs[player.id] = Duty(id: player.id, name: player.name, position: player.position)
    }
    record.games += 1
    for play in game.events {
        if let unit = play.scrimmageTry {
            for id in unit.offense + unit.defense { snaps[id,default:0] += 1 }
        }
        if play.extraPointKickerID != nil, let unit = play.extraPointPersonnel {
            for id in unit.kicking + unit.rushing { special[id,default:0] += 1 }
        }
        let kicking = [.kickoff,.punt,.fieldGoal,.missedKick].contains(play.kind)
        for id in play.offensiveUnit + play.defensiveUnit {
            if kicking { special[id,default:0] += 1 }
            else { snaps[id,default:0] += 1 }
        }
        if play.kind == .sack, let finisher = play.defenderID {
            if let partner = play.pass?.sackFinish?.sharedID, partner != finisher {
                sacks[finisher,default:0] += 0.5
                sacks[partner,default:0] += 0.5
            } else { sacks[finisher,default:0] += 1 }
        }
        guard play.offenseID != user, play.spike != true, play.personnel?.dimeBack != nil,
              [.run,.completion,.incompletion,.interception,.sack,.scramble,.fumble].contains(play.kind) else { continue }
        record.dime += 1
        let ends = (0...3).filter { players[play.defensiveUnit[$0]]?.position == .edge }
        guard ends.count == 3, let guardSlot = ends.first(where: { $0 == 1 || $0 == 2 }) else { continue }
        let id = play.defensiveUnit[guardSlot], outside = play.defensiveUnit[guardSlot == 1 ? 0 : 3]
        let guardID = play.offensiveUnit[guardSlot == 1 ? 5 : 3]
        let who = players[id]!
        record.withThirdEdge += 1
        record.frontJobs[id]!.inside += 1
        record.frontJobs[outside]!.outside += 1
        if play.rusherID == id && play.pass?.pressured == true { record.frontJobs[id]!.firstPressures += 1 }
        if play.additionalPressureParticipants.contains(where: { $0.rusherID == id }) { record.frontJobs[id]!.additionalPressures += 1 }
        let contact = play.firstRunContact?.defenderID == id
        if contact { record.frontJobs[id]!.firstRunContacts += 1 }
        let partner = play.pass?.sackFinish?.sharedID
        let sack = play.kind == .sack && (play.defenderID == id || partner == id)
        if sack { record.frontJobs[id]!.sacksInside += (partner == nil || partner == play.defenderID ? 1 : 0.5) }
        let kind = sack ? "sack" : contact ? "runContact" : "firstUse"
        if record.selectedFilm[kind] == nil {
            let chart = play.film(name: { players[$0]?.name ?? String($0) }).chart
            precondition(chart.first { $0.label == "Inside end" }?.value == who.name)
            let matchup = play.rusherID == id ? play.blockerID :
                (play.pass?.otherRush?.rusherID == id ? play.pass?.otherRush?.blockerID :
                    (play.pass?.blitz?.displaced?.rusherID == id ? play.pass?.blitz?.displaced?.blockerID : nil))
            record.selectedFilm[kind] = Film(week: week, opponent: rival.name,
                down: play.down, toGo: play.toGo, result: play.kind.rawValue, player: who.name,
                outside: players[outside]!.name, guardAcross: players[guardID]!.name,
                blockerOnChart: matchup.flatMap { players[$0]?.name }, chart: chart)
        }
    }
    for player in front {
        let id = player.id, line = game.players[id] ?? PlayerLine()
        precondition(line.positionSnaps(at: player.position) == snaps[id,default:0])
        precondition(line.specialSnaps ?? 0 == special[id,default:0])
        precondition(line.defensiveSacks == sacks[id,default:0])
        record.checkedFrontBoxes += 1
        record.frontJobs[id]!.scrimmage += snaps[id,default:0]
        record.frontJobs[id]!.specialTeams += special[id,default:0]
        record.frontJobs[id]!.allSacks += sacks[id,default:0]
    }
}
for (id, duty) in record.frontJobs {
    let end = career.teamStatistics?[user]?[id] ?? PlayerLine()
    let start = startingStats[id] ?? PlayerLine()
    precondition(duty.scrimmage == end.positionSnaps(at: duty.position) - start.positionSnaps(at: duty.position))
    precondition(duty.specialTeams == (end.specialSnaps ?? 0) - (start.specialSnaps ?? 0))
    precondition(duty.allSacks == end.defensiveSacks - start.defensiveSacks)
}
precondition(record.withThirdEdge == record.frontJobs.values.reduce(0) { $0 + $1.inside })
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(record).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
