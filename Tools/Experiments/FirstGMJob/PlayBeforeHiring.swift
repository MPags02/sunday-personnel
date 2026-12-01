// Research-only Week 1 interview save. Build against a testing-enabled release PersonnelCore.
// PlayBeforeHiring SEED OUTPUT_DIRECTORY
import Foundation
@testable import PersonnelCore

let seed = UInt64(CommandLine.arguments[1])!
let directory = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let disk = CareerDisk(directory: directory)
let existingFiles = try disk.ids()
precondition(existingFiles.isEmpty)
let started = Date()
var league = Career(seed: seed, year: 2025)
// The existing calendar needs one featured club. It is ineligible for the incoming GM's jobs.
let featured = league.openings[1]
try league.acceptJob(featured)
league.staffOffice?.secureJob = true
while !league.seasonEnded { try league.advanceWeek() }
let regularAndPlayoffs = Date()
try league.openRetention()
try league.openFreeAgency()
for _ in 0..<6 { try league.resolveMarketRound() }
// With no GM at the draft desk, every club uses its existing rival draft evaluator.
league.changeScoutingOffice(to: nil, previous: featured)
league.userClub = nil
try league.beginDraft()
precondition(league.market?.phase == .camp && league.draft?.selected.count == 224)
league.userClub = featured
try league.finishPreseason()
try league.completeCampRoster(for: featured)
try league.startNextSeason()
let openingDay = Date()
let finish = league.history.last!
precondition(league.year == 2026 && league.week == 1 && finish.year == 2025)
let vacancies = league.offices.filter {
    $0.id != featured && $0.reason.hasPrefix("Ownership opened the job after a ")
}.sorted {
    if $0.targetWins == $1.targetWins { return $0.id < $1.id }
    return $0.targetWins < $1.targetWins
}
// A measured limitation: a single winter may produce fewer than three reviewed vacancies.
// Preserve the real openings even when this yields fewer than the shipped job screen.
let chosen = vacancies.count < 3 ? vacancies : [vacancies[0], vacancies[vacancies.count / 2], vacancies[vacancies.count - 1]]
league.changeScoutingOffice(to: nil, previous: featured)
league.userClub = nil
league.staffOffice?.jobs = []
league.staffOffice?.secureJob = false
league.openings = chosen.map(\.id)
league.latestGame = nil
league.tradeInbox = nil
league.lastTradeArrival = nil
league.calendarNotice = nil
league.calendarEvents = nil
// The featured club had private gamebook detail. Retain the league championship in this prototype.
league.filmArchive = league.filmArchive?.filter { $0.week == 22 }
precondition(league.gmHistory.tenures.isEmpty && league.gmHistory.otherEvents.isEmpty)
try disk.save(league)
let restored = try disk.load(league.id)
precondition(restored.openings == league.openings && restored.userClub == nil)
for opening in chosen {
    var hired = restored
    try hired.acceptJob(opening.id)
    let record = hired.gmHistory.tenures
    precondition(record.count == 1 && record[0].regularSeason == "No games played" && record[0].firstYear == 2026)
    precondition(hired.lastSeasonWins(for: opening.id) == finish.standings.first { $0.id == opening.id }!.wins)
}
let elapsed = Date().timeIntervalSince(started)
print("seed", seed, "career", restored.id.uuidString, "featured", featured, "vacancies", vacancies.count, "interviews", restored.openings)
print("seconds: games", regularAndPlayoffs.timeIntervalSince(started), "offseason", openingDay.timeIntervalSince(regularAndPlayoffs), "total with save and load", elapsed)
