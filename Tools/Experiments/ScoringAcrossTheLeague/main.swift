import Foundation
@testable import PersonnelCore

struct ClubScoring: Codable {
    let club: String
    var points = 0, passTD = 0, rushTD = 0, passYards = 0, rushYards = 0
    var attempts = 0, completions = 0, carries = 0, interceptions = 0, sacks = 0
    var fg = 0, fgAttempts = 0, pat = 0, patAttempts = 0, punts = 0
    mutating func record(_ p: PlayerLine) {
        passTD += p.passTD; rushTD += p.rushTD
        passYards += p.passYards; rushYards += p.rushYards
        attempts += p.attempts; completions += p.completions
        carries += p.rushes; interceptions += p.interceptions; sacks += p.sacksTaken
        fg += p.fieldGoals; fgAttempts += p.fieldGoalAttempts
        pat += p.kickScoring?.extraPoints ?? 0; patAttempts += p.kickScoring?.extraPointAttempts ?? 0
        punts += p.punting?.punts ?? 0
    }
}

struct Possession: Codable {
    var club: Int
    var firstSpot: Int
    var reachedTwenty = false
    var snaps = 0
    var outcome = "end of period or possession"
}

func possessions(_ game: GameRecord) -> [Possession] {
    var result = [Possession]()
    var drive: Possession?
    var previousQuarter = 1
    func end(_ outcome: String? = nil) {
        guard var finished = drive else { return }
        if let outcome { finished.outcome = outcome }
        result.append(finished)
        drive = nil
    }
    for play in game.events {
        if (previousQuarter == 2 && play.quarter >= 3) || (previousQuarter <= 4 && play.quarter > 4) { end() }
        previousQuarter = play.quarter
        if play.kind == .kickoff { end(); continue }
        if let d = drive, d.club != play.offenseID { end() }
        if drive == nil { drive = Possession(club: play.offenseID, firstSpot: play.spot) }
        if play.spot >= 80 { drive?.reachedTwenty = true }
        if ![.offensivePenalty,.defensivePenalty,.punt,.fieldGoal,.missedKick].contains(play.kind) { drive?.snaps += 1 }
        if play.kind == .fieldGoal { end("field goal") }
        else if play.kind == .missedKick { end("missed field goal") }
        else if play.kind == .punt { end("punt") }
        else if play.points >= 6 && play.scoringTeam == play.offenseID { end("offensive touchdown") }
        else if play.turnoverLostBy == play.offenseID { end("turnover") }
        else if play.points > 0 { end("opponent score") }
        else if play.down == 4 && !play.firstDown && ![.offensivePenalty,.defensivePenalty].contains(play.kind) {
            end("fourth down stopped")
        }
    }
    end()
    return result
}

struct Season: Codable {
    let seed: UInt64
    let user: Int
    let clubs: [ClubScoring]
    let featuredDrives: [String:Int]
    let featuredDrivesStartingInsideTwenty: [String:Int]
    let featuredDrivesSnappingInRedZone: [String:Int]
    let featuredGames: Int
}

let count = Int(CommandLine.arguments[1])!
let firstSeed = UInt64(CommandLine.arguments[2])!
let file = URL(fileURLWithPath: CommandLine.arguments[3])
let encoder = JSONEncoder()
encoder.outputFormatting = .sortedKeys
var seasons = [Season]()
for index in 0..<count {
    let seed = firstSeed + UInt64(index) * 157
    var career = Career(seed: seed)
    let club = career.openings[index % 3]
    try career.acceptJob(club)
    var chart = [String:Int](), deep = [String:Int](), redZone = [String:Int](), featured = 0
    while career.week <= 18 {
        let played = career.schedule.contains { $0.week == career.week && $0.includes(club) }
        try career.advanceWeek()
        if played, let game = career.latestGame {
            featured += 1
            for drive in possessions(game) {
                chart[drive.outcome,default:0] += 1
                if drive.firstSpot <= 20 { deep[drive.outcome,default:0] += 1 }
                if drive.reachedTwenty { redZone[drive.outcome,default:0] += 1 }
            }
        }
    }
    let games = career.schedule.filter { $0.week <= 18 }
    precondition(games.count == 272 && featured == 17)
    let clubs = career.clubs.map { team in
        var totals = ClubScoring(club: team.name)
        let schedule = games.filter { $0.includes(team.id) }
        precondition(schedule.count == 17)
        totals.points = schedule.reduce(0) { $0 + ($1.home == team.id ? $1.homeScore! : $1.awayScore!) }
        for line in career.teamStatistics![team.id]!.values { totals.record(line) }
        return totals
    }
    seasons.append(Season(seed: seed, user: club, clubs: clubs, featuredDrives: chart,
                          featuredDrivesStartingInsideTwenty: deep,
                          featuredDrivesSnappingInRedZone: redZone, featuredGames: featured))
}
try encoder.encode(seasons).write(to: file)
