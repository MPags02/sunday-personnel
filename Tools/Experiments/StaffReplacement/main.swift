import Foundation
@testable import PersonnelCore

// Usage: replay PRE_RETENTION_DIRECTORY WEEK_ONE_DIRECTORY CLUB CANDIDATE DRAWS OUT.json
func readCareer(_ directory: String) throws -> Career {
    let disk = CareerDisk(directory: URL(fileURLWithPath: directory))
    let ids = try disk.ids()
    precondition(ids.count == 1)
    return try disk.load(ids[0])
}

func enteringGames(_ opening: Career) throws -> Career {
    var state = opening
    state.settleWaivers()
    let invitations = state.openingPracticeRecruitment ? try state.fillRivalPracticeSquads() : []
    let vacancy = try state.prepareRivalRosters()
    if state.week.isMultiple(of: 2) && state.week <= 9 { state.runTradeDesk() }
    if vacancy || state.dueForUpgradeReview || state.market?.offers.isEmpty == false {
        try state.resolveMarketRound(settlingWaivers: false)
    }
    try state.finishPracticeInvitations(invitations)
    if state.week == 9 { state.reviewRivalQuarterbackRooms() }
    state.market?.recordTrainingWeek(year: state.year, clubs: state.clubs)
    state.recordInstructionWeek()
    return state
}

struct Totals: Encodable {
    var points = 0, allowed = 0, attempts = 0, passingYards = 0, sacks = 0, rushes = 0, rushingYards = 0
    var punts = 0, net = 0, expectedNet = 0, insideTwenty = 0
    var returningPlayers = [String: [String: Int]]()
    mutating func record(_ game: GameRecord, club: GameClub, home: Bool, returning: Set<Int>) {
        points += home ? game.homePoints : game.awayPoints
        allowed += home ? game.awayPoints : game.homePoints
        for person in club.players {
            guard let line = game.players[person.id] else { continue }
            attempts += line.attempts
            passingYards += line.passYards
            sacks += line.sacksTaken
            rushes += line.rushes
            rushingYards += line.rushYards
            if let punt = line.punting {
                punts += punt.punts
                net += punt.net
                expectedNet += punt.expectedNet
                insideTwenty += punt.insideTwenty
            }
            if returning.contains(person.id) {
                let role: [String: Int]
                switch person.position {
                case .qb: role = ["attempts": line.attempts, "passYards": line.passYards, "sacks": line.sacksTaken]
                case .wr: role = ["targets": line.targets, "catches": line.catches, "receivingYards": line.receivingYards]
                case .edge: role = ["pressures": line.pressures, "rushOpportunities": line.film?.rushOpportunities ?? 0]
                case .p: role = ["punts": line.punting?.punts ?? 0, "net": line.punting?.net ?? 0, "insideTwenty": line.punting?.insideTwenty ?? 0]
                default: role = ["targetsAgainst": line.film?.timesTargeted ?? 0, "catchesAgainst": line.film?.catchesAllowed ?? 0]
                }
                var counts = returningPlayers[person.name, default: [:]]
                for (key, value) in role { counts[key, default: 0] += value }
                returningPlayers[person.name] = counts
            }
        }
    }
}

struct PairedWeek: Encodable {
    let week, opponent, actualFor, actualAgainst, draws: Int
    let staff: String
    let alternative: String
    let original, counterfactual: Totals
}

let args = CommandLine.arguments
let before = try readCareer(args[1])
var career = try readCareer(args[2])
let club = Int(args[3])!, alternateID = Int(args[4])!, draws = Int(args[5])!
let alternate = before.staffOffice!.candidates.first { $0.id == alternateID }!
let role = alternate.role
precondition([StaffRole.offense, .defense, .special].contains(role))
let incumbent = career.staffMember(role, club: club)!
let positions: [Position] = role == .special ? [.p] : (role == .offense ? [.qb, .wr] : [.edge, .cb])
let returning = Set(positions.compactMap { position in
    let older = Set(before.clubs[club].players.filter { $0.position == position }.map(\.id))
    return career.clubs[club].players.filter { older.contains($0.id) }.max {
        (before.statistics[$0.id]?.snaps ?? 0) < (before.statistics[$1.id]?.snaps ?? 0)
    }?.id
})
let funding = before.staffOffice!.budgets[club] - before.staffOffice!.payroll(at: club)
    + before.staffMember(role, club: club)!.salary
precondition(alternate.salary <= funding)
if role == .offense { precondition(career.staffOffice!.offensiveCaller(at: club)?.id == incumbent.id) }
var rows: [PairedWeek] = []
while career.week <= 18 {
    let week = career.week
    guard let fixture = career.matchup(for: club) else { try career.advanceWeek(); continue }
    let entering = try enteringGames(career)
    let isHome = fixture.home == club
    let rival = isHome ? fixture.away : fixture.home
    var alternative = entering
    let index = alternative.staffOffice!.staffs[club].firstIndex { $0.role == role }!
    alternative.staffOffice!.staffs[club][index] = alternate
    alternative.refreshScheme(club)
    // Equal installation familiarity isolates each caller and his instructions at this real roster.
    alternative.clubs[club].plan.offensiveFamiliarity = entering.clubs[club].plan.offensiveFamiliarity
    alternative.clubs[club].plan.defensiveFamiliarity = entering.clubs[club].plan.defensiveFamiliarity
    let states = [entering, alternative]
    var results = [Totals(), Totals()]
    for variant in states.indices {
        let state = states[variant]
        let home = state.weeklyPlan(for: fixture.home, against: fixture.away).team
        let away = state.weeklyPlan(for: fixture.away, against: fixture.home).team
        for draw in 0..<draws {
            let seed = UInt64(921_027 + fixture.id * 13_139 + draw * 71)
            var game = try FootballGame(home: home, away: away, seed: seed)
            results[variant].record(game.finish(), club: isHome ? home : away, home: isHome, returning: returning)
        }
    }
    try career.advanceWeek()
    let played = career.schedule.first { $0.id == fixture.id }!
    rows.append(PairedWeek(week: week, opponent: rival,
                           actualFor: isHome ? played.homeScore! : played.awayScore!,
                           actualAgainst: isHome ? played.awayScore! : played.homeScore!, draws: draws,
                           staff: incumbent.name, alternative: alternate.name,
                           original: results[0], counterfactual: results[1]))
}
precondition(rows.count == 17)
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
try encoder.encode(rows).write(to: URL(fileURLWithPath: args[6]), options: .atomic)
