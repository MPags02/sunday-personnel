import Foundation

enum FixtureError: Error {
    case expectedFixturePath
    case invalidFiledExport
}

guard CommandLine.arguments.count == 2 else { throw FixtureError.expectedFixturePath }
let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
let incoming = try (Data(contentsOf: fixture) as NSData).decompressed(using: .lzma) as Data
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: directory) }
let disk = CareerDisk(directory: directory)
let legacy = try disk.install(disk.previewImport(incoming))
try disk.save(legacy)
let exported = try disk.export(legacy.id)
let document = try PropertyListSerialization.propertyList(from: exported.data, format: nil)
let transfer = CareerDisk(directory: directory.appendingPathComponent("Imported"))
let reopened = try transfer.install(transfer.previewImport(exported.data))
guard (document as? [String: Any])?["version"] as? Int == 8,
      !exported.fromBackup, reopened == legacy, !reopened.historyArchive.filed.isEmpty,
      reopened.statSeasons == legacy.statSeasons,
      reopened.historyArchive.filed[1829] != nil, reopened.latestStatSeason(for: 1829)?.year == 2025
else { throw FixtureError.invalidFiledExport }

try ((exported.data as NSData).compressed(using: .lzma) as Data).write(to: fixture, options: .atomic)
print("Exported and reimported the version 8 fixture with \(reopened.historyArchive.filed.count) filed retiree histories.")
