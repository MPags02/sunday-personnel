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
let closedYear = legacy.year - 1
let currentYear = legacy.year
guard let oldRows = legacy.market?.transactions(in: closedYear), !oldRows.isEmpty,
      let recentRows = legacy.market?.transactions(in: currentYear), !recentRows.isEmpty else {
    throw FixtureError.invalidFiledExport
}

try disk.save(legacy)
let exported = try disk.export(legacy.id)
let document = try PropertyListSerialization.propertyList(from: exported.data, format: nil)
let transfer = CareerDisk(directory: directory.appendingPathComponent("Imported"))
let reopened = try transfer.install(transfer.previewImport(exported.data))
guard (document as? [String: Any])?["version"] as? Int == 7,
      !exported.fromBackup, reopened == legacy,
      reopened.market?.transactions(in: closedYear) == oldRows,
      reopened.market?.transactions(in: currentYear) == recentRows else { throw FixtureError.invalidFiledExport }

try ((exported.data as NSData).compressed(using: .lzma) as Data).write(to: fixture, options: .atomic)
print("Exported and reimported the version 7 fixture with \(oldRows.count) closed and \(recentRows.count) current transactions.")
