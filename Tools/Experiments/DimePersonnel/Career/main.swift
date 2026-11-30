import Foundation
#if canImport(PersonnelCore)
@testable import PersonnelCore
#endif

struct PlayerJobs: Codable {
    var name: String, position: Position
    var snaps = 0, firstReads = 0, targets = 0, catches = 0, blitzes = 0, runContacts = 0
    var weeks: [Int] = []
}
struct Week: Codable {
    let week: Int, opponent: String, coach: String
    let snaps: Int, nickel: Int, dime: Int
    let onField: [String: Int], injuries: [String]
}
struct Audit: Codable {
    let year: Int, club: String
    var seasonBackSnaps = 0, totalSnapLines = 0, oldCoordinatorRows = 0
    var earlierCoachSnaps = 0, earlierDimeObserved = 0
    var weeks: [Week] = [], jobs: [Int: PlayerJobs] = [:], coachReport: [String] = []
}

let folder = URL(fileURLWithPath: CommandLine.arguments[1])
let saved = CareerDisk(directory: folder)
let files = try saved.ids()
var career: Career
if let id = files.first {
    career = try saved.load(id)
} else {
    career = Career(seed: 76_214)
    try career.acceptJob(career.openings[0])
    try saved.save(career)
}
let user = career.userClub!
let year = career.year
let firstSimulatedWeek = career.week
precondition((1...18).contains(firstSimulatedWeek))
let oldCalls = career.staffMember(.defense, club: user)?.defensiveCallRecords ?? []
var audit = Audit(year: year, club: career.clubs[user].name)
audit.oldCoordinatorRows = oldCalls.count
var season = [Int: Int]()
var seasonSkills = [Int: Position]()
let previousSeasonLines = career.teamStatistics?[user] ?? [:]
let previousRecord = oldCalls.last.flatMap { $0.year == year ? $0 : nil }
let previousGames = previousRecord?.games ?? 0
var nickel = previousRecord?.calls.nickel ?? 0
var dime = previousRecord?.calls.dime?.plays ?? 0
var observed = previousRecord?.calls.dime?.observed ?? 0
var snaps = previousRecord?.calls.snaps ?? 0
audit.earlierCoachSnaps = snaps
audit.earlierDimeObserved = observed
while career.week <= 18 {
    let week = career.week
    let fixture = career.schedule.first { $0.week == week && $0.includes(user) }
    try career.advanceWeek()
    if [5, 10, 15, 18].contains(week) {
        try saved.save(career)
        career = try CareerDisk(directory: folder).load(career.id)
    }
    guard let fixture else { continue }
    let game = career.latestGame!
    let players = Dictionary(uniqueKeysWithValues: career.clubs.flatMap(\.players).map { ($0.id,$0) })
    var backsInBox = [Int:Int]()
    var six = 0, five = 0, plays = 0
    var entered = [String: Int](), hurt = [String]()
    for play in game.events {
        if let id = play.injuredID, let who = players[id] { hurt.append(who.name) }
        if let extra = play.scrimmageTry {
            // A defensive score can reverse the teams on the conversion. Resolve membership by ID.
            for id in extra.offense + extra.defense { backsInBox[id, default: 0] += 1 }
        }
        if [.kickoff, .punt, .fieldGoal, .missedKick].contains(play.kind) { continue }
        for id in play.offensiveUnit + play.defensiveUnit { backsInBox[id, default: 0] += 1 }
        guard play.offenseID != user, play.spike != true, let personnel = play.personnel,
              [.run,.completion,.incompletion,.interception,.sack,.scramble,.fumble].contains(play.kind) else { continue }
        plays += 1
        if personnel.dimeBack == nil {
            if personnel.nickel { five += 1 }
            continue
        }
        six += 1
        let id = play.defensiveUnit[5], who = players[id]!
        precondition(personnel.dimeBack == who.position)
        precondition(Set(play.defensiveUnit).count == 11)
        precondition(play.defensiveUnit.compactMap { players[$0]?.position }.filter { $0 == .s || $0 == .cb }.count == 6)
        var job = audit.jobs[id] ?? PlayerJobs(name: who.name, position: who.position)
        job.snaps += 1
        if play.pass != nil && play.coverID == id {
            job.firstReads += 1
            if let target = play.targetID, target == play.firstReadID {
                job.targets += 1
                if play.kind == .completion { job.catches += 1 }
            }
        }
        if play.pass?.blitz?.rusherID == id { job.blitzes += 1 }
        if play.firstRunContact?.defenderID == id { job.runContacts += 1 }
        if job.weeks.last != week { job.weeks.append(week) }
        audit.jobs[id] = job
        entered[who.name, default: 0] += 1
    }
    for player in career.clubs[user].players where player.position == .cb || player.position == .s {
        let id = player.id
        let count = game.players[id]?.positionSnaps(at: player.position) ?? 0
        precondition(count == backsInBox[id, default: 0])
        audit.totalSnapLines += 1
        audit.seasonBackSnaps += count
        season[id, default: 0] += count
        seasonSkills[id] = player.position
    }
    let dc = career.staffMember(.defense, club: user)!
    let record = dc.defensiveCallRecords!.last!
    snaps += plays
    observed += plays
    nickel += five
    dime += six
    precondition(record.calls.snaps == snaps && record.calls.nickel == nickel)
    precondition(record.calls.dime?.plays == dime && record.calls.dime?.observed == observed)
    audit.weeks.append(Week(week: week, opponent: career.clubs[user == fixture.home ? fixture.away : fixture.home].name,
                           coach: dc.name, snaps: plays, nickel: five, dime: six, onField: entered, injuries: hurt))
}
precondition(audit.weeks.count + previousGames == 17 && audit.jobs.count >= 1)
for (id,count) in season {
    let pos = seasonSkills[id]!
    let prior = previousSeasonLines[id]?.positionSnaps(at: pos) ?? 0
    precondition(count + prior == (career.teamStatistics?[user]?[id]?.positionSnaps(at: pos) ?? 0))
}
let current = career.staffMember(.defense, club: user)!
for older in oldCalls where older.year < year {
    precondition(current.defensiveCallRecords!.contains(older))
}
audit.coachReport = career.recordedDefense(for: current)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted,.sortedKeys]
try encoder.encode(audit).write(to: URL(fileURLWithPath: CommandLine.arguments[2]))
