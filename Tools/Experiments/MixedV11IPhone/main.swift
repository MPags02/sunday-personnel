import Foundation

enum FixtureError: Error {
    case missingFixtureArguments
    case missingArchivedGame
    case missingRetiredProspect
    case invalidMixedArchive
}

guard CommandLine.arguments.count == 3 else { throw FixtureError.missingFixtureArguments }
let input = URL(fileURLWithPath: CommandLine.arguments[1])
let destination = URL(fileURLWithPath: CommandLine.arguments[2])
let incoming = try (Data(contentsOf: input) as NSData).decompressed(using: .lzma) as Data
let scratch = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: scratch) }
let disk = CareerDisk(directory: scratch)
var career = try disk.install(disk.previewImport(incoming))
let filmID = 2025074
guard let oldGame = career.clubFilmArchive.first(where: { $0.id == filmID && $0.year < career.year }),
      !oldGame.loadPlayback().clips.isEmpty else { throw FixtureError.missingArchivedGame }
guard let player = career.retirees?.first(where: { $0.id == 1829 && $0.athlete.name == "Pablo Andrade" }),
      career.currentPersonnel()[player.id] == nil, career.market?.contracts[player.id] == nil,
      var prospect = career.prospectArchive.prospect(for: player.id) ?? career.draft?.board.first else {
    throw FixtureError.missingRetiredProspect
}
let question = "How does he recover his outside leverage?"
prospect.athlete = player.athlete
prospect.collegeClassYear = min(player.year - 1, career.year - 1)
prospect.workingClub = career.userClub
prospect.teamID = career.userClub
prospect.openQuestion = question
career.prospectArchive.record(prospect)
try disk.save(career)
let exported = try disk.export(career.id)
let document = try PropertyListSerialization.propertyList(from: exported.data, format: nil) as? [String: Any]
let transfer = CareerDisk(directory: scratch.appendingPathComponent("Reopened"))
let reopened = try transfer.install(transfer.previewImport(exported.data))
let archived = reopened.clubFilmArchive.first { $0.id == filmID }
guard document?["version"] as? Int == 11, !exported.fromBackup, reopened == career,
      archived?.hasFiledPlays == true, archived?.loadPlayback().clips == oldGame.loadPlayback().clips,
      try reopened.prospectArchive.filed[player.id]?.read(player: player.id) == prospect,
      reopened.collegeFile(for: player.id)?.openQuestion == question else {
    throw FixtureError.invalidMixedArchive
}
try ((exported.data as NSData).compressed(using: .lzma) as Data).write(to: destination, options: .atomic)
print("Verified and exported a mixed V11 fixture with game \(filmID) and scouting file \(player.id).")
