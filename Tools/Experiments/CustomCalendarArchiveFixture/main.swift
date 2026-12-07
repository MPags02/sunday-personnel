import Foundation

struct SavedWeek: Codable {
    let year, week, game, player: Int
    let playerName: String
}

guard CommandLine.arguments.count == 3 else { fatalError("Use SAVE_DIRECTORY FIXTURE_DIRECTORY") }
let scratch = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let id = UUID(uuidString: "21329000-0000-4000-8000-000000000329")!
var career = Career(seed: 918, id: id, rules: LeagueRules(regularSeasonGames: 21))
let club = career.openings[0]
try career.acceptJob(club)
career.staffOffice?.secureJob = true
let completedYear = career.year
while !career.seasonEnded {
    try autoreleasepool { try career.advanceWeek() }
}
try career.openRetention()
try career.openFreeAgency()
try career.resolveMarketRound()
try career.beginDraft()
while career.market?.phase == .draft {
    guard let prospect = career.draft?.board.first(where: { $0.teamID == nil }) else {
        fatalError("An available prospect is required for the user pick")
    }
    try career.chooseProspect(prospect.id)
}
try career.completeCampRoster(for: club)
try career.startNextSeason()
precondition(career.regularSeasonWeeks == 21 && career.week == 1 && career.year == completedYear + 1)

// A completed medical report for a retired player requires the V8 encoder.
var draw = RandomSource(seed: 329)
let retired = RosterFactory.athlete(id: 880_329, position: .wr, age: 39, level: 65, random: &draw)
let report = InjuryRecord(year: completedYear, week: 19, club: club, expectedWeeks: 2, preseason: false,
                          followUp: .init(position: .wr, otherStarters: nil, adjustment: 0, clearance: "Week 21"))
career.retirees = (career.retirees ?? []) + [.init(athlete: retired, clubID: club, year: completedYear)]
var injuries = career.injuriesByPlayer ?? [:]
injuries[retired.id] = [report]
career.injuriesByPlayer = injuries

try CareerDisk(directory: scratch).save(career)
let disk = CareerDisk(directory: scratch)
let file = scratch.appendingPathComponent(id.uuidString).appendingPathExtension("career")
let contents = try Data(contentsOf: file)
let envelope = try PropertyListSerialization.propertyList(from: contents, format: nil) as? [String: Any]
precondition(envelope?["version"] as? Int == 8, "The fixture must use the V8 encoder")
let saved = try disk.resume(id)
precondition(saved.notice == nil && saved.career.regularSeasonWeeks == 21 && saved.career.year == completedYear + 1)
let savedReport = try saved.career.medicalArchive.filed[retired.id]?.read()
precondition(savedReport == [report])
guard let entry = saved.career.clubFilmArchive.last(where: {
    $0.week == 21 && $0.year == completedYear && ($0.home == club || $0.away == club)
}), let book = entry.gameBook?.read() else {
    fatalError("The saved club's Week 21 film and box are required")
}
let away = entry.away == club
let players = away ? book.away : book.home
guard let player = players.first(where: { $0.age != nil && $0.position != nil }) else {
    fatalError("The saved box needs a player card with its original age and position")
}
let face = PlayerCardFace(archived: player, career: id, club: saved.career.clubs[club].name, entry: entry, away: away,
                          regularSeasonWeeks: saved.career.regularSeasonWeeks)
precondition(face?.context == "Week 21")
let expected = SavedWeek(year: entry.year, week: entry.week, game: entry.id, player: player.id, playerName: player.name)
let data = try disk.export(id).data
let compressed = try (data as NSData).compressed(using: .lzma) as Data
try compressed.write(to: output.appendingPathComponent("calendar-week-21.career.lzma"))
try JSONEncoder().encode(expected).write(to: output.appendingPathComponent("calendar-week-21.json"))
print("Verified \(expected.year) Week \(expected.week), game \(expected.game), from a restored V8 21-game career.")
