import Foundation

guard CommandLine.arguments.count == 3 else { fatalError("Use SAVE_DIRECTORY FIXTURE_DIRECTORY") }
let scratch = URL(fileURLWithPath: CommandLine.arguments[1], isDirectory: true)
let output = URL(fileURLWithPath: CommandLine.arguments[2], isDirectory: true)
let id = UUID(uuidString: "21329000-0000-4000-8000-000000000349")!
let rules = LeagueRules(salaryCap: 265_000, activeRoster: 52, regularSeasonGames: 21)
var career = Career(seed: 918, id: id, rules: rules)
try career.acceptJob(career.openings[0])

let disk = CareerDisk(directory: scratch)
try disk.save(career)
let saved = try disk.resume(id)
precondition(saved.notice == nil && saved.career == career && saved.career.leagueRules == rules)
let data = try disk.export(id).data
let compressed = try (data as NSData).compressed(using: .lzma) as Data
try compressed.write(to: output.appendingPathComponent("custom-league-guide.career.lzma"))
print("Verified the saved custom league before exporting its iPhone fixture.")
