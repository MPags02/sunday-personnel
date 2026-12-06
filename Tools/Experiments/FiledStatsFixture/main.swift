import Foundation

enum FixtureError: Error {
    case expectedFixturePath
    case invalidFiledExport
    case missingRetiredPlayer
}

guard CommandLine.arguments.count == 2 else { throw FixtureError.expectedFixturePath }
let fixture = URL(fileURLWithPath: CommandLine.arguments[1])
let incoming = try (Data(contentsOf: fixture) as NSData).decompressed(using: .lzma) as Data
let directory = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
defer { try? FileManager.default.removeItem(at: directory) }
let disk = CareerDisk(directory: directory)
var legacy = try disk.install(disk.previewImport(incoming))
guard let player = legacy.retirees?.first(where: { $0.athlete.name == "Pablo Andrade" }), var market = legacy.market else {
    throw FixtureError.missingRetiredPlayer
}
var wire = market.transactionSeasons ?? [:]
let filedYear = legacy.year - 2
wire[filedYear, default: []].append(LeagueTransaction(phase: .season, week: 4,
    summary: "Pablo Andrade signed his first reserve contract.", clubIDs: [player.clubID], playerIDs: [player.id]))
market.transactionSeasons = wire
legacy.market = market
var injuries = legacy.injuriesByPlayer ?? [:]
let medicalYear = min(filedYear, player.year - 1, (injuries[player.id]?.first?.year ?? legacy.year) - 1)
let injury = InjuryRecord(year: medicalYear, week: 4, club: player.clubID, expectedWeeks: 7, preseason: false,
                          followUp: .init(position: player.athlete.position, otherStarters: nil, adjustment: 0,
                                          elapsed: 7, clearance: "Week 11"))
injuries[player.id, default: []].insert(injury, at: 0)
legacy.injuriesByPlayer = injuries
try disk.save(legacy)
let exported = try disk.export(legacy.id)
let document = try PropertyListSerialization.propertyList(from: exported.data, format: nil)
let transfer = CareerDisk(directory: directory.appendingPathComponent("Imported"))
let reopened = try transfer.install(transfer.previewImport(exported.data))
let chart = reopened.receivingAlignmentFile(for: 2913)
guard (document as? [String: Any])?["version"] as? Int == 8,
      !exported.fromBackup, reopened == legacy, !reopened.historyArchive.filed.isEmpty,
      reopened.statSeasons == legacy.statSeasons,
      chart.first(where: { $0.title == "2025" })?.rows == [
          "Outside · 124/176 caught · 1329 yd", "Slot · 26/42 caught · 253 yd"
      ],
      chart.first(where: { $0.title == "2025 · Channel Bay Otters" })?.rows == [
          "Outside · 119/169 caught · 1206 yd", "Slot · 22/33 caught · 198 yd"
      ],
      reopened.historyArchive.filed[250]?.contains(2025) == true,
      reopened.historyArchive.filed[309]?.contains(2025) == true,
      reopened.receivingAlignmentRows(for: 309, season: 2025) == [
          "Outside · 54/82 caught · 593 yd", "Slot · 7/10 caught · 91 yd"
      ],
      reopened.playerStatSeasons(250).contains(where: { $0.year == 2025 }),
      try reopened.medicalArchive.filed[player.id]?.read().contains(injury) == true,
      reopened.hasMedicalHistory(for: player.id),
      reopened.medicalHistory(for: player.id).contains(where: { $0.contains("Cleared · Week 11") }),
      reopened.market?.transactions(in: filedYear)?.last?.playerIDs == [player.id],
      reopened.playerMoves(player.id).contains("\(filedYear) · Week 4 · Pablo Andrade signed his first reserve contract.")
    else { throw FixtureError.invalidFiledExport }

try ((exported.data as NSData).compressed(using: .lzma) as Data).write(to: fixture, options: .atomic)
print("Exported and reimported the version 8 fixture with \(reopened.historyArchive.filed.count) filed retiree histories.")
