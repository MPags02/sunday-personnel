import Foundation
@testable import PersonnelCore

struct FiledGame: Codable {
    let home: GameClub
    let away: GameClub
    let seed: UInt64
}

let directory = URL(fileURLWithPath: CommandLine.arguments[1])
let seed = UInt64(CommandLine.arguments[2])!
var career = Career(seed: seed)
try career.acceptJob(career.openings[0])
let encoder = PropertyListEncoder()
encoder.outputFormat = .binary

for week in 1...18 {
    // Capture the game inputs after the same roster actions as Career.playWeek.
    // The score check below catches a new action or a changed random draw.
    var prepared = career
    prepared.settleWaivers()
    let invitations = prepared.openingPracticeRecruitment ? try prepared.fillRivalPracticeSquads() : []
    let vacancy = try prepared.prepareRivalRosters()
    if week.isMultiple(of: 2) && week <= 9 { prepared.runTradeDesk() }
    if vacancy || prepared.dueForUpgradeReview || prepared.market?.offers.isEmpty == false {
        try prepared.resolveMarketRound(settlingWaivers: false)
    }
    try prepared.finishPracticeInvitations(invitations)
    if week == 9 { prepared.reviewRivalQuarterbackRooms() }
    prepared.market?.recordTrainingWeek(year: prepared.year)

    var fixtures: [FiledGame] = []
    var scores: [Int: [Int]] = [:]
    for game in prepared.schedule where game.week == week && !game.played {
        let home = prepared.weeklyPlan(for: game.home, against: game.away)
        let away = prepared.weeklyPlan(for: game.away, against: game.home)
        let draw = prepared.random.next()
        var match = try FootballGame(home: home.team, away: away.team, seed: draw)
        let book = match.finish()
        fixtures.append(FiledGame(home: home.team, away: away.team, seed: draw))
        scores[game.id] = [book.homePoints, book.awayPoints]
    }
    try career.advanceWeek()
    for game in career.schedule where game.week == week {
        guard let home = game.homeScore, let away = game.awayScore,
              scores[game.id] == [home, away] else {
            fatalError("The fixture capture disagrees with the career in week \(week), game \(game.id)")
        }
    }
    let file = directory.appendingPathComponent("\(seed)-\(week).plist")
    try encoder.encode(fixtures).write(to: file, options: .withoutOverwriting)
}
