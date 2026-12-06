import Foundation

enum FixtureError: Error {
    case expectedFixturePath
    case missingRetiredPlayer
    case invalidFiledExport
}

guard CommandLine.arguments.count == 2 else { throw FixtureError.expectedFixturePath }
let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
let incoming = try (Data(contentsOf: fixture) as NSData).decompressed(using: .lzma) as Data
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: directory) }
let disk = CareerDisk(directory: directory)
var career = try disk.install(disk.previewImport(incoming))
guard let retired = career.retirees?.first(where: { $0.id == 1829 && $0.athlete.name == "Pablo Andrade" }),
      career.currentPersonnel()[retired.id] == nil else {
    throw FixtureError.missingRetiredPlayer
}

let position = retired.athlete.position
let closed = InjuryRecord(year: career.year - 1, week: 5, club: retired.clubID,
                          expectedWeeks: 3, preseason: false,
                          followUp: .init(position: position, otherStarters: nil, adjustment: 0,
                                          elapsed: 3, clearance: "Week 8"))
let pending = InjuryRecord(year: career.year - 1, week: 18, club: retired.clubID,
                           expectedWeeks: 8, preseason: false,
                           followUp: .init(position: position, otherStarters: nil, adjustment: 0))
var medical = career.injuriesByPlayer ?? [:]
medical[retired.id] = [closed, pending]
career.injuriesByPlayer = medical

try disk.save(career)
let exported = try disk.export(career.id)
let document = try PropertyListSerialization.propertyList(from: exported.data, format: nil)
let transfer = CareerDisk(directory: directory.appendingPathComponent("Imported"))
let reopened = try transfer.install(transfer.previewImport(exported.data))
guard (document as? [String: Any])?["version"] as? Int == 8,
      !exported.fromBackup, reopened == career,
      try reopened.medicalArchive.filed[retired.id]?.read() == [closed],
      reopened.medicalArchive.live?[retired.id] == [pending] else { throw FixtureError.invalidFiledExport }

try ((exported.data as NSData).compressed(using: .lzma) as Data).write(to: fixture, options: .atomic)
print("Exported a version 8 fixture with Pablo Andrade's closed and pending medical reports.")
