import Foundation
@testable import PersonnelCore

struct Season: Encodable {
    let seed: UInt64
    var games = 0, interceptedPasses = 0, attemptsToReturn = 0, returnTouchdowns = 0
    var eligibleFollowingSnaps = 0, throwingClubKeptPossession = 0, twoTurnoverDescriptions = 0
    var allOrdinaryFumbleEvents = 0
}

var results: [Season] = []
for arg in CommandLine.arguments.dropFirst() {
    let seed = UInt64(arg)!
    var league = try Career.firstAppointment(seed: seed)
    try league.acceptJob(league.openings[0])
    var season = Season(seed: seed)
    while league.week <= 18 {
        for fixture in league.schedule where fixture.week == league.week {
            let home = league.weeklyPlan(for: fixture.home, against: fixture.away).team
            let away = league.weeklyPlan(for: fixture.away, against: fixture.home).team
            var game = try FootballGame(home: home, away: away, seed: seed * 1_000_003 + UInt64(fixture.id))
            let book = game.finish()
            season.games += 1
            for (index, event) in book.events.enumerated() {
                if event.kind == .fumble { season.allOrdinaryFumbleEvents += 1 }
                guard event.kind == .interception || event.pass?.result == .intercepted else { continue }
                season.interceptedPasses += 1
                if event.returnerID != nil { season.attemptsToReturn += 1 }
                if event.kind == .fumble || event.detail.lowercased().contains("fumbl") {
                    season.twoTurnoverDescriptions += 1
                }
                if event.points > 0 {
                    if event.points >= 6 { season.returnTouchdowns += 1 }
                    continue
                }
                guard index + 1 < book.events.count else { continue }
                let next = book.events[index + 1]
                guard next.quarter == event.quarter, next.kind != .kickoff else { continue }
                season.eligibleFollowingSnaps += 1
                if next.offenseID == event.offenseID { season.throwingClubKeptPossession += 1 }
            }
        }
        try league.advanceWeek()
    }
    precondition(season.games == 272)
    results.append(season)
}
let encoder = JSONEncoder()
encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
FileHandle.standardOutput.write(try encoder.encode(results))
