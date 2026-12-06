import Foundation

enum FixtureError: Error { case invalidVersionOrChangedRecords }

let url = URL(fileURLWithPath: CommandLine.arguments[1])
let bytes = try (Data(contentsOf: url) as NSData).decompressed(using: .lzma) as Data
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: directory) }

let disk = CareerDisk(directory: directory)
let original = try disk.install(disk.previewImport(bytes))
try disk.save(original)
let filedURL = directory.appendingPathComponent(original.id.uuidString).appendingPathExtension("career")
let filed = try Data(contentsOf: filedURL)
let plist = try PropertyListSerialization.propertyList(from: filed, format: nil)
let reopened = try disk.resume(original.id).career
let categories: [RecordCategory] = [.passYards, .rushYards, .receivingYards, .sacks, .interceptions]
guard (plist as? [String: Any])?["version"] as? Int == 5,
      reopened.recordBook(.passYards, span: .game) == original.recordBook(.passYards, span: .game),
      reopened.clubCareerLeaders(categories, club: 0) == original.clubCareerLeaders(categories, club: 0),
      !reopened.clubCareerLeaders(categories, club: 0).isEmpty else {
    throw FixtureError.invalidVersionOrChangedRecords
}
try ((filed as NSData).compressed(using: .lzma) as Data).write(to: url, options: .atomic)
print("Verified single-game records and club career leaders across the version 5 fixture conversion")
