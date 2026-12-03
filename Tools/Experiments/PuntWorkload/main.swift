import Foundation
@testable import PersonnelCore

struct Drive: Encodable {
    let club, start: Int
    var snaps = 0
    var thirdDowns = 0, thirdYards = 0, thirdConversions = 0
    var sacks = 0, offensePenalties = 0, defensePenalties = 0
    var fourthAttempts = 0, fourthConversions = 0
    var puntSpot: Int?, puntDistance: Int?
    var end = "Clock"

    mutating func record(_ play: PlayEvent) -> Bool {
        let converted = play.turnoverLostBy == nil &&
            (play.firstDown || (play.scoringTeam == club && play.points >= 6))
        switch play.kind {
        case .offensivePenalty: offensePenalties += 1
        case .defensivePenalty: defensePenalties += 1
        case .punt:
            puntSpot = play.spot
            puntDistance = play.toGo
            end = "Punt"
            return true
        case .fieldGoal, .missedKick:
            end = "Field goal attempt"
            return true
        case .kickoff:
            preconditionFailure("A kickoff separates possessions.")
        default:
            snaps += 1
            if play.kind == .sack { sacks += 1 }
            if play.down == 3 {
                thirdDowns += 1
                thirdYards += play.toGo
                thirdConversions += converted ? 1 : 0
            }
            if play.down == 4 && play.kind != .kneel && play.spike != true {
                fourthAttempts += 1
                fourthConversions += converted ? 1 : 0
            }
        }
        if play.turnoverLostBy == club { end = "Turnover" }
        else if play.points > 0 { end = play.scoringTeam == club ? "Touchdown" : "Safety" }
        else if play.down == 4 && play.detail.contains("Turnover on downs") { end = "Downs" }
        return end != "Clock"
    }
}

func possessions(_ game: GameRecord) -> [Drive] {
    var drives: [Drive] = []
    var active: Drive?
    var quarter = 1

    func finish(_ reason: String? = nil) {
        if var drive = active, drive.snaps > 0 || drive.end != "Clock" {
            if let reason { drive.end = reason }
            drives.append(drive)
        }
        active = nil
    }

    for play in game.events {
        if play.quarter != quarter, quarter == 2 || quarter == 4 { finish() }
        quarter = play.quarter
        if play.kind == .kickoff { finish(); continue }
        if let drive = active, drive.club != play.offenseID { finish("Change of possession") }
        if active == nil { active = Drive(club: play.offenseID, start: play.spot) }
        if active?.record(play) == true { finish() }
    }
    finish()
    return drives
}

struct GameSample: Encodable {
    let year, week, fixture, home, away, homePoints, awayPoints: Int
    let drives: [Drive]
    let punts: [Int: Int]
}

struct PunterSeason: Encodable {
    let player, club, seasonPunts, careerPunts: Int
    let name: String?
}

struct SeasonSample: Encodable {
    let seed: UInt64
    let year: Int
    let clubs: [String]
    let punters: [PunterSeason]
    let games: [GameSample]
}

let arguments = CommandLine.arguments
guard arguments.count == 3, let seed = UInt64(arguments[1]), let count = Int(arguments[2]), count > 0 else {
    fputs("Usage: punt-workload SEED SEASONS\n", stderr)
    exit(2)
}
var career = Career(seed: seed)
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]
var observedCareerPunts: [Int: Int] = [:]
for index in 0..<count {
    var games: [GameSample] = []
    var observedPunts: [Int: Int] = [:]
    while !career.seasonEnded {
        try career.playWeek { game, fixture, year in
            guard fixture.week <= 18 else { return }
            let drives = possessions(game)
            let kicks = game.events.filter { $0.kind == .punt }
            precondition(drives.filter { $0.end == "Punt" }.count == kicks.count, "Missing punt possession")
            var punts: [Int: Int] = [:]
            for kick in kicks {
                guard let punter = kick.carrierID else { preconditionFailure("Punt has no player credit") }
                punts[punter, default: 0] += 1
            }
            let box = game.players.compactMapValues { line in
                guard let punts = line.punting?.punts, punts > 0 else { return nil as Int? }
                return punts
            }
            precondition(punts == box, "Punt events disagree with the box score")
            for (player, total) in punts { observedPunts[player, default: 0] += total }
            games.append(GameSample(year: year, week: fixture.week, fixture: fixture.id, home: game.homeID, away: game.awayID,
                homePoints: game.homePoints, awayPoints: game.awayPoints, drives: drives, punts: punts))
        }
    }
    precondition(games.count == 272 && Set(games.map(\.fixture)).count == 272, "Expected the entire regular season")
    let seasonBox = career.statistics.compactMapValues { line in
        guard let punts = line.punting?.punts, punts > 0 else { return nil as Int? }
        return punts
    }
    precondition(seasonBox == observedPunts, "Game punts disagree with the season totals")
    for (player, punts) in observedPunts { observedCareerPunts[player, default: 0] += punts }
    let punters = observedPunts.keys.sorted().map { player in
        let archive = career.priorSeasons(player)
        let careerPunts = archive.reduce(0) { $0 + ($1.line.punting?.punts ?? 0) }
        precondition(observedCareerPunts[player] == careerPunts, "Observed punts disagree with the career archive")
        let season = archive.last { $0.year == career.year }
        precondition(season?.line.punting?.punts == observedPunts[player], "Observed punts disagree with the season archive")
        return PunterSeason(player: player, club: season?.club ?? -1, seasonPunts: observedPunts[player]!,
                           careerPunts: careerPunts, name: season?.name)
    }
    let sample = SeasonSample(seed: seed, year: career.year, clubs: career.clubs.map(\.name), punters: punters, games: games)
    FileHandle.standardOutput.write(try encoder.encode(sample))
    FileHandle.standardOutput.write(Data([10]))
    if index + 1 < count {
        try career.openRetention()
        try career.openFreeAgency()
        for _ in 0..<6 { try career.resolveMarketRound(settlingWaivers: true) }
        try career.beginDraft()
        try career.rollCalendar()
    }
}
