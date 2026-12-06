import Foundation

enum FixtureError: Error { case missingHonoree, unexpectedArchive }

let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
let data = try (Data(contentsOf: fixture) as NSData).decompressed(using: .lzma) as Data
let scratch = FileManager.default.temporaryDirectory
    .appendingPathComponent(UUID().uuidString, isDirectory: true)
defer { try? FileManager.default.removeItem(at: scratch) }

let disk = CareerDisk(directory: scratch)
var game = try disk.install(disk.previewImport(data))
guard let firstQuarterback = game.honorRoll(year: 2025)?.firstTeam.first(where: { $0.slot == .qb }),
      firstQuarterback.player == 2303,
      let club = game.clubs.firstIndex(where: { $0.players.contains { $0.id == firstQuarterback.player } }) else {
    throw FixtureError.missingHonoree
}
let player = firstQuarterback.player
let expectedStats = game.priorSeasons(player)
guard expectedStats.contains(where: { $0.year == 2025 }) else { throw FixtureError.missingHonoree }
game.clubs[club].players.removeAll { $0.id == player }
guard game.currentPersonnel()[player] == nil, game.retirees?.contains(where: { $0.id == player }) != true else {
    throw FixtureError.missingHonoree
}
try disk.save(game)
let saved = try Data(contentsOf: disk.directory.appendingPathComponent(game.id.uuidString).appendingPathExtension("career"))
let plist = try PropertyListSerialization.propertyList(from: saved, format: nil)
let reopened = try CareerDisk(directory: scratch).resume(game.id).career
guard (plist as? [String: Any])?["version"] as? Int == 5,
      reopened.currentPersonnel()[player] == nil,
      reopened.retirees?.contains(where: { $0.id == player }) != true,
      reopened.priorSeasons(player) == expectedStats,
      reopened.honorRoll(year: 2025)?.firstTeam.first(where: { $0.slot == .qb }) == firstQuarterback else {
    throw FixtureError.unexpectedArchive
}
try ((saved as NSData).compressed(using: .lzma) as Data).write(to: fixture, options: .atomic)
print("Verified the version 5 fixture still carries Brian Holt's ballot and season history.")
