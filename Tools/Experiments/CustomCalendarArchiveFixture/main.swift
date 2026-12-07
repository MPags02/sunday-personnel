import Foundation

struct SavedWeek: Codable {
    let year, week, game: Int
}

guard CommandLine.arguments.count == 3 else { fatalError("Use SAVE_DIRECTORY FIXTURE_DIRECTORY") }
let scratch = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let id = UUID(uuidString: "21329000-0000-4000-8000-000000000329")!
var career = Career(seed: 918, id: id, rules: LeagueRules(regularSeasonGames: 21))
let club = career.openings[0]
try career.acceptJob(club)
career.staffOffice?.secureJob = true
for _ in 0..<21 {
    try autoreleasepool { try career.advanceWeek() }
}
precondition(career.regularSeasonWeeks == 21 && career.week == 22)

let disk = CareerDisk(directory: scratch)
try disk.save(career)
let saved = try disk.resume(id)
precondition(saved.notice == nil && saved.career == career)
guard let entry = saved.career.clubFilmArchive.last(where: {
    $0.week == 21 && $0.year == career.year && ($0.home == club || $0.away == club)
}), entry.gameBook?.read() != nil else {
    fatalError("The saved club's Week 21 film and box are required")
}
let expected = SavedWeek(year: entry.year, week: entry.week, game: entry.id)
let data = try disk.export(id).data
let compressed = try (data as NSData).compressed(using: .lzma) as Data
try compressed.write(to: output.appendingPathComponent("calendar-week-21.career.lzma"))
try JSONEncoder().encode(expected).write(to: output.appendingPathComponent("calendar-week-21.json"))
print("Verified \(expected.year) Week \(expected.week), game \(expected.game), from a restored 21-game career.")
