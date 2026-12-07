import Foundation

enum ShelfExportTrace {
    static var decodes = 0
}

struct ExportTrial: Encodable {
    let firstSeconds: Double
    let firstDecodes: Int
    let newlyClosedSeconds: Double
    let newlyClosedDecodes: Int
    let exportedBytes: Int
}

func timedExport(_ disk: CareerDisk, id: UUID, expected: Data) throws -> (seconds: Double, decodes: Int) {
    ShelfExportTrace.decodes = 0
    let start = DispatchTime.now().uptimeNanoseconds
    let result = try disk.export(id)
    let time = Double(DispatchTime.now().uptimeNanoseconds - start) / 1_000_000_000
    precondition(result.data == expected && !result.fromBackup)
    return (time, ShelfExportTrace.decodes)
}

let args = CommandLine.arguments
precondition(args.count == 4)
let directory = URL(fileURLWithPath: args[2], isDirectory: true)
let disk = CareerDisk(directory: directory)
if args[1] == "prepare" {
    let source = try Data(contentsOf: URL(fileURLWithPath: args[3]))
    let fixture = try (source as NSData).decompressed(using: .lzma) as Data
    let original = try disk.install(try disk.previewImport(fixture))
    try disk.save(original)
    let saved = try disk.export(original.id)
    precondition(saved.data.count > 1_000_000)
    let envelope = try PropertyListSerialization.propertyList(from: saved.data, format: nil) as? [String: Any]
    precondition(envelope?["version"] as? Int == 8)
    let reopened = try disk.resume(original.id).career
    precondition(reopened == original)
} else {
    precondition(args[1] == "measure")
    let ids = try disk.ids()
    precondition(ids.count == 1)
    let id = ids[0]
    let expected = try Data(contentsOf: directory.appendingPathComponent(id.uuidString).appendingPathExtension("career"))
    let first = try timedExport(disk, id: id, expected: expected)
    _ = try disk.resume(id)
    disk.closeSession()
    let closed = try timedExport(disk, id: id, expected: expected)
    let result = ExportTrial(firstSeconds: first.seconds, firstDecodes: first.decodes,
                             newlyClosedSeconds: closed.seconds, newlyClosedDecodes: closed.decodes,
                             exportedBytes: expected.count)
    try JSONEncoder().encode(result).write(to: URL(fileURLWithPath: args[3]))
}
