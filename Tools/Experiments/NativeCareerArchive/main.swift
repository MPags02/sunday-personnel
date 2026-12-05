import Foundation

let id = UUID(uuidString: "00000000-0000-4000-8000-000000000445")!
let args = CommandLine.arguments
let encoder = JSONEncoder()
encoder.outputFormatting = [.sortedKeys]

func folder(_ path: String) -> URL {
    URL(fileURLWithPath: path, isDirectory: true)
}

func measure(_ work: () throws -> Void) rethrows -> Double {
    let started = ProcessInfo.processInfo.systemUptime
    try work()
    return ProcessInfo.processInfo.systemUptime - started
}

struct ArchiveMeasurement: Encodable {
    let variant: String
    let completedSeasons: Int
    let version: Int
    let initialBytes: Int
    let currentBytes: Int
    let backupBytes: Int
    let firstSaveSeconds: Double
    let reopenSeconds: Double
    let warmSaveSeconds: Double
}

if args.count == 4 && args[1] == "verify" {
    let first = try CareerDisk(directory: folder(args[2])).resume(id)
    let second = try CareerDisk(directory: folder(args[3])).resume(id)
    guard first.notice == nil, second.notice == nil, first.career == second.career else {
        fatalError("The updated archives reopened with different career data")
    }
    print("Both updated archives reopened with equal complete career state.")
} else if args.count == 6 && args[1] == "measure", let age = Int(args[3]) {
    let predecessor = try CareerDisk(directory: folder(args[4])).resume(id)
    guard predecessor.notice == nil else { fatalError("The reference checkpoint required backup recovery") }
    let directory = folder(args[5])
    let writer = CareerDisk(directory: directory)
    let current = directory.appendingPathComponent(id.uuidString + ".career")
    let backup = directory.appendingPathComponent(id.uuidString + ".backup")

    let firstSave = try measure { try writer.save(predecessor.career) }
    let firstBytes = try current.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let reader = CareerDisk(directory: directory)
    var opened: (career: Career, notice: String?)?
    let open = try measure { opened = try reader.resume(id) }
    guard let opened, opened.notice == nil, opened.career == predecessor.career else {
        fatalError("The initial save did not reopen to the complete reference career")
    }
    var advanced = predecessor.career
    try advanced.advanceWeek()
    let warmSave = try measure { try writer.save(advanced) }
    let currentBytes = try current.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let backupBytes = try backup.resourceValues(forKeys: [.fileSizeKey]).fileSize!
    let final = try CareerDisk(directory: directory).resume(id)
    guard final.notice == nil, final.career == advanced, backupBytes == firstBytes else {
        fatalError("The autosave failed to preserve the current and previous checkpoints")
    }
    let document = try PropertyListSerialization.propertyList(from: Data(contentsOf: current), format: nil)
    let shape = document as? [String: Any]
    guard let version = shape?["version"] as? Int else { fatalError("Missing save version") }
    let row = ArchiveMeasurement(variant: args[2], completedSeasons: age, version: version,
                                 initialBytes: firstBytes, currentBytes: currentBytes, backupBytes: backupBytes,
                                 firstSaveSeconds: firstSave, reopenSeconds: open, warmSaveSeconds: warmSave)
    FileHandle.standardOutput.write(try encoder.encode(row))
    FileHandle.standardOutput.write(Data([10]))
} else {
    fatalError("Use measure VARIANT YEARS SOURCE OUTPUT or verify BASELINE CANDIDATE")
}
