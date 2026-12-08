import Foundation

enum BackupImportTrace {
    static var scans = 0
}

struct RecoverySample: Encodable {
    let previewSeconds: Double
    let installSeconds: Double
    let previewScans: Int
    let totalScans: Int
    let archiveBytes: Int
}

let arguments = CommandLine.arguments
precondition(arguments.count == 4)
let fixture = try Data(contentsOf: URL(fileURLWithPath: arguments[1]))
let source = try (fixture as NSData).decompressed(using: .lzma) as Data
let directory = URL(fileURLWithPath: arguments[2], isDirectory: true)
let disk = CareerDisk(directory: directory)
let first = try autoreleasepool { try disk.install(disk.previewImport(source)) }
let base = directory.appendingPathComponent(first.id.uuidString)
let primary = base.appendingPathExtension("career")
let backup = base.appendingPathExtension("backup")
try source.write(to: backup)
try Data([0]).write(to: primary)
disk.closeSession()

BackupImportTrace.scans = 0
let previewStart = DispatchTime.now().uptimeNanoseconds
let incoming = try autoreleasepool { try disk.previewImport(source) }
let previewTime = Double(DispatchTime.now().uptimeNanoseconds - previewStart) / 1e9
let previewScans = BackupImportTrace.scans
precondition(incoming.replacesLocal && !incoming.matchesLocal)
let installStart = DispatchTime.now().uptimeNanoseconds
let restored = try autoreleasepool { try disk.install(incoming, replacing: true) }
let installTime = Double(DispatchTime.now().uptimeNanoseconds - installStart) / 1e9
let totalScans = BackupImportTrace.scans
let primaryBytes = try Data(contentsOf: primary)
let backupBytes = try Data(contentsOf: backup)
precondition(restored == first && primaryBytes == source && backupBytes == source)
let sample = RecoverySample(previewSeconds: previewTime, installSeconds: installTime,
                            previewScans: previewScans, totalScans: totalScans, archiveBytes: source.count)
try JSONEncoder().encode(sample).write(to: URL(fileURLWithPath: arguments[3]))
